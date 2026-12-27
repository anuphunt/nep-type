#!/usr/bin/env python3
"""Build the voice library for Android and stage it for Gradle.

    python3 scripts/fetch-voice-runtime.py --target aarch64-linux-android --target armv7-linux-androideabi
    python3 scripts/build-android-voice.py --abi arm64-v8a --ndk "$ANDROID_HOME/ndk/<version>"

A phone the speech runtime does not support (x86_64) gets a stub, which needs nothing fetched."""
import argparse
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# ABI: (Rust target, NDK linker), as in build-android-engine.py.
TARGETS = {
    "arm64-v8a": ("aarch64-linux-android", "aarch64-linux-android28-clang"),
    "armeabi-v7a": ("armv7-linux-androideabi", "armv7a-linux-androideabi28-clang"),
    "x86_64": ("x86_64-linux-android", "x86_64-linux-android28-clang"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--abi", choices=list(TARGETS), required=True)
    parser.add_argument("--ndk", type=Path, required=True)
    args = parser.parse_args()
    target, linker = TARGETS[args.abi]
    bins = list((args.ndk / "toolchains/llvm/prebuilt").glob("*/bin"))
    if len(bins) != 1 or not (bins[0] / linker).exists():
        raise SystemExit("Android NDK toolchain not found")
    environment = dict(os.environ, PATH=str(Path.home() / ".cargo/bin") + os.pathsep + os.environ.get("PATH", ""))
    environment[f"CARGO_TARGET_{target.upper().replace('-', '_')}_LINKER"] = str(bins[0] / linker)
    # In place of the engine's flags in .cargo/config.toml, which would give this library the engine's name.
    # The name is what the JNI library asks for at run time. Play needs 16 KB pages for 64-bit phones.
    environment["RUSTFLAGS"] = "-C link-arg=-Wl,-soname,libneptype_voice.so -C link-arg=-Wl,-z,max-page-size=16384"
    subprocess.run(["rustup", "target", "add", target], cwd=ROOT / "voice", env=environment, check=True)
    subprocess.run(["cargo", "rustc", "--lib", "--crate-type", "cdylib", "--locked", "--release", "--target", target],
                   cwd=ROOT / "voice", env=environment, check=True)
    built = ROOT / "voice/target" / target / "release/libneptype_voice.so"
    header = subprocess.run([str(bins[0] / "llvm-readelf"), "-d", str(built)], capture_output=True, text=True, check=True).stdout
    if "soname: [libneptype_voice.so]" not in header:
        raise SystemExit("The voice library has the wrong name, so Android could not load it")
    folder = ROOT / "platforms/android/app/build/generated/voice-jni" / args.abi
    folder.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(built, folder / "libneptype_voice.so")
    print("Staged the voice library:", folder)


if __name__ == "__main__":
    main()
