#!/bin/zsh
set -eu
cd "${0:A:h}/.."
swift build
"$(swift build --show-bin-path)/LilLoop" --inspect-ui "$@"
