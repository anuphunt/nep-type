#!/usr/bin/env python3
"""Check that a built NepType.app holds what its form should: with or without voice typing.

    python3 scripts/check-mac-bundle.py bundle build/NepType.app --voice 1
    python3 scripts/check-mac-bundle.py bundle NepType.app --voice 1 --release   # also signatures and both slices
    python3 scripts/check-mac-bundle.py runtime FILE --minimum 13.0              # the staged x86_64 runtime library
    python3 scripts/check-mac-bundle.py size --arch x86_64 --with FILE --without FILE [--runtime FILE]
"""
import argparse
import hashlib
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "voice/vendor/manifest.json"
STAGE = ROOT / "build/voice-runtime"
MODEL, RUNTIME = "voice-model.bin", "libcactus.dylib"
LICENCES = ("RUNTIME-LICENSE", "MODEL-LICENSE", "MODEL-NOTICE")
VOICE_KEYS = ("NepTypeVoiceMinimumSystem", "NepTypeVoiceArchitectures", "NepTypeAppIdentifier")
MICROPHONE = "com.apple.security.device.audio-input"
OFF = 3  # what the input method's model check ends with where the build turns voice typing off
BUDGET = 6_000_000  # bytes that voice typing may add to each architecture, without the model


class Bad(Exception):
    """The bundle is not what it should be."""


def run(*command):
    done = subprocess.run([str(part) for part in command], capture_output=True)
    if done.returncode:
        raise Bad(f"{Path(str(command[0])).name} failed on {command[-1]}: {done.stderr.decode('utf8', 'replace')[-300:]}")
    return done.stdout.decode("utf8", "replace"), done.stderr.decode("utf8", "replace")


def version(text):
    return tuple(int(part) for part in text.split("."))


def entitlements(path):
    text, _ = run("codesign", "-d", "--entitlements", "-", "--xml", path)
    return plistlib.loads(text.encode()) if text.strip() else {}


def team(path):
    found = re.search(r"^TeamIdentifier=(\S+)$", run("codesign", "-d", "--verbose=2", path)[1], re.M)
    return found.group(1) if found and found.group(1) != "not" else None


def runtime(path, minimum):
    """The x86_64 runtime library is copied as it is, so what it declares is what it needs."""
    if run("xcrun", "lipo", "-archs", path)[0].split() != ["x86_64"]:
        raise Bad(f"{path}: not an x86_64 library")
    needs = re.search(r"minos\s+([\d.]+)", run("xcrun", "vtool", "-show-build", path)[0])
    if not needs or version(needs.group(1)) > version(minimum):
        raise Bad(f"{path} needs macOS {needs.group(1) if needs else 'unknown'}, but voice typing is offered from macOS {minimum}")
    for line in run("otool", "-L", path)[0].splitlines()[1:]:
        name = line.split(" (")[0].strip()
        if not name.startswith(("/usr/lib/", "/System/Library/")) and name != f"@rpath/{RUNTIME}":
            raise Bad(f"{path} depends on {name}")


def bundle(app, voice, release):
    inside = app / "Contents/Resources/Input Methods/NepType Input.app"
    binaries = [app / "Contents/MacOS/NepType", inside / "Contents/MacOS/NepTypeInput"]
    for path in (*binaries, inside / "Contents/Info.plist", app / "Contents/Info.plist"):
        if not path.is_file():
            raise Bad(f"{path} is missing")
    app_info, info = (plistlib.loads((part / "Contents/Info.plist").read_bytes()) for part in (app, inside))
    if "NSMicrophoneUsageDescription" in app_info or MICROPHONE in entitlements(app):
        raise Bad("the app itself asks for the microphone; only the input method may")
    has_library = b"neptype_voice_" in binaries[1].read_bytes()
    if b"neptype_voice_" in binaries[0].read_bytes():
        raise Bad("the app is linked with the voice library; only the input method may be")
    if not voice:
        found = [str(path.relative_to(app)) for path in app.rglob("*") if path.name in (MODEL, RUNTIME, *LICENCES)]
        found += [key for key in ("NSMicrophoneUsageDescription", *VOICE_KEYS) if key in info]
        found += [MICROPHONE] if MICROPHONE in entitlements(inside) else []
        found += ["the voice library"] if has_library else []
        if found:
            raise Bad("this build leaves voice typing out, but holds " + ", ".join(found))
        return
    if not has_library:
        raise Bad("the input method is not linked with the voice library")
    if not info.get("NSMicrophoneUsageDescription", "").strip():
        raise Bad("the input method has no microphone usage description")
    if entitlements(inside) != {MICROPHONE: True}:
        raise Bad(f"the input method's entitlements are {entitlements(inside)}, not only {MICROPHONE}")
    if info.get("NepTypeAppIdentifier") != app_info["CFBundleIdentifier"]:
        raise Bad("the input method names another app than the one that carries it")
    pinned = json.loads(MANIFEST.read_text(encoding="utf8"))["model"]["file"]["sha256"]
    models = list(app.rglob(MODEL))
    if models != [inside / "Contents/Resources" / MODEL]:
        raise Bad(f"{len(models)} copies of {MODEL}, where one belongs in the input method's Resources")
    if hashlib.sha256(models[0].read_bytes()).hexdigest() != pinned:
        raise Bad(f"{MODEL} is not the pinned model")
    for staged in sorted((STAGE / "licenses").iterdir()):
        copy = inside / "Contents/Resources/Licenses" / staged.name
        if not copy.is_file() or copy.read_bytes() != staged.read_bytes():
            raise Bad(f"the licence file {staged.name} is missing or different")
    if "arm64" not in info.get("NepTypeVoiceArchitectures", []):
        raise Bad("voice typing is not turned on for Apple silicon")
    libraries = list(app.rglob(RUNTIME))
    if "x86_64" in info["NepTypeVoiceArchitectures"]:
        if libraries != [inside / "Contents/Frameworks" / RUNTIME]:
            raise Bad(f"{len(libraries)} copies of {RUNTIME}, where one belongs in the input method's Frameworks")
        runtime(libraries[0], info["NepTypeVoiceMinimumSystem"])
        run("codesign", "--verify", "--strict", libraries[0])
    elif libraries:
        raise Bad(f"{RUNTIME} is in a build that turns voice typing off on Intel Macs")
    for arch in run("xcrun", "lipo", "-archs", binaries[1])[0].split():
        if RUNTIME in run("otool", "-arch", arch, "-l", binaries[1])[0]:
            raise Bad(f"{arch}: the input method has a load command for {RUNTIME}")
    if release:
        released(inside, libraries, info["NepTypeVoiceArchitectures"])


def released(inside, libraries, architectures):
    """What only a Developer ID build can show. Prints the model identifier."""
    owner = team(inside)
    for part in [inside, *libraries]:
        if not owner or team(part) != owner:
            raise Bad(f"{part.name} is not signed with the input method's Team ID")
        if "runtime" not in run("codesign", "-d", "--verbose=2", part)[1].split("flags=")[-1].split("\n")[0]:
            raise Bad(f"{part.name} is not signed with hardened runtime")
    models = {run("arch", f"-{arch}", inside / "Contents/MacOS/NepTypeInput", "--voice-check", "--require-model")[0].strip().splitlines()[-1]
              for arch in architectures}
    if len(models) != 1:
        raise Bad(f"the slices report different models: {sorted(models)}")
    for arch in {"arm64", "x86_64"} - set(architectures):
        done = subprocess.run(["arch", f"-{arch}", str(inside / "Contents/MacOS/NepTypeInput"), "--voice-check", "--require-model"], capture_output=True)
        if done.returncode != OFF:
            raise Bad(f"{arch}: the input method does not say that voice typing is turned off (status {done.returncode})")
    print(models.pop())


def size(arch, with_voice, without, runtime_library):
    def slice_size(path):
        found = re.search(rf"architecture {arch}\n(?:.*\n)*?\s+size (\d+)", run("xcrun", "lipo", "-detailed_info", path)[0])
        return int(found.group(1)) if found else Path(path).stat().st_size
    added = slice_size(with_voice) - slice_size(without) + (Path(runtime_library).stat().st_size if runtime_library else 0)
    print(f"{arch}: voice typing adds {added / 1e6:.2f} MB without the model (at most {BUDGET / 1e6:.0f} MB)")
    if added > BUDGET:
        raise Bad(f"{arch}: voice typing adds {added} bytes, more than {BUDGET}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    checked = commands.add_parser("bundle")
    checked.add_argument("app", type=Path)
    checked.add_argument("--voice", choices=["0", "1"], required=True)
    checked.add_argument("--release", action="store_true")
    library = commands.add_parser("runtime")
    library.add_argument("file", type=Path)
    library.add_argument("--minimum", required=True)
    sizes = commands.add_parser("size")
    sizes.add_argument("--arch", required=True)
    sizes.add_argument("--with", dest="with_voice", required=True)
    sizes.add_argument("--without", required=True)
    sizes.add_argument("--runtime")
    args = parser.parse_args()
    try:
        if args.command == "bundle":
            bundle(args.app, args.voice == "1", args.release)
        elif args.command == "runtime":
            runtime(args.file, args.minimum)
        else:
            size(args.arch, args.with_voice, args.without, args.runtime)
    except Bad as problem:
        sys.exit(f"{problem}")


if __name__ == "__main__":
    main()
