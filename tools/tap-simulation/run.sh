#!/bin/sh
# Simulated typing with imprecise taps: nearest key vs KeyDecoder. Usage: run.sh [tune|report]
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
out="$root/build/tap-simulation"
mkdir -p "$out"
python3 "$root/tools/tap-simulation/words.py" >/dev/null
xcrun swiftc -O -module-name TapSimulation \
  "$root/platforms/ios/NepTypeKeyboard/KeyDecoder.swift" \
  "$root/platforms/ios/NepTypeKeyboard/KeyLetterModel.swift" \
  "$root/tools/tap-simulation/main.swift" -o "$out/tap-simulation"
mode=${1:-report}
[ "$#" -gt 0 ] && shift
"$out/tap-simulation" "$mode" "$out" "$@"
