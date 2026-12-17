#!/bin/zsh
# Builds Clipframe.app as a universal app (Apple Silicon and Intel) into build/.
#
#   ./build.sh            build build/Clipframe.app
#   ./build.sh release    also zip it into dist/Clipframe.zip for a GitHub release
#
# Needs Xcode or the Xcode Command Line Tools (xcode-select --install).
set -e
cd "${0:A:h}"

VERSION="1.0.4"
BUILD_NUMBER="5"
APP=build/Clipframe.app

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" src/main.swift -o "build/Clipframe-$arch"
done
lipo -create build/Clipframe-arm64 build/Clipframe-x86_64 -output "$APP/Contents/MacOS/Clipframe"
rm build/Clipframe-arm64 build/Clipframe-x86_64

cp icon/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Clipframe</string>
  <key>CFBundleDisplayName</key><string>Clipframe</string>
  <key>CFBundleIdentifier</key><string>work.middleton.clipframe</string>
  <key>CFBundleExecutable</key><string>Clipframe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

# Release builds are always ad-hoc signed, so they behave the same on every Mac.
# Local builds use a signing certificate named "Clipframe Local Signing" if you have one:
# macOS then keeps Clipframe's permissions when you rebuild. Without one, it's ad-hoc too.
ID=""
if [[ "$1" != "release" ]]; then
  ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"Clipframe Local Signing"/ {print $2; exit}')
fi
codesign --force --sign "${ID:--}" "$APP"
echo "Built $PWD/$APP ($(lipo -archs "$APP/Contents/MacOS/Clipframe"))"

if [[ "$1" == "release" ]]; then
  mkdir -p dist
  rm -f dist/Clipframe.zip
  # ditto keeps the app bundle intact (permissions, signature) inside the zip.
  ditto -c -k --keepParent "$APP" dist/Clipframe.zip
  echo "Zipped $PWD/dist/Clipframe.zip ($(du -h dist/Clipframe.zip | cut -f1))"
fi
