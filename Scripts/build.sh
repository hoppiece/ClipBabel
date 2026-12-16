#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/swift-env.sh
NAME="Clip Babel"
TESTING=false
if [[ "${1:-}" == "test" ]]; then
    TESTING=true
    NAME="ClipBabelTests"
    SWIFTC+=(-DCLIPBABEL_TESTING)
fi

# Always assemble a new bundle so files from older releases cannot carry over.
TMP="$(mktemp -d "$PWD/.build/assembly.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/$NAME.app"
DIR="$APP/Contents"
XPC="$DIR/XPCServices/ModelDownload.xpc"
mkdir -p "$DIR"/{Frameworks,MacOS,Resources} "$XPC/Contents/MacOS"
cp Resources/Info.plist "$DIR/"
cp Resources/Downloader-Info.plist "$XPC/Contents/Info.plist"
cp Resources/ClipBabel.icns "$DIR/Resources/"
cp -R Licenses "$DIR/Resources/"
cp LICENSE "$DIR/Resources/"
cp THIRD_PARTY_NOTICES.md "$DIR/Resources/"
for lang in ja en; do
    plutil -lint "Resources/$lang.lproj/Localizable.strings"
    cp -R "Resources/$lang.lproj" "$DIR/Resources/"
done

APP_SRC=(Sources/App/*.swift)
SERVICE_SRC=(Sources/Downloader/*.swift)
SERVICE_ENTITLEMENTS=Resources/Downloader.entitlements
if $TESTING; then
    # Mock the HTTP response inside an XPC service with no network entitlement.
    plutil -replace CFBundleIdentifier -string org.clipbabel.ClipBabelTests "$DIR/Info.plist"
    plutil -replace CFBundleExecutable -string "$NAME" "$DIR/Info.plist"
    plutil -replace CFBundleIdentifier -string org.clipbabel.ClipBabelTests.ModelDownload "$XPC/Contents/Info.plist"
    APP_SRC=(Sources/App/{ModelStore,ModelFiles,Localization}.swift Tests/SetupTests.swift)
    SERVICE_SRC+=(Tests/FixtureProtocol.swift)
    SERVICE_ENTITLEMENTS=Resources/ClipBabel.entitlements
else
    ditto "$FRAMEWORKS/llama.framework" "$DIR/Frameworks/llama.framework"
    codesign -f -s - --timestamp=none "$DIR/Frameworks/llama.framework"
    SWIFTC+=(-F "$DIR/Frameworks")
fi

"${SWIFTC[@]}" Sources/Shared/*.swift "${SERVICE_SRC[@]}" -o "$XPC/Contents/MacOS/ModelDownload"
codesign --force --sign - --timestamp=none --entitlements "$SERVICE_ENTITLEMENTS" "$XPC"

if ! $TESTING; then
    SWIFTC+=(-framework llama -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
fi
"${SWIFTC[@]}" Sources/Shared/*.swift "${APP_SRC[@]}" -o "$DIR/MacOS/$NAME"
if [[ -n "$(find "$APP" -iname '*.gguf' -print -quit)" ]]; then
    echo 'Model files must not be included in the app.' >&2
    exit 1
fi
codesign --force --sign - --timestamp=none --entitlements Resources/ClipBabel.entitlements "$APP"
codesign --verify --deep --strict "$APP"
if [[ -d ".build/$NAME.app" ]]; then
    mv ".build/$NAME.app" "$TMP/previous.app"
fi
mv "$APP" .build/
printf 'Built .build/%s.app\n' "$NAME"
