#!/bin/zsh
# Builds the copy of LIL LOOP that other people download: from one commit,
# in a folder outside the project. The result does not depend on what is
# being edited here, and no path with a person's name ends up inside it.
#
#   ./Scripts/release.sh build [commit]    build and check the app, leave an Xcode archive
#   ./Scripts/release.sh notarize <app>    send a signed app to Apple, wait, staple the ticket
#   ./Scripts/release.sh package <app>     put a notarized app into a disk image
#   ./Scripts/release.sh check <app|dmg>   say whether it is ready for a stranger's Mac
#
# With a Developer ID identity and its key in a keychain on this Mac, set
# SIGNING_IDENTITY to its name: build signs the app with it, notarize sends it
# to Apple with the notarytool profile NOTARY_PROFILE (default lilloop, an App
# Store Connect API key stored with `notarytool store-credentials`) and
# staples the ticket, and package signs the disk image. Only notarize talks
# to Apple, apart from the signing time that codesign asks for. The first
# package also fetches dmgbuild from PyPI (see Packaging/DMG).
#
# Without such an identity, open the archive that build prints in Xcode,
# choose Distribute App > Direct Distribution, and once Apple has accepted the
# upload, Export Notarized App. Give that app to package.
#
# `package --trial` takes an app that Apple has not signed, for rehearsing
# the steps. The disk image it makes is named TRIAL and Gatekeeper refuses it.
set -euo pipefail
project="${0:A:h:h}"
# RELEASE_ROOT keeps two releases being prepared at once apart.
root="${RELEASE_ROOT:-/tmp/lilloop-release}"
team="${TEAM_ID:-VUZ7Z98BW3}"
bundle="studio.lilloop.companion"
name="LIL LOOP"

# The folder is in a place every account can write to.
room() {
    mkdir -p -m 700 "$root"
    if [[ ! -O "$root" || -L "$root" ]]; then
        echo "$root is not this account's own folder" >&2
        exit 1
    fi
}

# What must hold whoever signed it.
sound() {
    local app="$1" binary="$1/Contents/MacOS/LilLoop" count
    codesign --verify --strict --deep "$app"
    if [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$bundle" ]]; then
        echo "Unexpected app at $app" >&2
        return 1
    fi
    # Notarization needs the hardened runtime, and the app asks for no exception to it.
    if ! grep -q 'flags=.*runtime' <<< "$(codesign -d --verbose=2 "$app" 2>&1)"; then
        echo 'The hardened runtime is off' >&2
        return 1
    fi
    if [[ -n "$(codesign -d --entitlements - "$app" 2>/dev/null)" ]]; then
        echo 'Unexpected entitlements' >&2
        return 1
    fi
    count="$(strings -a "$binary" | grep -c '/Users/' || true)"
    if (( count > 0 )) || nm -a "$binary" | grep -E ' (SO|OSO|SOL) ' >/dev/null; then
        echo 'The binary names files in a home folder or keeps its debug entries' >&2
        return 1
    fi
    # Nothing presses, clicks, types or listens to input in another app.
    # 장난 모드 is the one exception the privacy page describes: it sets a
    # scroll bar's value through Accessibility and posts scroll steps to one
    # window (CGEventPostToPid), so AXUIElementSetAttributeValue is allowed.
    if nm -u "$binary" | grep -E '(_AXUIElementPerformAction|_CGEventPost|_CGEventCreateMouseEvent|_CGEventCreateKeyboardEvent|_CGEventTapCreate|_CGWindowListCreateImage|_CGDisplayCreateImage)$'; then
        echo 'Unexpected input or capture API in release binary' >&2
        return 1
    fi
    # From another folder, so that only what is inside the app is found.
    (cd / && "$binary" --verify-resources)
}

# What a stranger's Mac asks for on top of that. Every line is printed,
# and the result is whether all of them held.
ready() {
    local app="$1" facts missing=0
    facts="$(codesign -d --verbose=2 "$app" 2>&1)"
    line() {
        if (( $1 == 0 )); then print "  ok       $2"; else print "  missing  $2"; missing=1; fi
    }
    grep -q '^Authority=Developer ID Application: ' <<< "$facts" && line 0 'signed with Developer ID' || line 1 'signed with Developer ID'
    grep -qx "TeamIdentifier=$team" <<< "$facts" && line 0 "team $team" || line 1 "team $team"
    grep -q '^Timestamp=' <<< "$facts" && line 0 'signing time from Apple' || line 1 'signing time from Apple'
    xcrun stapler validate -q "$app" >/dev/null 2>&1 && line 0 'notarization ticket attached' || line 1 'notarization ticket attached'
    spctl --assess --type execute "$app" >/dev/null 2>&1 && line 0 'accepted by Gatekeeper' || line 1 'accepted by Gatekeeper'
    return $missing
}

build() {
    local commit
    commit="$(git -C "$project" rev-parse --verify "${1:-HEAD}^{commit}")"
    room
    rm -rf "$root/src" "$root/out"
    mkdir -p "$root/src" "$root/out"
    git -C "$project" archive "$commit" | tar -x -C "$root/src"
    cd "$root/src"
    # The measurements in the commit must be the ones its pictures give.
    local measures=(Artwork/Media/Frames.json Artwork/Media/Action/Atlas.json) before
    before="$(shasum -a 256 $measures)"
    ./Scripts/measure.sh
    if [[ "$before" != "$(shasum -a 256 $measures)" ]]; then
        echo 'The commit holds measurements that its pictures no longer give. Run ./Scripts/measure.sh and commit.' >&2
        exit 1
    fi
    # Apple silicon and Intel in one binary unless ARCHS says otherwise: one
    # build for each, joined with lipo. A single build for both goes through
    # a build system that wants Xcode's Metal toolchain for the .metal files,
    # which the app only copies and compiles when it runs.
    local slices=() a target least
    least="$(plutil -extract LSMinimumSystemVersion raw Packaging/Info.plist)"
    for a in ${=ARCHS:-arm64 x86_64}; do
        target=(-c release --triple "$a-apple-macosx$least" --build-path ".build/release-$a")
        swift build $target --product LilLoop
        slices+=("$(swift build $target --show-bin-path)")
    done
    local output version archive app contents
    output="${slices[1]}"
    version="$(plutil -extract CFBundleShortVersionString raw Packaging/Info.plist)"
    archive="$root/out/$name $version.xcarchive"
    app="$archive/Products/Applications/$name.app"
    contents="$app/Contents"
    mkdir -p "$contents/MacOS" "$contents/Resources" "$archive/dSYMs"
    lipo -create ${^slices}/LilLoop -output "$contents/MacOS/LilLoop"
    # Kept beside the app, not in it, to read crash reports later.
    dsymutil "$contents/MacOS/LilLoop" -o "$archive/dSYMs/LilLoop.dSYM"
    # The debug entries name every source file by its full path.
    codesign --remove-signature "$contents/MacOS/LilLoop"
    strip -S "$contents/MacOS/LilLoop"
    cp Packaging/Info.plist "$contents/"
    plutil -lint "$contents/Info.plist"
    ditto "$output/LilLoop_LoopArt.bundle" "$contents/Resources/LilLoop_LoopArt.bundle"
    swift Scripts/Icon.swift "$root/out/Loop.iconset"
    iconutil -c icns "$root/out/Loop.iconset" -o "$contents/Resources/Loop.icns"
    rm -rf "$root/out/Loop.iconset"
    # Xcode keeps the runtime flag when it signs the app again for Developer ID.
    local signer="-"
    if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
        signer="$SIGNING_IDENTITY"
        codesign --force --options runtime --timestamp --sign "$signer" "$app"
    else
        codesign --force --options runtime --timestamp=none --sign - "$app"
    fi
    sound "$app"
    # The same few facts Xcode writes when it archives an app target.
    cat > "$archive/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>ApplicationProperties</key>
	<dict>
		<key>ApplicationPath</key>
		<string>Applications/$name.app</string>
		<key>Architectures</key>
		<array>
			<string>$(lipo -archs "$contents/MacOS/LilLoop")</string>
		</array>
		<key>CFBundleIdentifier</key>
		<string>$bundle</string>
		<key>CFBundleShortVersionString</key>
		<string>$version</string>
		<key>CFBundleVersion</key>
		<string>$(plutil -extract CFBundleVersion raw Packaging/Info.plist)</string>
		<key>SigningIdentity</key>
		<string>$signer</string>
		<key>Team</key>
		<string>$team</string>
	</dict>
	<key>ArchiveVersion</key>
	<integer>2</integer>
	<key>CreationDate</key>
	<date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
	<key>Name</key>
	<string>$name</string>
	<key>SchemeName</key>
	<string>$name</string>
</dict>
</plist>
EOF
    plutil -lint "$archive/Info.plist"
    print -r -- "$commit" > "$root/out/commit"
    echo "Built commit $commit"
    echo "Archive: $archive"
    echo "App:     $app"
}

# What lays out the disk image window (Packaging/DMG): dmgbuild, pinned, in a
# Python of its own (fetched from PyPI the first time), the background drawn
# by background.swift, and the Applications alias with its own icon.
dmg_tools() {
    local tools="$root/tools" source="$project/Packaging/DMG"
    mkdir -p "$tools"
    if ! "$tools/venv/bin/python" -c 'import dmgbuild' 2>/dev/null; then
        python3 -m venv "$tools/venv"
        "$tools/venv/bin/pip" install --quiet --disable-pip-version-check "dmgbuild==1.6.5"
    fi
    swiftc -O "$source/background.swift" -o "$tools/background"
    swiftc -O "$source/makealias.swift" -o "$tools/makealias"
    "$tools/background" "$tools/background.png" 1
    "$tools/background" "$tools/background@2x.png" 2
    rm -f "$tools/background.tiff"
    tiffutil -cathidpicheck "$tools/background.png" "$tools/background@2x.png" -out "$tools/background.tiff" >/dev/null 2>&1
}

package() {
    local trial=""
    if [[ "${1:-}" == "--trial" ]]; then
        trial="-TRIAL"
        shift
    fi
    local app="${1:?the app to package}" dmg stage
    sound "$app"
    if [[ -z "$trial" ]] && ! ready "$app"; then
        echo 'This app is not ready for other Macs. Use --trial to rehearse with it.' >&2
        exit 1
    fi
    room
    mkdir -p "$root/out"
    dmg="$root/out/LIL-LOOP-$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")-$(lipo -archs "$app/Contents/MacOS/LilLoop" | tr ' ' '-')$trial.dmg"
    dmg_tools
    stage="$(mktemp -d "$root/stage.XXXXXXXX")"
    {
        ditto "$app" "$stage/$name.app"
        "$root/tools/makealias" /Applications "$stage/Applications"
        rm -f "$dmg"
        "$root/tools/venv/bin/python" "$project/Packaging/DMG/build.py" "$project/Packaging/DMG/settings.py" \
            "$name" "$dmg" "app=$stage/$name.app" "background=$root/tools/background.tiff"
    } always {
        rm -rf "$stage"
    }
    if [[ -z "$trial" && -n "${SIGNING_IDENTITY:-}" ]]; then
        codesign --sign "$SIGNING_IDENTITY" --timestamp -i "$bundle.dmg" "$dmg"
        # The image gets its own ticket too, so that a Mac that is offline
        # when the download is opened does not need to ask Apple about it.
        xcrun notarytool submit "$dmg" --keychain-profile "${NOTARY_PROFILE:-lilloop}" --wait --timeout 2h
        xcrun stapler staple "$dmg"
    fi
    check "$dmg" "$trial"
    shasum -a 256 "$dmg"
}

check() {
    local item="${1:?an app or a disk image}" trial="${2:-}" app mount="" result=0
    app="$item"
    {
        if [[ "$item" == *.dmg ]]; then
            hdiutil verify -quiet "$item"
            mount="$(mktemp -d "${TMPDIR:-/tmp}/lilloop-mount.XXXXXXXX")"
            # Read only, and not shown in the Finder.
            hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$item"
            app="$mount/$name.app"
            # A Finder alias that finds /Applications and carries its own icon.
            if [[ "$(swift -e 'import Foundation; print((try? URL(resolvingAliasFileAt: URL(fileURLWithPath: CommandLine.arguments[1]), options: [.withoutUI, .withoutMounting]))?.path ?? "")' "$mount/Applications" 2>/dev/null)" != "/Applications" ]] ||
                ! xattr -p com.apple.ResourceFork "$mount/Applications" >/dev/null 2>&1; then
                echo 'The disk image has no Applications alias with its icon' >&2
                return 1
            fi
        fi
        sound "$app"
        echo "$item"
        if [[ -z "$trial" ]]; then
            ready "$app" || result=1
        fi
    } always {
        if [[ -n "$mount" ]]; then
            hdiutil detach -quiet "$mount" || true
            rmdir "$mount" 2>/dev/null || true
        fi
    }
    if [[ "$item" == *.dmg ]]; then
        # An image without a signature is allowed; the app in it carries its
        # own ticket. A signed image can carry one as well.
        if codesign --verify "$item" 2>/dev/null; then
            xcrun stapler validate -q "$item" >/dev/null 2>&1 && echo '  ok       disk image signed, ticket attached' || echo '  note     disk image signed, no ticket attached'
        else
            echo '  note     disk image not signed'
        fi
    fi
    return $result
}

notarize() {
    local app="${1:?the signed app to notarize}" zip
    sound "$app"
    room
    zip="$(mktemp -d "$root/notary.XXXXXXXX")/$name.zip"
    ditto -c -k --keepParent --norsrc "$app" "$zip"
    xcrun notarytool submit "$zip" --keychain-profile "${NOTARY_PROFILE:-lilloop}" --wait --timeout 2h
    rm -rf "${zip:h}"
    xcrun stapler staple "$app"
    ready "$app"
}

case "${1:-}" in
build) build "${2:-}" ;;
notarize) notarize "${2:-}" ;;
package) shift; package "$@" ;;
check) check "${2:-}" ;;
*)
    sed -n '2,24s/^# \{0,1\}//p' "$0"
    exit 64
    ;;
esac
