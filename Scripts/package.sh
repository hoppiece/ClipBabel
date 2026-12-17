#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/dist
temp="$(mktemp -d "$PWD/.build/package.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
zip=ClipBabel-macOS-arm64.zip
ditto -c -k --norsrc --keepParent ".build/Clip Babel.app" "$temp/$zip"

# Validate the consumer's copy, including the framework symlinks and nested XPC signature.
cd "$temp"
ditto -x -k "$zip" unpacked
app="unpacked/Clip Babel.app"
xpc="$app/Contents/XPCServices/ModelDownload.xpc"
codesign --verify --strict --deep "$app"
test "$(lipo -archs "$app/Contents/MacOS/Clip Babel")" = arm64
test "$(lipo -archs "$xpc/Contents/MacOS/ModelDownload")" = arm64
test -z "$(find "$app" -iname '*.gguf' -print -quit)"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
for key in CFBundleShortVersionString CFBundleVersion; do
    test "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" = \
         "$(plutil -extract "$key" raw "$xpc/Contents/Info.plist")"
done
shasum -a 256 "$zip" > "$zip.sha256"
shasum -a 256 -c "$zip.sha256"
mv "$zip" "$zip.sha256" ../dist/
printf 'Packaged Clip Babel %s in .build/dist/%s\n' "$version" "$zip"
