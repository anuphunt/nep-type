#!/bin/bash
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v cargo >/dev/null; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs -o "${TMPDIR:-/tmp}/neptype-rustup.sh"
  sh "${TMPDIR:-/tmp}/neptype-rustup.sh" -y --profile minimal --no-modify-path
fi
cd "$root/engine"
rustup target add wasm32-unknown-unknown
if ! command -v wasm-bindgen >/dev/null || [ "$(wasm-bindgen --version)" != "wasm-bindgen 0.2.130" ]; then
  cargo install wasm-bindgen-cli --version 0.2.130 --locked
fi
python3 "$root/scripts/engine-data.py" check
# The web target needs only a cdylib. Producing native archives as well and
# running LTO copies the large embedded pack through extra compiler passes,
# exceeding small hosted builders' memory limits.
CARGO_PROFILE_RELEASE_LTO=false CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 \
  cargo rustc --lib --crate-type cdylib --locked --release --jobs 1 --target wasm32-unknown-unknown
# Website tests run in parallel and one of them rebuilds the engine while others read it.
# Generate into a separate folder, then rename, so a reader never sees a half-written file.
out="$root/landing-page/engine-build"
mkdir -p "$out"
staged=$(mktemp -d "$out/.new.XXXXXX")
trap 'rm -rf "$staged"' EXIT
wasm-bindgen --target web --out-dir "$staged" --out-name neptype_engine target/wasm32-unknown-unknown/release/neptype_engine.wasm
for file in "$staged"/*; do mv -f "$file" "$out/"; done
