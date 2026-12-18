#!/bin/zsh
# Run the same native app with a separate identifier. This debug bundle has
# an in-memory profile. No monitoring, game saves or photo permissions.
set -euo pipefail
cd "${0:A:h}/.."
swift build
output="$(swift build --show-bin-path)"
stage="$(mktemp -d .build/preview.XXXXXXXX)"
app="$stage/Loop Preview.app"
c="$app/Contents"
mkdir -p "$c/MacOS" "$c/Resources"
cp "$output/LilLoop" "$c/MacOS/"
cp Packaging/Info.plist "$c/"
plutil -replace CFBundleIdentifier -string studio.lilloop.preview "$c/Info.plist"
for key in CFBundleName CFBundleDisplayName; do
    plutil -replace "$key" -string 'Loop Preview' "$c/Info.plist"
done
ditto "$output/LilLoop_LoopArt.bundle" "$c/Resources/LilLoop_LoopArt.bundle"
if [[ ${1:-} == '--workprint' ]];then
    ./Scripts/measure.sh --progress
    cp .build/Measures.json "$c/Resources/LilLoop_LoopArt.bundle/Media/Frames.json"
fi
codesign --force -s - --timestamp=none "$app"
codesign --verify --strict --deep "$app"
echo "$PWD/$app"
