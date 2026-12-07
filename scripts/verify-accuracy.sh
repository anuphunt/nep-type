#!/bin/bash
# Build the shared engine from the working tree, then run the accuracy check against its baseline.
# Extra arguments go to evaluation/verify/verify.py (for example --quick, --update, --report out.md).
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bash "$root/scripts/build-shared-engine.sh" >/dev/null
python3 "$root/evaluation/verify/verify.py" "$@"
