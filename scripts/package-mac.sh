#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
DMG="$ROOT/build/Shelfline-$VERSION-mac-arm64.dmg"
STAGING="$ROOT/build/dmg-staging"
MOUNT="$ROOT/build/dmg-check"

./scripts/build-app.sh
codesign --verify --deep --strict build/Shelfline.app
rm -rf "$STAGING" "$MOUNT"
mkdir -p "$STAGING" "$MOUNT"
cp -R build/Shelfline.app "$STAGING/Shelfline.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname Shelfline -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null
hdiutil attach -readonly -mountpoint "$MOUNT" "$DMG" >/dev/null
trap 'hdiutil detach "$MOUNT" >/dev/null 2>&1 || true' EXIT
"$MOUNT/Shelfline.app/Contents/MacOS/Shelfline" --show-line --render-preview="$ROOT/build/packaged-preview.png" >"$ROOT/build/packaged-launch.log" 2>&1
test -s "$ROOT/build/packaged-preview.png"
shasum -a 256 "$DMG" >"$DMG.sha256"
printf '%s\n' "$DMG"
