#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
./Scripts/measure.sh
swift build -c release --product LilLoop
output="$(swift build -c release --show-bin-path)"
app="dist/LIL LOOP.app"
stage="$(mktemp -d .build/package.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
contents="$stage/LIL LOOP.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" dist
cp "$output/LilLoop" "$contents/MacOS/"
cp Packaging/Info.plist "$contents/"
plutil -lint "$contents/Info.plist"
ditto "$output/LilLoop_LoopArt.bundle" "$contents/Resources/LilLoop_LoopArt.bundle"
swift Scripts/Icon.swift "$stage/Loop.iconset"
iconutil -c icns "$stage/Loop.iconset" -o "$contents/Resources/Loop.icns"
# Without an identity from the caller, the one made by local-signing.sh is
# used when it is there. Ad hoc is the last resort: macOS then forgets its
# privacy decisions for the app on every build.
identity="${SIGNING_IDENTITY:-}"
from=()
if [[ -z "$identity" ]]; then
    own="$(./Scripts/local-signing.sh --path)"
    if [[ -e "$own/lilloop-signing.keychain-db" && -e "$own/password" ]]; then
        security unlock-keychain -p "$(<"$own/password")" "$own/lilloop-signing.keychain-db"
        identity="LIL LOOP Local Signing"
        from=(--keychain "$own/lilloop-signing.keychain-db")
    else
        identity="-"
    fi
fi
codesign --force --sign "$identity" $from --timestamp=none "$stage/LIL LOOP.app"
codesign --verify --strict --deep --verbose=2 "$stage/LIL LOOP.app"
"$contents/MacOS/LilLoop" --verify-resources
if [[ -e "$app" ]]; then
    if [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "studio.lilloop.companion" ]]; then
        echo "Unexpected app at $app" >&2
        exit 1
    fi
    # A development re-sign can invalidate the system's previous TCC decision
    # even if the app display name and bundle identifier have not changed.
    beforeDR="$(codesign -d -r- "$app" 2>&1 | sed -n '/designated =>/p' || true)"
    afterDR="$(codesign -d -r- "$stage/LIL LOOP.app" 2>&1 | sed -n '/designated =>/p')"
    if [[ "$beforeDR" != "$afterDR" ]]; then
        echo "The signature changed. macOS may need screen recording access again." >&2
        if [[ "$identity" == "-" ]]; then
            echo "To keep it across builds, run ./Scripts/local-signing.sh once, or set SIGNING_IDENTITY." >&2
        fi
    fi
    # A running local development build may still have a lazy icon or
    # sprite lookup. Keep that bundle alive until the next package clean.
    if pgrep -f "$PWD/$app/Contents/MacOS/LilLoop" >/dev/null; then
        old="$(mktemp -d .build/previous.XXXXXXXX)"
        mv "$app" "$old/LIL LOOP.app"
        echo "The previous build is still open. Quit it to launch the new version."
    else
        mv "$app" "$stage/previous.app"
    fi
fi
mv "$stage/LIL LOOP.app" "$app"
codesign --verify --strict --deep "$app"
echo "Built $PWD/$app"
