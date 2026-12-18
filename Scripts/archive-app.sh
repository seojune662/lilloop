#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
app="dist/LIL LOOP.app"
if [[ ! -d "$app" ]]; then
    ./Scripts/build-app.sh
fi
codesign --verify --strict --deep --verbose=2 "$app"
plutil -lint "$app/Contents/Info.plist"
binary="$app/Contents/MacOS/LilLoop"
architecture="$(lipo -archs "$binary" | tr ' ' '-')"
out="dist/LIL-LOOP-macOS-$architecture.zip"
stage="$(mktemp -d .build/archive.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
ditto -c -k --keepParent --norsrc "$app" "$stage/app.zip"
ditto -x -k "$stage/app.zip" "$stage/extracted"
copy="$stage/extracted/LIL LOOP.app"
codesign --verify --strict --deep --verbose=2 "$copy"
cmp "$binary" "$copy/Contents/MacOS/LilLoop"
diff -qr Artwork/Media "$copy/Contents/Resources/LilLoop_LoopArt.bundle/Media"
"$copy/Contents/MacOS/LilLoop" --verify-resources
# These are never needed to draw a gesture or to classify an app.
if nm -u "$binary" | grep -E '(_AXUIElementPerformAction|_AXUIElementSetAttributeValue|_CGEventPost|_CGEventCreateMouseEvent|_CGEventTapCreate|_CGWindowListCreateImage|_CGDisplayCreateImage)$'; then
    echo 'Unexpected input or capture API in release binary' >&2
    exit 1
fi
mv "$stage/app.zip" "$out"
shasum -a 256 "$out"
