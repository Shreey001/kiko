#!/bin/sh
# Vercel build: put the newest Kiko .dmg on the site (from GitHub Releases) and fill in its version.
set -u
cd "$(dirname "$0")"
API="https://api.github.com/repos/Shreey001/kiko/releases/latest"
JSON="$(curl -fsSL "$API" 2>/dev/null || true)"
URL="$(printf '%s' "$JSON" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(http[^"]*\)"/\1/')"
TAG="$(printf '%s' "$JSON" | grep -o '"tag_name": *"[^"]*"' | head -1 | sed 's/.*"v\{0,1\}\([^"]*\)"/\1/')"
if [ -n "$URL" ] && [ -n "$TAG" ]; then
  mkdir -p download
  NAME="Kiko-$TAG.dmg"
  if curl -fsSL -o "download/$NAME" "$URL"; then
    SIZE="$(du -m "download/$NAME" | cut -f1)"
    sed -i.bak "s/Kiko-1\.0\.2\.dmg/$NAME/g; s/Version 1\.0\.2/Version $TAG/g; s/(54 MB)/($SIZE MB)/g" index.html && rm -f index.html.bak
    echo "✓ Kiko $TAG ($SIZE MB) is on the site"
    exit 0
  fi
fi
echo "! couldn't fetch the latest release (is the repo public?); the download links point to GitHub instead"
sed -i.bak 's#/download/Kiko-1\.0\.2\.dmg#https://github.com/Shreey001/kiko/releases/latest#g' index.html && rm -f index.html.bak
exit 0
