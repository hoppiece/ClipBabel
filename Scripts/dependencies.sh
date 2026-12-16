#!/bin/bash
# Fetch the inference runtime only. No translation weights are needed to build.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=b13360
HASH=de917afffbcc0d826ebd49b0dd98c46dd5395fbcfda13f0d1d3b42fd2c1e4980
FILE="llama-$VERSION-xcframework.zip"
mkdir -p .build
if [[ ! -f ".build/$FILE" ]]; then
    curl -fSL --proto '=https' --proto-redir '=https' --retry 3 \
        "https://github.com/ggml-org/llama.cpp/releases/download/$VERSION/$FILE" \
        -o ".build/$FILE.part"
    mv ".build/$FILE.part" ".build/$FILE"
fi
if ! echo "$HASH  .build/$FILE" | shasum -a 256 -c -; then
    echo "Remove .build/$FILE and retry." >&2
    exit 1
fi
unzip -oq ".build/$FILE" 'build-apple/llama.xcframework/macos-arm64_x86_64/*' -d .build
