#!/bin/bash
# Build the voice library and the typing engine, then run recordings through both and compare
# with evaluation/voice/baseline.json. Extra arguments go to evaluation/voice/check.py
# (for example --update, --show-held-out, --report out.md).
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
target=$(rustc -vV | sed -n 's/^host: //p')
python3 "$root/scripts/fetch-voice-runtime.py" --target "$target" >/dev/null
cargo build --quiet --locked --release --manifest-path "$root/voice/Cargo.toml"
cargo build --quiet --locked --release --manifest-path "$root/engine/Cargo.toml"
shared=("$root/build/voice-runtime/$target"/libcactus.{so,dylib,dll})
for library in "${shared[@]}"; do
  if [ -f "$library" ]; then set -- --runtime "$library" "$@"; fi
done
python3 "$root/evaluation/voice/check.py" "$@"
