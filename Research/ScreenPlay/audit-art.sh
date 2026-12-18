#!/bin/zsh
# Rerun the repository's own atlas measurer in a scratch copy with links
# to only the built-in reach sheets. Never write the main Frames.json.
set -euo pipefail
cd "${0:A:h}"
swift build
scratch="$(mktemp -d .build/atlas.XXXXXXXX)"
trap 'rm -rf "$scratch"' EXIT
cp "$(swift build --show-bin-path)/ScreenPlay" "$scratch/"
mkdir -p "$scratch/LilLoop_LoopArt.bundle" "$scratch/.build" "$scratch/Artwork/Media"
root="${PWD:h:h}"
for f in "$root"/Artwork/Media/{Journey,Play,Indoor}*.png; do
    ln -s "$f" "$scratch/Artwork/Media/"
done
swiftc -O "$root/Scripts/MeasureAtlases.swift" -o "$scratch/measure"
(cd "$scratch" && ./measure --progress && cp .build/Measures.json Artwork/Media/Frames.json)
ln -s ../Artwork/Media "$scratch/LilLoop_LoopArt.bundle/Media"
"$scratch/ScreenPlay" --check --photos
