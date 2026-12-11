#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Johnny Castaway Einstellungen.app"
ARCH="${ARCH:-x86_64}"
TARGET="$ARCH-apple-macosx13.0"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/SettingsApp/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/assets/preview.png" "$APP/Contents/Resources/preview.png" 2>/dev/null || true

cp "$ROOT/SettingsApp/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

swiftc -O -whole-module-optimization -swift-version 5 -target "$TARGET" \
    -module-name JohnnyCastawaySettings -parse-as-library \
    saver/Sources/JohnnyPrefs.swift saver/Sources/JohnnyConfigView.swift SettingsApp/main.swift \
    -o "$APP/Contents/MacOS/JohnnyCastawaySettings" \
    -framework Cocoa -framework SwiftUI -framework ScreenSaver -framework Combine 2>&1 || exit 1

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || exit 1
plutil -lint "$APP/Contents/Info.plist" >/dev/null
echo "Built $APP"
