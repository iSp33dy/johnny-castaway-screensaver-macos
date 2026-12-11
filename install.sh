#!/bin/bash
# Build and install the Johnny Castaway screen saver for the current user.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SAVER="$ROOT/build/JohnnyCastaway.saver"
DEST="$HOME/Library/Screen Savers/JohnnyCastaway.saver"

"$ROOT/build.sh"

mkdir -p "$HOME/Library/Screen Savers"
rm -rf "$DEST"
ditto "$SAVER" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
defaults -currentHost write com.apple.screensaver showClock -bool false 2>/dev/null || true
killall legacyScreenSaver 2>/dev/null || true

echo
echo "Installiert: $DEST"
echo "Optionen: ~/Library/Application Support/JohnnyCastaway/settings.json"
echo "Systemeinstellungen → Bildschirmschoner → Andere → Johnny Castaway"
echo
open "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension"
