#!/bin/bash
# Check the word rules of voice transcripts on text alone (evaluation/voice/normalization/check.py):
# no recording, speech model or voice library. --update writes its baseline again.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
cargo build --quiet --locked --release --manifest-path "$root/engine/Cargo.toml"
python3 "$root/evaluation/voice/normalization/check.py" "$@"
