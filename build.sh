#!/bin/bash
# Build the native Johnny Castaway screen saver from the johnny_web engine.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
JOHNNY_WEB="${JOHNNY_WEB:-$ROOT/johnny_web}"
BUILD="$ROOT/build"
SAVER="$BUILD/JohnnyCastaway.saver"
OBJ="$BUILD/obj"
ARCH="${ARCH:-x86_64}"
MIN_MACOS="15.0"
TARGET="$ARCH-apple-macosx$MIN_MACOS"

info() { printf '\033[1;36m▸\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

[[ -d "$JOHNNY_WEB/dist" ]] || fail "johnny_web/dist missing – run 'pnpm run build' in $JOHNNY_WEB first"
SKIP_DATA="${JOHNNY_SKIP_DATA:-0}"
if [[ "$SKIP_DATA" != "1" ]]; then
  [[ -f "$JOHNNY_WEB/public/data/RESOURCE.MAP" ]] || fail "game data missing in $JOHNNY_WEB/public/data (see README)"
fi

info "Preparing bundle"
rm -rf "$SAVER" "$OBJ"
mkdir -p "$SAVER/Contents/MacOS" "$SAVER/Contents/Resources" "$OBJ"

cp "$ROOT/saver/Info.plist" "$SAVER/Contents/Info.plist"
ditto "$JOHNNY_WEB/dist" "$SAVER/Contents/Resources/web"
mkdir -p "$SAVER/Contents/Resources/web/data"
if [[ "$SKIP_DATA" != "1" ]]; then
  ditto "$JOHNNY_WEB/public/data" "$SAVER/Contents/Resources/web/data"
fi
cp "$JOHNNY_WEB/NOTICE" "$SAVER/Contents/Resources/NOTICE"
if [[ -f "$ROOT/assets/preview.png" ]]; then cp "$ROOT/assets/preview.png" "$SAVER/Contents/Resources/preview.png"; fi
if [[ -f "$ROOT/assets/thumbnail.png" ]]; then cp "$ROOT/assets/thumbnail.png" "$SAVER/Contents/Resources/thumbnail.png"; fi
if [[ -f "$ROOT/assets/thumbnail@2x.png" ]]; then cp "$ROOT/assets/thumbnail@2x.png" "$SAVER/Contents/Resources/thumbnail@2x.png"; fi

info "Compiling native shell ($ARCH)"
swiftc -O -whole-module-optimization -swift-version 5 -target "$TARGET" \
    -module-name JohnnyCastaway \
    -parse-as-library \
    -c saver/Sources/JohnnyPrefs.swift saver/Sources/LocalWebServer.swift \
       saver/Sources/JohnnyOverlayView.swift saver/Sources/JohnnySplashView.swift \
       saver/Sources/JohnnyConfigView.swift saver/Sources/JohnnySaverView.swift \
       -o "$OBJ/JohnnyCastaway.o" 2>&1 || fail "swiftc failed"

clang -bundle -o "$SAVER/Contents/MacOS/JohnnyCastaway" "$OBJ/JohnnyCastaway.o" \
    -framework Cocoa -framework ScreenSaver -framework WebKit -framework SwiftUI \
    -framework Combine -framework QuartzCore -framework CoreGraphics 2>&1 || fail "link failed"

info "Signing (ad hoc)"
codesign --force --deep --sign - "$SAVER" >/dev/null 2>&1 || fail "codesign failed"
plutil -lint "$SAVER/Contents/Info.plist" >/dev/null || fail "invalid Info.plist"

info "Built $SAVER"
du -sh "$SAVER"
