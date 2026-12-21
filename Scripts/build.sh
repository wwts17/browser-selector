#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p dist .build
stage="$(mktemp -d "$PWD/.build/bundle.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Browser Selector.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/Info.plist"
for locale in zh-Hans en; do
    plutil -lint "Resources/$locale.lproj/Localizable.strings"
    mkdir -p "$app/Contents/Resources/$locale.lproj"
    cp "Resources/$locale.lproj/Localizable.strings" "$app/Contents/Resources/$locale.lproj/"
done

build_binary() {
    local destination="$1" bin
    shift
    swift build -c release -debug-info-format none --product BrowserSelector "$@"
    bin="$(swift build -c release -debug-info-format none --show-bin-path "$@")"
    install -m 755 "$bin/BrowserSelector" "$destination"
}

executable="$app/Contents/MacOS/BrowserSelector"
if [[ "${1:-}" == "--universal" ]]; then
    shift
    # Separate scratch directories let both architectures compile concurrently.
    pids=()
    for arch in arm64 x86_64; do
        build_binary "$stage/$arch" --scratch-path "$PWD/.build/release-$arch" \
            --triple "$arch-apple-macosx14.0" "$@" > "$stage/$arch.log" 2>&1 &
        pids+=("$!")
    done
    status=0
    for pid in "${pids[@]}"; do
        wait "$pid" || status=1
    done
    cat "$stage/arm64.log" "$stage/x86_64.log"
    if [[ "$status" != 0 ]]; then exit "$status"; fi
    for arch in arm64 x86_64; do
        xcrun lipo "$stage/$arch" -verify_arch "$arch"
    done
    xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$executable"
    for arch in arm64 x86_64; do
        xcrun lipo "$executable" -verify_arch "$arch"
    done
else
    build_binary "$executable" "$@"
fi
swift Scripts/AppIcon.swift "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"

if [[ -e "dist/Browser Selector.app" ]]; then
    mv "dist/Browser Selector.app" "$stage/previous.app"
fi
mv "$app" dist/
printf 'Built %s/dist/Browser Selector.app\n' "$PWD"
