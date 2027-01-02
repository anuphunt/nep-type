#!/bin/bash
# Builds build/rust-apple/<platform>/libneptype_engine.a for the Apple apps.
# With --test-key as the second argument the engine also accepts word updates signed with the key
# that tests use. That library goes to build/rust-apple-test-key/<platform>/, which no Xcode
# target uses, so it cannot be taken for the one that ships.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
cd "$root/engine"
platform="${1:-macosx}"
case "$platform" in
 iphoneos) targets=(aarch64-apple-ios);;
 iphonesimulator) targets=(aarch64-apple-ios-sim x86_64-apple-ios);;
 macosx) targets=(aarch64-apple-darwin x86_64-apple-darwin);;
 *) echo "Unsupported Apple platform: $platform" >&2; exit 1;;
esac
features=external-pack,external-model
case "${2:-}" in
 "") staging=rust-apple; target_dir="$root/engine/target";;
 --test-key) staging=rust-apple-test-key; target_dir="$root/engine/target/test-key"; features+=,checkout-pack;;
 *) echo "Unknown option: $2" >&2; exit 1;;
esac
python3 "$root/scripts/engine-data.py" check
out="$root/build/$staging/$platform"
mkdir -p "$out"
# App and extension may request the same universal library concurrently.
while ! mkdir "$out/.build-lock" 2>/dev/null; do sleep 1; done
trap 'rmdir "$out/.build-lock"' EXIT
libraries=()
for target in "${targets[@]}"; do
 rustup target add "$target"
 # The dictionary pack and transliteration model ship once, as bundle resources, and
 # are mapped at runtime (neptype_engine_load_data) instead of being linked into the
 # app and every extension or helper.
 cargo build --lib --locked --release --features "$features" --target-dir "$target_dir" --target "$target"
 libraries+=("$target_dir/$target/release/libneptype_engine.a")
done
if [ "${#libraries[@]}" = 1 ]; then cp "${libraries[0]}" "$out/libneptype_engine.a.staging"; else xcrun lipo -create "${libraries[@]}" -output "$out/libneptype_engine.a.staging"; fi
mv "$out/libneptype_engine.a.staging" "$out/libneptype_engine.a"
