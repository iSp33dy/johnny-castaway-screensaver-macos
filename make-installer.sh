#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
DIST="$ROOT/dist"
PAYLOAD="$DIST/installer-payload"
rm -rf "$PAYLOAD"
mkdir -p "$PAYLOAD"
cp -R "$ROOT/build/JohnnyCastaway.saver" "$PAYLOAD/"
if [ -d "$ROOT/build/Johnny Castaway Einstellungen.app" ]; then
  cp -R "$ROOT/build/Johnny Castaway Einstellungen.app" "$PAYLOAD/Johnny Castaway Optionen.app"
fi
cp "$ROOT/installer/Install.command" "$PAYLOAD/"
cp "$ROOT/installer/README.txt" "$PAYLOAD/"
chmod +x "$PAYLOAD/Install.command"
rm -f "$DIST/JohnnyCastaway-Installer.zip"
ditto -c -k --keepParent "$PAYLOAD" "$DIST/JohnnyCastaway-Installer.zip"
echo "Built $DIST/JohnnyCastaway-Installer.zip"
