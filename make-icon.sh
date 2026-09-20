#!/bin/zsh
# Regenerates Resources/AppIcon.icns from make-icon.swift.
set -euo pipefail
cd "${0:A:h}"

TMP="$(mktemp -d)"
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET" Resources
swift make-icon.swift "$TMP/master.png"

for size in 16 32 128 256 512; do
  sips -z $size $size "$TMP/master.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size*2)) $((size*2)) "$TMP/master.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
cp "$TMP/master.png" Resources/AppIcon-preview.png
rm -rf "$TMP"
echo "Wrote Resources/AppIcon.icns"
