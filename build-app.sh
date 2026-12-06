#!/bin/sh
# Builds VibeTerm.app from the SwiftPM executable. Usage: ./build-app.sh [debug|release]
set -eu
CONFIG="${1:-release}"
swift build -c "$CONFIG"
APP=VibeTerm.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp ".build/$CONFIG/VibeTerm" "$APP/Contents/MacOS/VibeTerm"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>VibeTerm</string>
  <key>CFBundleIdentifier</key><string>dev.vibeterm.VibeTerm</string>
  <key>CFBundleName</key><string>VibeTerm</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
