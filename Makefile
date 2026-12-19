APP_NAME    = Imperator FreeGames
BINARY_NAME = ImperatorFreeGames
BUNDLE      = build/$(APP_NAME).app
DIST        = dist
ZIP         = $(DIST)/Imperator-FreeGames-$(VERSION).zip

# Self-signed identity, not ad-hoc. The app registers a login item through
# SMAppService, and that registration is keyed to the bundle's designated
# requirement. Ad-hoc signing mints a new cdhash on every build, so every
# update would look like a different app and drop the login item. The
# Imperator Dev cert keeps the requirement stable across releases.
CODESIGN_IDENTITY ?= Imperator Dev

# The GitHub release notes; `make release` comes from imperator.mk.
RELEASE_NOTES = Menu bar watcher for free games on Steam, Epic and GOG, plus giveaways from other stores. Polls one public JSON feed every 30 minutes, notifies on new titles and lists them in a menu bar panel where a click on a row opens its store page. Once a day it checks GitHub for a newer release and says so in the panel and in one notification; updating is still by hand. Signed with a self-signed certificate and not notarized, so Gatekeeper blocks the first launch and every update: choose Done, then run \`xattr -dr com.apple.quarantine \"/Applications/$(APP_NAME).app\"\`.

# AppKit picks which generation of a control to draw from the `sdk` field in the
# binary's LC_BUILD_VERSION. SwiftPM stamps that field from `platforms:` in
# Package.swift, not from the SDK it compiled against, so a manifest pinned to
# macOS 13 ships macOS 13 era controls on any system: a narrow switch with a
# round knob instead of the wide capsule with an oval knob that macOS 27 draws.
#
# This app stays installable on macOS 13, so `platforms:` cannot be raised.
# Stamp the real SDK through the linker instead: minimum stays MIN_MACOS, the
# sdk field becomes whatever the installed SDK is.
MIN_MACOS   = 13.0
SDK_VERSION = $(shell xcrun --sdk macosx --show-sdk-version)
PLATFORM_STAMP = -Xlinker -platform_version -Xlinker macos -Xlinker $(MIN_MACOS) -Xlinker $(SDK_VERSION)

.PHONY: all build clean run install dist readme-screenshot

all: build

build:
	swift build -c release $(PLATFORM_STAMP)
	@rm -rf "$(BUNDLE)"
	@mkdir -p "$(BUNDLE)/Contents/MacOS" "$(BUNDLE)/Contents/Resources"
	cp ".build/release/$(BINARY_NAME)" "$(BUNDLE)/Contents/MacOS/$(BINARY_NAME)"
	cp Resources/Info.plist "$(BUNDLE)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(BUNDLE)/Contents/Resources/AppIcon.icns"
	codesign --force --sign "$(CODESIGN_IDENTITY)" "$(BUNDLE)"
	@echo "Built: $(BUNDLE)"

install: build
	@pkill -x $(BINARY_NAME) 2>/dev/null || true
	@sleep 0.5
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(BUNDLE)" "/Applications/$(APP_NAME).app"
	@echo "Installed: /Applications/$(APP_NAME).app"
	open "/Applications/$(APP_NAME).app"

run: build
	open "$(BUNDLE)"

# Replace the README screenshot with the real panel, captured from its own window
# (material and corners included, not a render). The copy started here opens the
# panel through --open-panel once the feed is in; it posts no notifications and
# saves nothing. The terminal that runs it needs Screen Recording, because
# screencapture -l does the capture.
readme-screenshot: build
	@"$(BUNDLE)/Contents/MacOS/$(BINARY_NAME)" --open-panel > build/readme-shot.log & \
	pid=$$!; \
	for i in $$(seq 1 40); do sleep 0.5; grep -q panel-window build/readme-shot.log && break; done; \
	win=$$(sed -n 's/^panel-window //p' build/readme-shot.log); \
	if [ -z "$$win" ]; then kill $$pid; echo "no panel window reported"; exit 1; fi; \
	screencapture -x -o -l $$win Resources/screenshot.png; \
	kill $$pid; \
	echo "Saved: Resources/screenshot.png (window $$win)"

clean:
	rm -rf build dist

# Build a distributable zip. Safe -- touches nothing in git, nothing on the remote.
dist: check-version build
	@mkdir -p $(DIST)
	rm -f "$(ZIP)"
	# Stamp the version into the BUILT bundle, not the source, so a test zip
	# reports the version it will ship as without dirtying the working tree.
	# Editing Info.plist breaks the signature, so re-sign after.
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" "$(BUNDLE)/Contents/Info.plist"
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(BUILD_NUMBER)" "$(BUNDLE)/Contents/Info.plist"
	codesign --force --sign "$(CODESIGN_IDENTITY)" "$(BUNDLE)"
	ditto -c -k --sequesterRsrc --keepParent "$(BUNDLE)" "$(ZIP)"
	@echo "Packaged: $(ZIP)"

include imperator.mk
