#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ ! -x 'dist/LIL LOOP.app/Contents/MacOS/LilLoop' ]]; then
    ./Scripts/build-app.sh
fi
open 'dist/LIL LOOP.app'
