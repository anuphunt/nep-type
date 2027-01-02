#!/bin/bash
# Build both engines in a throwaway directory and open the side-by-side typing pad.
# Production files are not modified; everything is built under ${TMPDIR:-/tmp}.
set -euo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ART=$(CDPATH= cd -- "$HERE/.." && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../../.." && pwd)
WORK=${NEPTYPE_DEMO_WORK:-${TMPDIR:-/tmp}/neptype-side-by-side-demo-${UID}}
export PATH="$HOME/.cargo/bin:$PATH"

PACK="$ART/core_guarded_exact2.pack"
LEX="$ART/lex.bin.zlib"
SPEL="$ART/speller.bin"
ISSUE_KEYS="$ART/protected_issue_keys.txt"
PATCH="$HERE/phase3-engine.patch"
MODEL="$ROOT/engine/data/translit.model"
PROD_PACK="$ROOT/engine/data/neptype.pack"
PACK_BYTES=$(wc -c < "$PACK" | tr -d ' ')
PACK_ID=50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7

for file in "$PACK" "$LEX" "$SPEL" "$ISSUE_KEYS" "$PATCH" "$MODEL"; do
  [ -f "$file" ] || { echo "Missing $file" >&2; exit 1; }
done
if [ ! -f "$PROD_PACK" ]; then
  echo "[side-by-side] production pack missing; staging it with scripts/engine-data.py"
  NEPTYPE_PACK_ONLY=1 python3 "$ROOT/scripts/engine-data.py" check
fi
if [ ! -f "$PROD_PACK" ]; then
  echo "Missing $PROD_PACK" >&2
  exit 1
fi

rm -rf "$WORK"
mkdir -p "$WORK/old/engine/data" "$WORK/new/engine/data" \
  "$WORK/old-data" "$WORK/new-data" "$WORK/dictionaries"

cp "$ROOT/engine/Cargo.toml" "$ROOT/engine/Cargo.lock" "$ROOT/engine/build.rs" "$WORK/old/engine/"
cp -R "$ROOT/engine/src" "$WORK/old/engine/src"
cp "$ROOT/engine/Cargo.toml" "$ROOT/engine/Cargo.lock" "$ROOT/engine/build.rs" "$WORK/new/engine/"
cp -R "$ROOT/engine/src" "$WORK/new/engine/src"

# Link tracked data (except the huge production pack) for both builds.
for f in "$ROOT"/engine/data/*; do
  b=$(basename "$f")
  [ "$b" = "neptype.pack" ] && continue
  ln -s "$f" "$WORK/old/engine/data/$b"
  ln -s "$f" "$WORK/new/engine/data/$b"
done
ln -s "$LEX" "$WORK/new/engine/data/lex.bin.zlib"
ln -s "$SPEL" "$WORK/new/engine/data/speller.bin"
ln -s "$ISSUE_KEYS" "$WORK/new/engine/data/protected_issue_keys.txt"
(
  cd "$WORK/new"
  patch -p1 --forward --silent < "$PATCH"
)

ln -s "$PROD_PACK" "$WORK/old-data/neptype.pack"
ln -s "$MODEL" "$WORK/old-data/translit.model"
ln -s "$PACK" "$WORK/new-data/neptype.pack"
ln -s "$MODEL" "$WORK/new-data/translit.model"
NEPTYPE_PACK_ONLY=1 python3 "$ROOT/scripts/engine-data.py" stage "$WORK/dictionaries" >/dev/null

# Use the checkout's pinned Rust toolchain regardless of the launch directory.
cd "$ROOT"
echo "[side-by-side] building previous engine…"
CARGO_TARGET_DIR="$WORK/target-old" cargo build --manifest-path "$WORK/old/engine/Cargo.toml" \
  --locked --release --lib --features external-pack,external-model >/dev/null
echo "[side-by-side] building compact shadow engine…"
CARGO_TARGET_DIR="$WORK/target-new" cargo build --manifest-path "$WORK/new/engine/Cargo.toml" \
  --locked --release --lib --features external-pack,external-model >/dev/null

case "$(uname -s)" in
  Darwin)
    OLD_LIB="$WORK/target-old/release/libneptype_engine.dylib"
    NEW_LIB="$WORK/target-new/release/libneptype_engine.dylib"
    ;;
  Linux)
    OLD_LIB="$WORK/target-old/release/libneptype_engine.so"
    NEW_LIB="$WORK/target-new/release/libneptype_engine.so"
    ;;
  *)
    echo "Unsupported OS for this demo script" >&2
    exit 1
    ;;
esac
for lib in "$OLD_LIB" "$NEW_LIB"; do
  [ -f "$lib" ] || { echo "Build did not produce $lib" >&2; exit 1; }
done
echo "[side-by-side] ready: $OLD_LIB vs $NEW_LIB"

export NEPTYPE_REPO_ROOT="$ROOT"
export NEPTYPE_DEMO_OLD_LIB="$OLD_LIB"
export NEPTYPE_DEMO_NEW_LIB="$NEW_LIB"
export NEPTYPE_DEMO_OLD_DATA="$WORK/old-data"
export NEPTYPE_DEMO_NEW_DATA="$WORK/new-data"
export NEPTYPE_DEMO_DICT="$WORK/dictionaries"
export NEPTYPE_DEMO_REPORT="$ART/report.html"
export NEPTYPE_DEMO_PACK_BYTES="$PACK_BYTES"
export NEPTYPE_DEMO_PACK_ID="$PACK_ID"
exec python3 "$HERE/server.py" --port "${NEPTYPE_DEMO_PORT:-8792}" --open "$@"
