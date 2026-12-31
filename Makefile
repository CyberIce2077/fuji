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

AGENT := io.github.cyberice2077.fuji.agent
AGENT_PLIST := $(HOME)/Library/LaunchAgents/$(AGENT).plist

install: $(BIN)
	@# launchd pins the helper (if enabled) to the old build's signature, so unload it and load it again after the copy.
	-launchctl bootout gui/$$(id -u)/$(AGENT) 2>/dev/null
	-pkill -x Fuji
	rm -rf /Applications/Fuji.app
	cp -R $(APP) /Applications/
	if [ -f "$(AGENT_PLIST)" ]; then launchctl bootstrap gui/$$(id -u) "$(AGENT_PLIST)"; fi
	open /Applications/Fuji.app

# Redraws the app icon after a change to Resources/icon or the colors.
icon:
	mkdir -p build.noindex/AppIcon.iconset
	swiftc -swift-version 5 Sources/UI.swift Resources/icon/main.swift -o build.noindex/icon
	build.noindex/icon build.noindex/AppIcon.iconset
	iconutil -c icns build.noindex/AppIcon.iconset -o Resources/AppIcon.icns
	cp build.noindex/AppIcon.iconset/icon_256x256.png docs/icon.png

clean:
	rm -rf build.noindex

.PHONY: check install icon clean
