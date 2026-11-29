#!/bin/sh
# Packs build/pagecraft.app into build/pagecraft.dmg: a disk image holding the app and a
# shortcut to Applications, so installing is one drag. Run build.sh first (or let this run it).
set -e
cd "$(dirname "$0")"
[ -d build/pagecraft.app ] || sh build.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist 2>/dev/null || echo 1.0)"
STAGE="build/dmg-stage"
DMG="build/pagecraft.dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/pagecraft.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -quiet -volname "pagecraft $VERSION" -srcfolder "$STAGE" \
    -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG"
rm -rf "$STAGE"
codesign --force --sign - "$DMG" >/dev/null 2>&1 || true
hdiutil verify -quiet "$DMG"
echo "Built $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
