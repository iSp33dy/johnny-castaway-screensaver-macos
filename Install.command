#!/bin/bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$MAJOR" -lt 15 ]; then
  osascript -e 'display alert "Johnny Castaway benötigt macOS 15 oder neuer."' || true
  exit 1
fi
mkdir -p "$HOME/Library/Screen Savers" "$HOME/Applications"
rm -rf "$HOME/Library/Screen Savers/JohnnyCastaway.saver"
ditto "$DIR/JohnnyCastaway.saver" "$HOME/Library/Screen Savers/JohnnyCastaway.saver"
if [ -d "$DIR/Johnny Castaway Optionen.app" ]; then
  rm -rf "$HOME/Applications/Johnny Castaway Optionen.app"
  ditto "$DIR/Johnny Castaway Optionen.app" "$HOME/Applications/Johnny Castaway Optionen.app"
  xattr -dr com.apple.quarantine "$HOME/Applications/Johnny Castaway Optionen.app" 2>/dev/null || true
fi
xattr -dr com.apple.quarantine "$HOME/Library/Screen Savers/JohnnyCastaway.saver" 2>/dev/null || true
defaults -currentHost write com.apple.screensaver showClock -bool false 2>/dev/null || true
killall legacyScreenSaver 2>/dev/null || true
open "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension"
osascript -e 'display notification "Johnny Castaway wurde installiert. Optionen: Programme → Johnny Castaway Optionen." with title "Johnny Castaway"' 2>/dev/null || true
