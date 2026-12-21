#!/usr/bin/env python3
"""Check the exact Git snapshot or release ZIP without printing matched values."""

import argparse
import json
import re
import stat
import subprocess
import sys
import zipfile
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlsplit

SENSITIVE_NAMES = {
    "settings.json", "bookmarks.json", "local state", ".ds_store", ".env",
    ".netrc", ".npmrc", ".git-credentials", "id_rsa", "id_ed25519",
}
SENSITIVE_SUFFIXES = (".p12", ".pfx", ".p8", ".pem", ".key", ".mobileprovision",
                      ".keychain-db", ".log", ".bak", ".bundle", ".zip", ".dmg")
PUBLIC_HOSTS = {
    "localhost", "127.0.0.1", "::1", "example.com", "example.org", "example.net",
    "www.apple.com", "developer.apple.com", "support.apple.com", "www.swift.org",
    "github.com", "docs.github.com", "img.shields.io", "opensource.org",
}
CHECKS = {
    "local path": rb"/(?:Users|home|Volumes|private/var/folders)/[^/\s]+/",
    "credential": rb"\b(?:gh[pousr]_[A-Za-z0-9]{24,}|github_pat_[\w]{30,}|AKIA[A-Z0-9]{16}|xox[baprs]-[\w-]{15,})",
    "private key": rb"-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY-----",
    "secret assignment": rb"(?i)\b(?:api[_-]?key|access[_-]?token|password|secret)\s*[:=]\s*['\x22]?[a-z0-9_./+=-]{12,}",
}
EMAIL = re.compile(rb"(?i)[a-z0-9_.+-]+@([a-z0-9.-]+\.[a-z]{2,})")
APP = "Browser Selector.app/Contents/"
EXPECTED = {
    APP + "Info.plist", APP + "MacOS/BrowserSelector", APP + "Resources/AppIcon.icns",
    APP + "Resources/en.lproj/Localizable.strings",
    APP + "Resources/zh-Hans.lproj/Localizable.strings", APP + "_CodeSignature/CodeResources",
}


def git(*args):
    return subprocess.check_output(["git", *args])


def local_markers():
    """Opt in locally. Never send profile data to hosted runners or log its values."""
    markers = {str(Path.home()), str(Path.cwd())}
    for field in ("user.name", "user.email"):
        value = subprocess.run(["git", "config", "--global", "--get", field],
                               capture_output=True, text=True).stdout.strip()
        if len(value) >= 4 and not value.endswith("@users.noreply.github.com"):
            markers.add(value)

    def collect(item):
        if isinstance(item, list):
            for child in item:
                collect(child)
        elif isinstance(item, dict):
            for key, value in item.items():
                if isinstance(value, str) and key in {"url", "pattern", "title", "name"}:
                    if key in {"url", "pattern"}:
                        host = (urlsplit(value).hostname or value).lstrip("*.")
                        if not approved_host(host):
                            markers.add(host)
                    if len(value) >= 5:
                        markers.add(value)
                else:
                    collect(value)

    root = Path.home() / "Library/Application Support/BrowserSelector"
    for name in ("settings.json", "bookmarks.json"):
        try:
            collect(json.loads((root / name).read_bytes()))
        except FileNotFoundError:
            continue
    return {word.encode().lower() for word in markers if word}


def approved_host(host):
    host = host.lower().rstrip(".")
    return host in PUBLIC_HOSTS or host.endswith((".example", ".invalid", ".example.com",
                                                ".example.org", ".example.net"))


def inspect(name, data, markers, binary=False):
    path = PurePosixPath(name.lower())
    if (path.name in SENSITIVE_NAMES or path.name.startswith(".env.") or
            path.name.endswith(SENSITIVE_SUFFIXES) or
            set(path.parts) & {".git", ".build", "dist", "xcuserdata", ".ssh", ".aws"}):
        yield "private or generated file"
    if (path.suffix in (".html", ".htm") and name != "Examples/bookmarks.html"
            and b"netscape-bookmark-file-1" in data.lower()):
        yield "bookmark export"
    for reason, pattern in CHECKS.items():
        if re.search(pattern, data):
            yield reason
    if markers:
        lower = (name.encode() + b"\n" + data).lower()
        if any(marker in lower for marker in markers):
            yield "local identity or library data"
    if name.endswith(".png"):
        if any(part in data for part in (b"eXIf", b"tEXt", b"iTXt", b"zTXt")):
            yield "image metadata"
    elif not binary and b"\0" in data:
        yield "unexpected binary"
    for domain in EMAIL.findall(data):
        if domain.lower() not in (b"users.noreply.github.com", b"example.com", b"example.org",
                                  b"example.net") and not domain.lower().endswith(b".example"):
            yield "email address"
    if binary or name.endswith(".png"):
        return
    for literal in re.findall(r"""https?://[^\s<>"'`)]+""", data.decode("utf-8")):
        host = urlsplit(literal).hostname
        if host and not approved_host(host):
            yield "unreviewed URL host"


def repository(ref, markers):
    # Read blobs by object ID so unstaged edits cannot hide a staged secret.
    entries = git("ls-tree", "-r", "-z", ref) if ref else git("ls-files", "--stage", "-z")
    files = {}
    for entry in entries.split(b"\0"):
        if not entry:
            continue
        header, raw_name = entry.split(b"\t", 1)
        mode, second, third = header.split()
        name = raw_name.decode()
        if mode not in (b"100644", b"100755") or (not ref and third != b"0"):
            yield name, "unexpected Git entry"
            continue
        data = git("cat-file", "blob", (third if ref else second).decode())
        files[name] = data
        for reason in set(inspect(name, data, markers)):
            yield name, reason
    for name in ("README.md", "README.zh-CN.md"):
        if name not in files:
            yield name, "missing documentation"
            continue
        for target in re.findall(r"\]\(([^)]+)\)", files[name].decode()):
            link = urlsplit(target)
            if not link.scheme and link.path and unquote(link.path) not in files:
                yield name, "missing link target"


def archive(path, markers):
    with zipfile.ZipFile(path) as package:
        seen = set()
        for item in package.infolist():
            name = item.filename
            if stat.S_ISLNK(item.external_attr >> 16) or name in seen:
                yield "release ZIP", "duplicate entry or symlink"
                continue
            seen.add(name)
            if item.is_dir() and any(file.startswith(name) for file in EXPECTED):
                continue
            if name not in EXPECTED:
                yield "release ZIP", "unexpected file"
                continue
            data = package.read(item)
            binary = name.endswith(("/BrowserSelector", ".icns"))
            for reason in set(inspect(name, data, markers, binary)):
                yield name, reason
        if EXPECTED - seen:
            yield "release ZIP", "missing app components"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group()
    target.add_argument("--ref", help="Git revision to inspect instead of the index")
    target.add_argument("--archive", type=Path, help="inspect a packaged app instead of Git")
    parser.add_argument("--local", action="store_true", help="compare with this Mac's identity and saved data")
    args = parser.parse_args()
    markers = local_markers() if args.local else set()
    findings = archive(args.archive, markers) if args.archive else repository(args.ref, markers)
    failed = False
    for name, reason in findings:
        failed = True
        print(f"{name!r} — {reason}", file=sys.stderr)
    if failed:
        return 1
    print("Privacy and file checks passed.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError, zipfile.BadZipFile) as error:
        sys.exit(f"Could not complete privacy checks ({type(error).__name__}).")
