#!/bin/bash
# Build a throwaway shadow engine with the experimental guarded pack and start the local typing pad.
# Production files are not modified; everything is built under ${TMPDIR:-/tmp}.
set -euo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ART=$(CDPATH= cd -- "$HERE/.." && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../../.." && pwd)
WORK=${NEPTYPE_DEMO_WORK:-${TMPDIR:-/tmp}/neptype-compressed-typing-demo-${UID}}
export PATH="$HOME/.cargo/bin:$PATH"
PACK="$ART/core_guarded_exact2.pack"
PATCH="$ART/shadow-instrumentation.patch"
MODEL="$ROOT/engine/data/translit.model"
PACK_BYTES=$(wc -c < "$PACK" | tr -d ' ')
PACK_ID=50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7
if [ ! -f "$MODEL" ]; then echo "Missing $MODEL" >&2; exit 1; fi
if [ ! -f "$PACK" ]; then echo "Missing $PACK" >&2; exit 1; fi
echo "[demo] preparing shadow build in $WORK"
rm -rf "$WORK"
mkdir -p "$WORK/engine/data" "$WORK/data" "$WORK/dictionaries"
cp "$ROOT/engine/Cargo.toml" "$ROOT/engine/Cargo.lock" "$ROOT/engine/build.rs" "$WORK/engine/"
cp -R "$ROOT/engine/src" "$WORK/engine/src"
# link all tracked engine data except the huge production pack (not embedded in this build)
for f in "$ROOT"/engine/data/*; do
  b=$(basename "$f")
  [ "$b" = "neptype.pack" ] && continue
  ln -s "$f" "$WORK/engine/data/$b"
done
ln -s "$PACK" "$WORK/data/neptype.pack"
ln -s "$MODEL" "$WORK/data/translit.model"
(
  cd "$WORK"
  patch -p1 --forward --silent < "$PATCH"
)
echo "[demo] building experimental Rust engine (features: external-pack, external-model)…"
CARGO_TARGET_DIR="$WORK/target" cargo build --manifest-path "$WORK/engine/Cargo.toml" --locked --release --lib --features external-pack,external-model >/dev/null
case "$(uname -s)" in
  Darwin) LIB="$WORK/target/release/libneptype_engine.dylib" ;;
  Linux) LIB="$WORK/target/release/libneptype_engine.so" ;;
  *) echo "Unsupported OS for this demo script" >&2; exit 1 ;;
esac
[ -f "$LIB" ] || { echo "Build did not produce $LIB" >&2; exit 1; }
echo "[demo] engine built: $LIB"
export NEPTYPE_REPO_ROOT="$ROOT"
export NEPTYPE_ENGINE_LIBRARY="$LIB"
export NEPTYPE_DICTIONARY_DIR="$WORK/dictionaries"
export NEPTYPE_DATA_DIR="$WORK/data"
export NEPTYPE_SHADOW_PACK_BYTES="$PACK_BYTES"
export NEPTYPE_SHADOW_PACK_ID="$PACK_ID"
exec python3 "$HERE/server.py" --port "${NEPTYPE_DEMO_PORT:-8793}" --open "$@"
