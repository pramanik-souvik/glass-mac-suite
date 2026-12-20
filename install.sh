#!/bin/zsh
# Builds Notch Hub, Glass Bar and Core into ~/Applications and starts them at login.
# Usage: ./install.sh            build + install all three
#        ./install.sh uninstall  stop them and remove the apps and login items
set -e
cd "$(dirname "$0")"
APPS=(NotchHub:NotchHub:notchhub:NotchHub GlassBar:GlassBar:glassbar:GlassBar CoreLauncher:CoreLauncher:corelauncher:Core)
for entry in $APPS; do
  dir=${entry%%:*}; rest=${entry#*:}; exe=${rest%%:*}; rest=${rest#*:}; label=local.${rest%%:*}; log=${rest#*:}
  plist="$HOME/Library/LaunchAgents/$label.plist"
  launchctl bootout gui/$(id -u)/$label 2>/dev/null || true
  if [[ "$1" == "uninstall" ]]; then
    rm -f "$plist"; rm -rf "$HOME/Applications/$exe.app"; echo "removed $exe"; continue
  fi
  ./$dir/build.sh
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$HOME/Applications/$exe.app/Contents/MacOS/$exe</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/$log.log</string>
</dict>
</plist>
PLIST
  launchctl bootstrap gui/$(id -u) "$plist"
  echo "installed $exe ($label)"
done
