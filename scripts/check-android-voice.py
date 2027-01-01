#!/usr/bin/env python3
"""Checks the libraries and voice typing parts of an Android release bundle and what a phone downloads.

    (cd platforms/android && gradle bundleRelease bundletoolJars)
    python3 scripts/check-android-voice.py
    python3 scripts/check-android-voice.py --without   # a release built with NEPTYPE_VOICE=0 has none of it"""
import argparse
import csv
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "platforms/android/app/build"
MANIFEST = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))
TARGETS = {"arm64-v8a": "aarch64-linux-android", "armeabi-v7a": "armv7-linux-androideabi", "x86_64": "x86_64-linux-android"}
LIBRARIES = ("libneptype_voice.so", "libneptype_voice_jni.so")
MODEL = "voicemodel/assets/voice-model.bin"
LICENCES = "voicemodel/assets/voice-licenses/"
IN_MANIFEST = ("android.permission.RECORD_AUDIO", "android.hardware.microphone", "app.neptype.keyboard.voice.VoiceService")
MOST_LIBRARIES = 6_000_000  # for one processor
MOST_DOWNLOAD = 200_000_000  # Google Play asks before a larger download on mobile data


def need(true, what):
    if not true:
        raise SystemExit("FAILED: " + what)


def alignments(elf):
    """The alignment of every segment that is loaded, of a 64-bit library."""
    start, size, count = struct.unpack_from("<Q", elf, 32)[0], *struct.unpack_from("<HH", elf, 54)
    segments = [struct.unpack_from("<IIQQQQQQ", elf, start + i * size) for i in range(count)]
    return [segment[7] for segment in segments if segment[0] == 1]


def check_page_size(bundle):
    """Google Play refuses an app with any 64-bit library that does not work with 16 KB pages."""
    libraries = [name for name in bundle.namelist() if name.endswith(".so") and "64" in name.split("/")[-2]]
    need(libraries, "the bundle has no 64-bit libraries")
    small = [name for name in libraries if min(alignments(bundle.read(name))) < 16384]
    need(not small, f"these do not work with 16 KB pages: {small}")
    print(f"{len(libraries)} 64-bit libraries work with 16 KB pages")


def check_contents(bundle, folder):
    names = bundle.namelist()
    need(not [name for name in names if "libcactus" in name], "a speech runtime library is packaged on its own")
    for abi, target in TARGETS.items():
        total = 0
        for library in LIBRARIES:
            path = f"base/lib/{abi}/{library}"
            need(path in names, f"{path} is missing")
            total += bundle.getinfo(path).file_size
        voice = Path(folder) / f"{abi}.so"
        voice.write_bytes(bundle.read(f"base/lib/{abi}/libneptype_voice.so"))
        real = target in MANIFEST["runtime"]["targets"]
        need((b"cactus" in voice.read_bytes()) == real, f"{abi} should have the {'real library' if real else 'stub'}")
        need(total <= MOST_LIBRARIES, f"{abi} has {total} bytes of voice libraries")
        subprocess.run([sys.executable, str(ROOT / "scripts/check-voice-library.py"), "library", "--target", target, str(voice)], check=True)
        print(f"{abi}: {'real library' if real else 'stub'}, {total / 1e6:.2f} MB with its bridge")
    models = [name for name in names if name.endswith("voice-model.bin")]
    need(models == [MODEL], f"the model is packaged as {models}")
    need(bundle.getinfo(MODEL).file_size == MANIFEST["model"]["file"]["size"], "the model has the wrong size")
    staged = sorted((ROOT / "build/voice-runtime/licenses").iterdir())
    need(staged, "no licences are staged")
    for licence in staged:
        need(LICENCES + licence.name in names and bundle.read(LICENCES + licence.name) == licence.read_bytes(),
             f"{licence.name} is missing or changed")
    print(f"model once, {bundle.getinfo(MODEL).file_size / 1e6:.2f} MB; {len(staged)} licence files unchanged")


def check_download(path, folder, voice):
    """What an arm64 phone downloads from Google Play."""
    sdk = Path(os.environ.get("ANDROID_HOME") or Path.home() / "Library/Android/sdk")
    aapt = sorted(sdk.glob("build-tools/*/aapt2"))
    need(aapt, "aapt2 is not in the Android SDK")
    java = shutil.which("java", path=os.path.join(os.environ.get("JAVA_HOME", ""), "bin")) or "java"
    tool = [java, "-cp", str(BUILD / "bundletool/*"), "com.android.tools.build.bundletool.BundleToolMain"]
    apks, phone = Path(folder) / "app.apks", Path(folder) / "phone.json"
    phone.write_text(json.dumps({"supportedAbis": ["arm64-v8a", "armeabi-v7a"], "supportedLocales": ["en"],
                                 "screenDensity": 420, "sdkVersion": 35}))
    subprocess.run(tool + ["build-apks", f"--bundle={path}", f"--output={apks}", f"--aapt2={aapt[-1]}", f"--device-spec={phone}"],
                   check=True, stdout=subprocess.DEVNULL)
    if voice:
        with zipfile.ZipFile(apks) as packages:
            pack = next(name for name in packages.namelist() if "voicemodel" in name)
            entry = zipfile.ZipFile(io.BytesIO(packages.read(pack))).getinfo("assets/voice-model.bin")
        need(entry.compress_type == zipfile.ZIP_STORED, "the model is compressed, so Android cannot map it")
    sizes = subprocess.run(tool + ["get-size", "total", f"--apks={apks}", f"--device-spec={phone}"],
                           check=True, capture_output=True, text=True).stdout
    download = int(list(csv.DictReader(io.StringIO(sizes)))[0]["MAX"])
    print(f"download on an arm64 phone: {download / 1e6:.2f} MB")
    need(download < MOST_DOWNLOAD, "the download is 200 MB or more")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("bundle", type=Path, nargs="?", default=BUILD / "outputs/bundle/release/app-release.aab")
    parser.add_argument("--without", action="store_true")
    args = parser.parse_args()
    with zipfile.ZipFile(args.bundle) as bundle, tempfile.TemporaryDirectory() as folder:
        check_page_size(bundle)
        manifest = bundle.read("base/manifest/AndroidManifest.xml")
        declared = [name for name in IN_MANIFEST if name.encode() in manifest]
        if args.without:
            left = [name for name in bundle.namelist() if "voice" in name.lower() and not name.endswith((".dex", ".kotlin_module"))]
            need(not left, f"voice typing is in this release: {left}")
            need(not declared, f"the manifest of this release has {declared}")
            print("no voice typing in this release")
        else:
            need(len(declared) == len(IN_MANIFEST), f"the manifest has only {declared} of {IN_MANIFEST}")
            check_contents(bundle, folder)
        check_download(args.bundle, folder, voice=not args.without)


if __name__ == "__main__":
    main()
