# LiquidTerm build. `make app` builds LiquidTerm.app, `make dmg` packs it into LiquidTerm.dmg.
CONFIG  ?= release
APP     := LiquidTerm.app
DMG     := LiquidTerm.dmg
VERSION ?= 0.1
BIN     := .build/$(CONFIG)/LiquidTerm

.PHONY: all app dmg run clean
all: app

$(BIN): Package.swift $(wildcard Sources/LiquidTerm/*.swift)
	swift build -c $(CONFIG)

app: $(BIN)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp $(BIN) $(APP)/Contents/MacOS/LiquidTerm
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/
	plutil -create xml1 $(APP)/Contents/Info.plist
	plutil -insert CFBundleExecutable         -string LiquidTerm              $(APP)/Contents/Info.plist
	plutil -insert CFBundleIdentifier         -string dev.liquidterm.LiquidTerm $(APP)/Contents/Info.plist
	plutil -insert CFBundleIconFile           -string AppIcon               $(APP)/Contents/Info.plist
	plutil -insert CFBundleName               -string LiquidTerm              $(APP)/Contents/Info.plist
	plutil -insert CFBundlePackageType        -string APPL                  $(APP)/Contents/Info.plist
	plutil -insert CFBundleShortVersionString -string $(VERSION)            $(APP)/Contents/Info.plist
	plutil -insert CFBundleVersion            -string $(VERSION)            $(APP)/Contents/Info.plist
	plutil -insert LSMinimumSystemVersion     -string 26.0                  $(APP)/Contents/Info.plist
	plutil -insert NSHighResolutionCapable    -bool YES                     $(APP)/Contents/Info.plist
	plutil -insert NSPrincipalClass           -string NSApplication         $(APP)/Contents/Info.plist
	plutil -insert CFBundleDocumentTypes -json '[{"CFBundleTypeName":"Folder","CFBundleTypeRole":"Viewer",\
		"LSHandlerRank":"Alternate","LSItemContentTypes":["public.folder"]}]' $(APP)/Contents/Info.plist
	plutil -insert NSServices -json '[{"NSMenuItem":{"default":"New LiquidTerm Window Here"},"NSMessage":"openFolder",\
		"NSPortName":"LiquidTerm","NSSendFileTypes":["public.folder"],"NSRequiredContext":{}}]' $(APP)/Contents/Info.plist
	codesign --force --sign - $(APP)

# Drag-to-install image: the app next to an /Applications link.
dmg: app
	rm -rf .build/dmg $(DMG)
	mkdir -p .build/dmg
	cp -R $(APP) .build/dmg/
	ln -s /Applications .build/dmg/Applications
	cp Resources/dmg-readme.txt ".build/dmg/Read Me First.txt"
	hdiutil create -volname LiquidTerm -srcfolder .build/dmg -fs APFS -format UDZO -ov $(DMG)

run: app
	open $(APP)
	/System/Library/CoreServices/pbs -update  # refresh the Services menu

clean:
	rm -rf .build/dmg $(APP) $(DMG)
	swift package clean
