#!/bin/bash
# Builds build/voice-apple/<platform>/libneptype_voice.a for the Apple apps. The typing engine
# is a Rust static library too, and two of them in one program define the same symbols. So each
# architecture is one object in which only the neptype_voice_ functions are visible.
# A program that links it also links the system's C++ library (-lc++).
# With "stub" as the second argument it builds the stub, which needs no runtime, into
# build/voice-apple-stub/<platform>/. The two kinds share no folder, so neither can be taken for the other.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
platform="${1:-macosx}"
kind="${2:-real}"
case "$platform" in
 iphoneos) targets=(aarch64-apple-ios); system=ios; lowest=17.0;;
 iphonesimulator) targets=(aarch64-apple-ios-sim x86_64-apple-ios); system=ios-simulator; lowest=17.0;;
 macosx) targets=(aarch64-apple-darwin x86_64-apple-darwin); system=macos; lowest=13.0;;
 *) echo "Unsupported Apple platform: $platform" >&2; exit 1;;
esac
case "$kind" in
 real) staging=voice-apple; target_dir="$root/voice/target"; unset NEPTYPE_VOICE_STUB;;
 stub) staging=voice-apple-stub; target_dir="$root/voice/target/stub"; export NEPTYPE_VOICE_STUB=1;;
 *) echo "Unknown kind of voice library: $kind" >&2; exit 1;;
esac
out="$root/build/$staging/$platform"
mkdir -p "$out"
# App and extension may request the same universal library concurrently.
while ! mkdir "$out/.build-lock" 2>/dev/null; do sleep 1; done
work=$(mktemp -d)
trap 'rm -rf "$work"; rmdir "$out/.build-lock"' EXIT
sed -nE 's/^[^/ ].*[ *](neptype_voice_[a-z0-9_]+)\(.*/_\1/p' "$root/shared/include/neptype_voice.h" | sort -u > "$work/visible"
undefined=()
while read -r name; do undefined+=(-u "$name"); done < "$work/visible"
sdk=$(xcrun --sdk "$platform" --show-sdk-version)
slices=()
for target in "${targets[@]}"; do
 rustup target add "$target"
 # Skips what has no pinned runtime (the Intel simulator is a stub).
 [ "$kind" = stub ] || python3 "$root/scripts/fetch-voice-runtime.py" --target "$target" --no-model
 cargo rustc --lib --crate-type staticlib --locked --release --manifest-path "$root/voice/Cargo.toml" --target-dir "$target_dir" --target "$target"
 case "$target" in x86_64-*) arch=x86_64;; *) arch=arm64;; esac
 case "$system" in ios-simulator) os="ios$lowest-simulator";; *) os="$system$lowest";; esac
 xcrun --sdk "$platform" clang++ -std=c++17 -O2 -target "$arch-apple-$os" \
  -c "$root/voice/apple/bad_function_call.cpp" -o "$work/$arch-cxx.o"
 xcrun --sdk "$platform" ld -r -arch "$arch" -platform_version "$system" "$lowest" "$sdk" \
  "${undefined[@]}" -exported_symbols_list "$work/visible" \
  "$work/$arch-cxx.o" "$target_dir/$target/release/libneptype_voice.a" -o "$work/$arch.o"
 xcrun libtool -static "$work/$arch.o" -o "$work/$arch.a"
 slices+=("$work/$arch.a")
done
xcrun lipo -create "${slices[@]}" -output "$out/libneptype_voice.a.staging"
mv "$out/libneptype_voice.a.staging" "$out/libneptype_voice.a"
