# Sourced from the repository root by build and test scripts.
CACHE="$PWD/.build/cache"
mkdir -p "$CACHE"
export CLANG_MODULE_CACHE_PATH="$CACHE"
FLAGS=(-swift-version 5 -O -parse-as-library -target arm64-apple-macosx15.0 -module-cache-path "$CACHE")
# Some Command Line Tools packages declare SwiftBridging in two module maps.
# Resolve that for this invocation without editing the installed toolchain.
INCLUDE="$(dirname "$(xcrun --find swiftc)")/../include/swift"
if [[ -e "$INCLUDE/module.modulemap" && -e "$INCLUDE/bridging.modulemap" ]] &&
   grep -q 'module SwiftBridging' "$INCLUDE/module.modulemap" &&
   grep -q 'module SwiftBridging' "$INCLUDE/bridging.modulemap"; then
    INCLUDE="$(cd "$INCLUDE" && pwd -P)"
    touch "$CACHE/empty"
    printf '{"version":0,"roots":[{"type":"file","name":"%s/module.modulemap","external-contents":"%s/empty"}]}' "$INCLUDE" "$CACHE" > "$CACHE/map.json"
    FLAGS+=(-vfsoverlay "$CACHE/map.json" -Xcc -ivfsoverlay -Xcc "$CACHE/map.json")
fi
SWIFTC=(xcrun swiftc "${FLAGS[@]}")
FRAMEWORKS="$PWD/.build/build-apple/llama.xcframework/macos-arm64_x86_64"
