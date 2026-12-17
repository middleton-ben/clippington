#!/bin/zsh
# Redraws the app icon from AppIcon.swift: writes AppIcon.png (1024×1024) and AppIcon.icns.
# Only needed if you change the icon; the built files are already in this folder.
set -e
cd "${0:A:h}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

xcrun swiftc -O -swift-version 5 AppIcon.swift -o "$TMP/draw-icon"
"$TMP/draw-icon" AppIcon.png

mkdir "$TMP/AppIcon.iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size AppIcon.png --out "$TMP/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) AppIcon.png --out "$TMP/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o AppIcon.icns
echo "Wrote AppIcon.png and AppIcon.icns"
