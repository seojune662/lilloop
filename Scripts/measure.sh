#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p .build
if [[ ! -x .build/measure-atlases || Scripts/MeasureAtlases.swift -nt .build/measure-atlases ]]; then
  swiftc -O Scripts/MeasureAtlases.swift -o .build/measure-atlases
fi
.build/measure-atlases "$@"
if [[ ! -x .build/measure-action || Scripts/MeasureAction.swift -nt .build/measure-action ]]; then
  swiftc -O Scripts/MeasureAction.swift -o .build/measure-action
fi
.build/measure-action
