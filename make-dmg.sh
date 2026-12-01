#!/bin/sh
# Builds pagecraft and packs it into a ready-to-install disk image:
#   build/pagecraft-<version>.dmg  (also copied to build/pagecraft.dmg)
# Opening it shows the ram app and the Applications folder side by side with an arrow,
# so installing is one drag. The disk wears the ram icon.
set -e
cd "$(dirname "$0")"
sh build.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist 2>/dev/null || echo 1.0)"
VOL="pagecraft"
STAGE="build/dmg-stage"
RW="build/pagecraft-rw.dmg"
DMG="build/pagecraft-$VERSION.dmg"

rm -rf "$STAGE" "$RW" "$DMG"
mkdir -p "$STAGE/.background"
cp -R build/pagecraft.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
build/pagecraft --make-dmg-background "$STAGE/.background/background.png"
cat > "$STAGE/If pagecraft won't open.txt" <<'TXT'
pagecraft isn't from the App Store and isn't registered with Apple, so the first time
macOS says it can't check it. That's expected; here's how to open it (only once):

1. Drag pagecraft into the Applications folder.
2. Open pagecraft from Applications. macOS shows a warning; click Done (or Cancel).
3. Open System Settings › Privacy & Security, scroll down to Security and click
   "Open Anyway" next to pagecraft. Confirm with your password or Touch ID.
4. pagecraft opens. From now on it opens normally.

On macOS 14 (Sonoma) and older you can instead right-click pagecraft in Applications,
choose Open, then click Open again.

pagecraft needs macOS 13.4 or later and runs on Apple-chip and Intel Macs.
TXT

# A writable image first, so Finder can store the window layout.
hdiutil create -quiet -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW"
rm -rf "$STAGE"
# Detach any older copy that is still mounted under the same name.
[ -d "/Volumes/$VOL" ] && hdiutil detach -quiet "/Volumes/$VOL" -force || true
ATTACH="$(hdiutil attach -readwrite -noverify -noautoopen "$RW" 2>/dev/null | grep Apple_HFS | head -1)"
DEVICE="$(echo "$ATTACH" | awk '{print $1}')"
MOUNT="$(echo "$ATTACH" | sed -E 's/^[^\t]*\t[^\t]*\t//')"
[ -d "$MOUNT" ] || { echo "Couldn't mount the disk image."; exit 1; }
VOL="$(basename "$MOUNT")"

# Lay out the window: background, big icons, app on the left, Applications on the right.
osascript >/dev/null 2>&1 <<APPLESCRIPT || echo "Note: Finder didn't lay out the window (allow Automation for Terminal to get the styled window)."
with timeout of 60 seconds
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 548}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "pagecraft.app" of container window to {160, 200}
    set position of item "Applications" of container window to {480, 200}
    set position of item "If pagecraft won't open.txt" of container window to {320, 318}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
end timeout
APPLESCRIPT

# Show the disk's own icon (the ram).
cp build/pagecraft.app/Contents/Resources/AppIcon.icns "$MOUNT/.VolumeIcon.icns"
if command -v SetFile >/dev/null 2>&1; then SetFile -a C "$MOUNT"; else xattr -wx com.apple.FinderInfo \
  "0000000000000000040000000000000000000000000000000000000000000000" "$MOUNT" 2>/dev/null || true; fi
[ -f "$MOUNT/.VolumeIcon.icns" ] || echo "Note: the disk icon couldn't be added."

chmod -Rf go-w "$MOUNT" 2>/dev/null || true
sync
hdiutil detach -quiet "$DEVICE" || hdiutil detach -quiet "$DEVICE" -force
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG"
rm -f "$RW"
codesign --force --sign - "$DMG" >/dev/null 2>&1 || true
hdiutil verify -quiet "$DMG"
cp -f "$DMG" build/pagecraft.dmg
echo "Built $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
