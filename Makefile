# VibeTerm build. `make app` builds VibeTerm.app, `make dmg` packs it into VibeTerm.dmg.
CONFIG  ?= release
APP     := VibeTerm.app
DMG     := VibeTerm.dmg
VERSION := 0.1
BIN     := .build/$(CONFIG)/VibeTerm

.PHONY: all app dmg run clean
all: app

$(BIN): Package.swift $(wildcard Sources/VibeTerm/*.swift)
	swift build -c $(CONFIG)

app: $(BIN)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp $(BIN) $(APP)/Contents/MacOS/VibeTerm
	plutil -create xml1 $(APP)/Contents/Info.plist
	plutil -insert CFBundleExecutable         -string VibeTerm              $(APP)/Contents/Info.plist
	plutil -insert CFBundleIdentifier         -string dev.vibeterm.VibeTerm $(APP)/Contents/Info.plist
	plutil -insert CFBundleName               -string VibeTerm              $(APP)/Contents/Info.plist
	plutil -insert CFBundlePackageType        -string APPL                  $(APP)/Contents/Info.plist
	plutil -insert CFBundleShortVersionString -string $(VERSION)            $(APP)/Contents/Info.plist
	plutil -insert CFBundleVersion            -string $(VERSION)            $(APP)/Contents/Info.plist
	plutil -insert LSMinimumSystemVersion     -string 26.0                  $(APP)/Contents/Info.plist
	plutil -insert NSHighResolutionCapable    -bool YES                     $(APP)/Contents/Info.plist
	plutil -insert NSPrincipalClass           -string NSApplication         $(APP)/Contents/Info.plist
	codesign --force --sign - $(APP)

# Drag-to-install image: the app next to an /Applications link.
dmg: app
	rm -rf .build/dmg $(DMG)
	mkdir -p .build/dmg
	cp -R $(APP) .build/dmg/
	ln -s /Applications .build/dmg/Applications
	hdiutil create -volname VibeTerm -srcfolder .build/dmg -fs APFS -format UDZO -ov $(DMG)

run: app
	open $(APP)

clean:
	rm -rf .build/dmg $(APP) $(DMG)
	swift package clean
