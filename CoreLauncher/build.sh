#!/bin/zsh
# Builds Core into ~/Applications/CoreLauncher.app
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/CoreLauncher.app"
mkdir -p build "$APP/Contents/MacOS"
swiftc -O -parse-as-library -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o build/CoreLauncher
cp build/CoreLauncher "$APP/Contents/MacOS/CoreLauncher"
mkdir -p "$APP/Contents/Resources" && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp StudyLogo.png "$APP/Contents/Resources/StudyLogo.png"
cp ChillLogo.png "$APP/Contents/Resources/ChillLogo.png"
cp CodeLogo.png "$APP/Contents/Resources/CodeLogo.png"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Core</string>
  <key>CFBundleIdentifier</key><string>local.corelauncher</string>
  <key>CFBundleExecutable</key><string>CoreLauncher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
echo "Built $APP"
