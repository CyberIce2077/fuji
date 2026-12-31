# Spotlight skips folders ending in .noindex, so only the installed app shows up in search.
APP := build.noindex/Fuji.app
BIN := $(APP)/Contents/MacOS/Fuji

$(BIN): Sources/*.swift Info.plist Resources/AppIcon.icns
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	swiftc -O -swift-version 5 -target arm64-apple-macos14 Sources/*.swift -o $(BIN)
	cp Info.plist $(APP)/Contents/
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/
	codesign --force --sign - $(APP)

check: $(BIN)
	$(BIN) --selftest

install: $(BIN)
	-pkill -x Fuji
	rm -rf /Applications/Fuji.app
	cp -R $(APP) /Applications/
	@# Restart the background helper (if enabled) on the new binary.
	-launchctl kickstart -k gui/$$(id -u)/io.github.cyberice2077.fuji.agent 2>/dev/null
	open /Applications/Fuji.app

clean:
	rm -rf build.noindex

.PHONY: check install clean
