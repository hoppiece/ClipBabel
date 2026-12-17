#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-local}
[[ "$mode" == local || "$mode" == release ]] || exit 2
mkdir -p .build/dist
temp="$(mktemp -d "$PWD/.build/package.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
zip=ClipBabel-macOS-arm64.zip
ditto -c -k --sequesterRsrc --keepParent ".build/Clip Babel.app" "$temp/$zip"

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
if [[ "$mode" == release ]]; then
    [[ "${APPLE_TEAM_ID:?}" =~ ^[A-Z0-9]{10}$ ]]
    [[ "${GITHUB_REF_NAME:?}" == "v$version" ]]
    for component in "$app" "$xpc" "$app/Contents/Frameworks/llama.framework"; do
        codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$APPLE_TEAM_ID\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$component"
    done
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose=4 "$app"
fi
shasum -a 256 "$zip" > "$zip.sha256"
shasum -a 256 -c "$zip.sha256"
mv "$zip" "$zip.sha256" ../dist/
printf 'Packaged Clip Babel %s in .build/dist/%s\n' "$version" "$zip"
