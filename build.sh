#!/bin/zsh
# Builds "build/Track Tagger.app" for Apple Silicon and Intel. Needs Xcode 26 or later.
#   ./build.sh             builds it
#   ./build.sh --install   also puts it in Applications and opens it
#   QUICK=1 ./build.sh    only for Apple Silicon, while you work on it
#   ./build.sh --dmg       also packs it as dist/Track-Tagger.dmg
set -eu
cd "${0:h}"
version=2.0.0
app="build/Track Tagger.app"

flags=(-c release --arch arm64)
[[ -n ${QUICK:-} ]] || flags+=(--arch x86_64)
swift build $flags
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build $flags --show-bin-path)/TrackTagger" "$app/Contents/MacOS/Track Tagger"
strip -x "$app/Contents/MacOS/Track Tagger"
# SwiftPM notes the oldest macOS as the SDK, and macOS then draws the old controls instead of Liquid Glass.
vtool -set-build-version macos 15.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "$app/Contents/MacOS/Track Tagger" "$app/Contents/MacOS/Track Tagger"
xcrun actool "$PWD/Resources/AppIcon.icon" "$PWD/Resources/Assets.xcassets" --compile "$PWD/$app/Contents/Resources" --platform macosx --minimum-deployment-target 15.0 \
  --app-icon AppIcon --accent-color AccentColor --output-partial-info-plist "$PWD/build/icon.plist" >/dev/null
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string $version "$app/Contents/Info.plist"
codesign --force --options runtime --sign - "$app"
print "Built $app $version"

case ${1:-} in
  --install) ditto "$app" "/Applications/Track Tagger.app" && open "/Applications/Track Tagger.app" ;;
  --dmg) installer/dmg.sh "$app" ;;
esac
