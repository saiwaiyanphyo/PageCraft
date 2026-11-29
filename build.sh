#!/bin/sh
# Builds the pagecraft Mac app with Apple's command-line tools.
#   build/pagecraft        – the program
#   build/pagecraft.app    – a double-clickable app with its icon (drag it into Applications)
set -e
cd "$(dirname "$0")"
mkdir -p build
# One program for both Apple-chip and Intel Macs (the original downloads a separate build per processor).
ARCH="$(uname -m)"
swiftc -O -target "$ARCH-apple-macosx13.4" -swift-version 5 \
    -o "build/pagecraft-$ARCH" Sources/Pagecraft/*.swift
OTHER=x86_64; [ "$ARCH" = x86_64 ] && OTHER=arm64
if swiftc -O -target "$OTHER-apple-macosx13.4" -swift-version 5 \
    -o "build/pagecraft-$OTHER" Sources/Pagecraft/*.swift 2>/dev/null; then
    lipo -create "build/pagecraft-$ARCH" "build/pagecraft-$OTHER" -output build/pagecraft
else
    cp "build/pagecraft-$ARCH" build/pagecraft
fi
cp Resources/icon.png build/icon.png

APP="build/pagecraft.app"
rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/pagecraft "$APP/Contents/MacOS/pagecraft"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/icon.png "$APP/Contents/Resources/icon.png"
# The app draws its own Mac-style icon sizes, then iconutil packs them.
build/pagecraft --make-iconset build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
