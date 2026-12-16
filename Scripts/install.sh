#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

directory="${INSTALL_DIR:-$HOME/Applications}"
app="$directory/Clip Babel.app"
mkdir -p "$directory"
if [[ -e "$app" || -L "$app" ]]; then
    identifier="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -L "$app" || "$identifier" != org.clipbabel.ClipBabel ]]; then
        echo "Another item already exists at $app. Move it before installing." >&2
        exit 1
    fi
fi

# Stage on the destination volume. Merging bundles can leave stale signed files.
stage="$(mktemp -d "$directory/.ClipBabel.XXXXXX")"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$app" ]]; then
        mv "$stage/previous.app" "$app" || return
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
ditto ".build/Clip Babel.app" "$stage/Clip Babel.app"
codesign --verify --deep --strict "$stage/Clip Babel.app"
if [[ -d "$app" ]]; then
    mv "$app" "$stage/previous.app"
fi
mv "$stage/Clip Babel.app" "$app"
printf 'Installed %s\n' "$app"
