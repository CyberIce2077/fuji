APP := build/Fuji.app
BIN := $(APP)/Contents/MacOS/Fuji

$(BIN): Sources/*.swift Info.plist
	mkdir -p $(APP)/Contents/MacOS
	swiftc -O -swift-version 5 -target arm64-apple-macos14 Sources/*.swift -o $(BIN)
	cp Info.plist $(APP)/Contents/
	codesign --force --sign - $(APP)

check: $(BIN)
	$(BIN) --selftest

install: $(BIN)
	-pkill -x Fuji
	rm -rf /Applications/Fuji.app
	cp -R $(APP) /Applications/
	open /Applications/Fuji.app

clean:
	rm -rf build

.PHONY: check install clean
