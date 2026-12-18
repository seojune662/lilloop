#!/bin/zsh
# Launches the test page in Electron, at one of the three accessibility
# levels, and prints the process id. The window is shown without taking
# the keyboard. Close it with: kill $(cat <out>/pid)
#
#   launch.sh <path to Electron binary> <out folder> [off|basic|complete]
#
# The census tool must be built first (swift build -c release).
set -e
ELECTRON="$1"; OUT="$2"; LEVEL="${3:-complete}"
HERE="${0:A:h}"; CENSUS="$HERE/../../.build/release/census"
[ -x "$ELECTRON" ] && [ -n "$OUT" ] || { echo "usage: launch.sh <Electron binary> <out folder> [off|basic|complete]"; exit 64; }
[ -f "$OUT/pid" ] && kill "$(cat "$OUT/pid")" 2>/dev/null || true
rm -rf "$OUT"; mkdir -p "$OUT/profile"
nohup "$ELECTRON" "$HERE" --user-data-dir="$OUT/profile" "$OUT" > "$OUT/log.txt" 2>&1 &
for i in $(seq 1 60); do [ -f "$OUT/truth.json" ] && break; sleep 0.25; done
PID=$(python3 -c "import json;print(json.load(open('$OUT/truth.json'))['pid'])"); echo "$PID" > "$OUT/pid"
count() { python3 -c "import json;print(len(json.load(open('$OUT/truth.json'))['features']))"; }
if [ "$LEVEL" != "off" ]; then
  # Basic: one question about the application element's role.
  "$CENSUS" trigger --pid "$PID" --truth "$OUT/truth.json" > /dev/null
  if [ "$LEVEL" = "complete" ]; then
    # Complete: the attribute assistive apps set. It takes about two seconds.
    "$CENSUS" switch --pid "$PID" > /dev/null
    for i in $(seq 1 60); do [ "$(count)" -ge 5 ] && break; sleep 0.25; done
  fi
fi
sleep 0.5
echo "pid $PID · $(count) features · truth $OUT/truth.json"
