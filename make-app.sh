#!/bin/bash
# Builds Kiko.app (menu bar app with its own icon) next to this script.
set -e
cd "$(dirname "$0")"

echo "› building…"
swift build -c release
BIN="$(swift build -c release --show-bin-path)"

APP="Kiko.app"
VERSION="$(cat VERSION 2>/dev/null || echo 1.0.0)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
rm -rf "$APP" build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/Kiko.iconset
cp "$BIN/Kiko" "$APP/Contents/MacOS/Kiko"
cp -R Sources/Kiko/Sprites "$APP/Contents/Resources/Sprites"

# Now Playing helper (MediaRemoteAdapter, BSD-3, from boring.notch): read through /usr/bin/perl
mkdir -p "$APP/Contents/Frameworks"
cp -R Vendor/MediaRemoteAdapter.framework "$APP/Contents/Frameworks/"
cp Vendor/mediaremote-adapter.pl "$APP/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES "$APP/Contents/Resources/"

echo "› making the icon…"
for s in 16 32 128 256 512; do
  sips -z $s $s AppIcon-1024.png --out "build/Kiko.iconset/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d AppIcon-1024.png --out "build/Kiko.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/Kiko.iconset -o "$APP/Contents/Resources/Kiko.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Kiko</string>
  <key>CFBundleDisplayName</key><string>Kiko</string>
  <key>CFBundleIdentifier</key><string>np.shreejan.kiko</string>
  <key>CFBundleExecutable</key><string>Kiko</string>
  <key>CFBundleIconFile</key><string>Kiko</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsUsageDescription</key><string>Kiko shows your next event in the notch and reminds you before it starts.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Kiko shows your next event in the notch and reminds you before it starts.</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>Kiko says hello when your AirPods or other Bluetooth devices connect.</string>
  <key>NSHumanReadableCopyright</key><string>Kiko $VERSION · GPL-3.0 · Made in Nepal 🎋</string>
  <key>NSAppleEventsUsageDescription</key><string>Kiko controls Music and Spotify from the notch.</string>
</dict></plist>
PLIST

# Sign with a fixed identity rule, so macOS treats every rebuild as the same app and
# keeps the permissions you granted (Accessibility, Calendars, Bluetooth).
codesign --force -s - "$APP/Contents/Frameworks/MediaRemoteAdapter.framework" >/dev/null 2>&1 || true
codesign --force -s - --identifier np.shreejan.kiko \
  -r='designated => identifier "np.shreejan.kiko"' "$APP" >/dev/null 2>&1 \
  || codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true
rm -rf build
echo "✓ done: $(pwd)/$APP  (Kiko $VERSION, build $BUILD)"
