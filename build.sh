#!/bin/zsh
# Builds Clippington.app as a universal app (Apple Silicon and Intel) into build/.
#
#   ./build.sh            build build/Clippington.app
#   ./build.sh release    also zip it into dist/Clippington.zip for a GitHub release
#
# Needs Xcode or the Xcode Command Line Tools (xcode-select --install).
set -e
cd "${0:A:h}"

VERSION="2.1.5"
BUILD_NUMBER="13"
APP=build/Clippington.app

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" src/main.swift -o "build/Clippington-$arch"
done
lipo -create build/Clippington-arm64 build/Clippington-x86_64 -output "$APP/Contents/MacOS/Clippington"
rm build/Clippington-arm64 build/Clippington-x86_64

cp icon/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Clippington</string>
  <key>CFBundleDisplayName</key><string>Clippington</string>
  <key>CFBundleIdentifier</key><string>work.middleton.clippington</string>
  <key>CFBundleExecutable</key><string>Clippington</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

# Release builds are always ad-hoc signed, so they behave the same on every Mac.
# Local builds use a signing certificate named "Clippington Local Signing" if you have one:
# macOS then keeps Clippington's permissions when you rebuild. Without one, it's ad-hoc too.
# A certificate made under the app's old name, "Clipframe Local Signing", also works.
ID=""
if [[ "$1" != "release" ]]; then
  ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"(Clippington|Clipframe) Local Signing"/ {print $2; exit}')
fi
codesign --force --sign "${ID:--}" "$APP"
echo "Built $PWD/$APP ($(lipo -archs "$APP/Contents/MacOS/Clippington"))"

if [[ "$1" == "release" ]]; then
  mkdir -p dist
  rm -f dist/Clippington.zip
  # ditto keeps the app bundle intact (permissions, signature) inside the zip.
  ditto -c -k --keepParent "$APP" dist/Clippington.zip
  echo "Zipped $PWD/dist/Clippington.zip ($(du -h dist/Clippington.zip | cut -f1))"
fi
