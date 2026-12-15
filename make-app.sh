#!/bin/bash
# Builds Kiko.app (menu bar app with its own icon) next to this script.
set -e
cd "$(dirname "$0")"

echo "› building…"
swift build -c release
BIN="$(swift build -c release --show-bin-path)"

APP="Kiko.app"
rm -rf "$APP" build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/Kiko.iconset
cp "$BIN/Kiko" "$APP/Contents/MacOS/Kiko"
cp -R Sources/Kiko/Sprites "$APP/Contents/Resources/Sprites"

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
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true
rm -rf build
echo "✓ done: $(pwd)/$APP  (drag it into Applications if you like)"
