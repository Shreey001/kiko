#!/bin/bash
# Builds Kiko.app, then packs it into dist/Kiko-<version>.dmg: open it, drag Kiko into Applications.
set -e
cd "$(dirname "$0")"
bash make-app.sh
VERSION="$(cat VERSION 2>/dev/null || echo 1.0.0)"
DMG="dist/Kiko-$VERSION.dmg"

echo "› packing $DMG…"
STAGE="$(mktemp -d)/Kiko"
mkdir -p "$STAGE" dist
cp -R Kiko.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
# The disk shows Kiko's icon (needs Xcode's SetFile; skipped quietly if it isn't there).
cp Kiko.app/Contents/Resources/Kiko.icns "$STAGE/.VolumeIcon.icns"
SetFile -a C "$STAGE" 2>/dev/null || true

rm -f "$DMG"
hdiutil create -volname "Kiko $VERSION" -srcfolder "$STAGE" -ov -format UDZO -imagekey zlib-level=9 "$DMG" >/dev/null
rm -rf "$(dirname "$STAGE")"
echo "✓ done: $(pwd)/$DMG  ($(du -h "$DMG" | cut -f1 | xargs))"
