.PHONY: build install dependencies test test-core test-model package icon

build: dependencies
	./Scripts/build.sh

install: build
	./Scripts/install.sh

dependencies:
	./Scripts/dependencies.sh

test:
	./Scripts/build.sh test
	./.build/ClipBabelTests.app/Contents/MacOS/ClipBabelTests

test-core: dependencies
	./Scripts/test-model.sh --offline

package: build
	./Scripts/package.sh

test-model: dependencies
	@test -n "$(MODEL)" || { echo 'Set MODEL to a local, licensed GGUF file.' >&2; exit 1; }
	./Scripts/test-model.sh "$(MODEL)" "$(MODEL_8B)"

icon:
	/bin/bash -c 'source Scripts/swift-env.sh; "$${SWIFTC[@]}" Sources/App/ClipMark.swift Scripts/MakeIcon.swift -o .build/MakeIcon'
	.build/MakeIcon .build/ClipBabel.iconset
	iconutil -c icns .build/ClipBabel.iconset -o Resources/ClipBabel.icns
