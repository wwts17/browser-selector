#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || "${RELEASE_TAG:-v$version}" != "v$version" ]]; then
    echo "Release tag must be v followed by the exact app version." >&2
    exit 1
fi

./Scripts/build.sh --universal "$@"
archive="Browser-Selector-$version-macOS-universal.zip"
stage="$(mktemp -d "$PWD/.build/archive.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
ditto -c -k --norsrc --noextattr --noacl --keepParent "dist/Browser Selector.app" "$stage/$archive"
python3 Scripts/check_privacy.py --archive "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/unpacked"
app="$stage/unpacked/Browser Selector.app"
codesign --verify --deep --strict --verbose "$app"
binary="$app/Contents/MacOS/BrowserSelector"
test -x "$binary"
for arch in arm64 x86_64; do
    xcrun lipo "$binary" -verify_arch "$arch"
done
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = org.browserselector.BrowserSelector
(
    cd "$stage"
    shasum -a 256 "$archive" > SHA256SUMS.txt
    shasum -a 256 -c SHA256SUMS.txt
)
mv "$stage/$archive" "$stage/SHA256SUMS.txt" dist/
printf 'Created dist/%s\n' "$archive"
