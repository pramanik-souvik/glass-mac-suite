#!/bin/zsh
# Builds Notch Hub into ~/Applications/NotchHub.app
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/NotchHub.app"
mkdir -p build "$APP/Contents/MacOS"
swiftc -O -parse-as-library -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o build/NotchHub
mkdir -p "$APP/Contents/Resources" && clang -O2 -dynamiclib -framework Foundation Helpers/nowplaying.m -o "$APP/Contents/Resources/nowplaying.dylib"
cp build/NotchHub "$APP/Contents/MacOS/NotchHub"
mkdir -p "$APP/Contents/Resources" && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Notch Hub</string>
  <key>CFBundleIdentifier</key><string>local.notchhub</string>
  <key>CFBundleExecutable</key><string>NotchHub</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSAppleEventsUsageDescription</key><string>Notch Hub shows and controls what's playing in Music or Spotify.</string>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
echo "Built $APP"
