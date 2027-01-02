#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="dist/Odock.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Odock" "$APP/Contents/MacOS/Odock.next"
mv -f "$APP/Contents/MacOS/Odock.next" "$APP/Contents/MacOS/Odock"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>com.odock.focus</string><key>CFBundleURLSchemes</key><array><string>odock</string></array></dict></array>
<key>CFBundleName</key><string>Odock</string>
<key>CFBundleDisplayName</key><string>Odock</string>
<key>CFBundleIdentifier</key><string>com.odock.app</string>
<key>CFBundleExecutable</key><string>Odock</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.41.0</string>
<key>CFBundleVersion</key><string>52</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>Odock shows your upcoming calendar events in a dock widget.</string>
<key>NSRemindersFullAccessUsageDescription</key><string>Odock displays reminders and lets you complete tasks from the dock.</string>
<key>NSLocationUsageDescription</key><string>Odock uses location permission to discover nearby Wi-Fi network names.</string>
<key>NSLocationWhenInUseUsageDescription</key><string>Odock uses location permission to discover nearby Wi-Fi network names.</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Odock reads Spotify track information and controls playback or volume in Spotify and Music when requested.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
