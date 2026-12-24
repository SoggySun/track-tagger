#!/bin/zsh
# Packs the app into dist/Track-Tagger.dmg. Finder lays out the window, so macOS may ask to let your terminal control it.
set -eu
name="Track Tagger" volume="/Volumes/Track Tagger" out=dist/Track-Tagger.dmg
[[ ! -e $volume ]] || { print "Eject the $name disk first."; exit 1 }
work=$(mktemp -d)
trap 'hdiutil detach -quiet "$volume" 2>/dev/null || true; rm -r "$work"' EXIT
mkdir -p "$work/disk/.background" dist
ditto "$1" "$work/disk/$name.app"
ln -s /Applications "$work/disk/Applications"
cp installer/window.tiff "$work/disk/.background/"
hdiutil create -quiet -volname "$name" -srcfolder "$work/disk" -fs HFS+ -format UDRW -size 60m "$work/draft.dmg"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$work/draft.dmg"
osascript >/dev/null <<'SCRIPT'
tell application "Finder" to tell disk "Track Tagger"
  open
  set view to container window
  set current view of view to icon view
  set toolbar visible of view to false
  set statusbar visible of view to false
  set pathbar visible of view to false
  set bounds of view to {300, 160, 960, 608}
  set options to icon view options of view
  set arrangement of options to not arranged
  set icon size of options to 128
  set text size of options to 13
  set background picture of options to file ".background:window.tiff"
  set position of item "Track Tagger.app" to {150, 188}
  set position of item "Applications" to {510, 188}
  set extension hidden of item "Track Tagger.app" to true
  update without registering applications
  delay 2
  close view
end tell
SCRIPT
saved=
for _ in {1..10}; do  # Finder saves the layout a moment later
  sync
  LC_ALL=C grep -aq backgroundImageAlias "$volume/.DS_Store" 2>/dev/null && saved=yes && break
  sleep 1
done
[[ -n $saved ]] || { print "Finder did not save the window layout. Run it again."; exit 1 }
cp "$1/Contents/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns"
xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$volume"  # use that icon; Finder drops it if it comes earlier
rm -rf "$volume/.fseventsd"
hdiutil detach -quiet "$volume"
hdiutil convert -quiet "$work/draft.dmg" -format ULMO -ov -o $out
hdiutil verify -quiet $out
shasum -a 256 $out
