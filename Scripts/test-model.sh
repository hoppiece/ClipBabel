#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/swift-env.sh
"${SWIFTC[@]}" -F "$FRAMEWORKS" -framework llama -Xlinker -rpath -Xlinker "$FRAMEWORKS" \
    Sources/Shared/*.swift Sources/App/{Localization,Workspace,Clipboard,Segments,Translator,ModelFiles}.swift \
    Tests/{TranslationTests,CoreTests,ClipboardTests,EditorTests}.swift -o .build/TranslationTests
.build/TranslationTests "$@"
