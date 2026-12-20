#!/bin/zsh
# Builds Glass Bar into ~/Applications/GlassBar.app
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/GlassBar.app"
mkdir -p build "$APP/Contents/MacOS"
swiftc -O -parse-as-library -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o build/GlassBar
cp build/GlassBar "$APP/Contents/MacOS/GlassBar"
mkdir -p "$APP/Contents/Resources" && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Glass Bar</string>
  <key>CFBundleIdentifier</key><string>local.glassbar</string>
  <key>CFBundleExecutable</key><string>GlassBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSAppleEventsUsageDescription</key><string>Glass Bar runs quick actions like dark mode, empty Trash and restart.</string>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
echo "Built $APP"
