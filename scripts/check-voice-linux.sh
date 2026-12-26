#!/bin/bash
# Every voice check on Linux, inside the container whose C library the voice library is for.
#
#   scripts/check-voice-linux.sh glibc    # quay.io/pypa/manylinux2014: glibc 2.17, the oldest supported
#   scripts/check-voice-linux.sh musl     # rust:alpine: musl 1.2, without libc++
#
# It runs as root there: the check without a network needs its own network namespace.
# CI starts it with docker run --privileged (see .github/workflows/shared-engine.yml).
set -euo pipefail
kind="$1"
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
case "$kind" in
  glibc)
    yum install -y -q strace
    # Rust comes from the host. The rest of PATH stays the image's own: its compiler is there.
    export PATH="${CARGO_HOME:-$HOME/.cargo}/bin:/opt/python/cp312-cp312/bin:$PATH" NEPTYPE_OLDEST_GLIBC=2.17;;
  musl)
    apk add --quiet build-base python3 strace util-linux
    # Rust links musl statically otherwise, and such a program cannot open a shared library.
    export RUSTFLAGS='-C target-feature=-crt-static';;
  *) echo "glibc or musl, not: $kind" >&2; exit 1;;
esac
if ls /usr/lib*/libc++.so* /lib*/libc++.so* 2>/dev/null; then echo "this container has libc++, so it proves nothing" >&2; exit 1; fi
rustup component add llvm-tools
target=$(rustc -vV | sed -n 's/^host: //p')
runtime="$root/build/voice-runtime/$target/libcactus.so"
check() { python3 scripts/check-voice-library.py "$@"; }
python3 scripts/fetch-voice-runtime.py --target "$target"
cargo test --locked --release --manifest-path voice/Cargo.toml --no-run
python3 evaluation/voice/clips.py
cargo test --locked --release --manifest-path voice/Cargo.toml
bash scripts/verify-voice-accuracy.sh --streaming
check library --target "$target" voice/target/release/libneptype_voice.so
check run --runtime "$runtime"
check audio --runtime "$runtime" --save "voice/target/audio-$kind"
check dictate --runtime "$runtime"
check allocator --runtime "$runtime"
check swap
check measure --runtime "$runtime" --library voice/target/release/libneptype_voice.so
