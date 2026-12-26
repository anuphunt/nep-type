#!/usr/bin/env python3
"""Fetch the pinned speech runtime and model into build/voice-runtime, verified by size and SHA-256.

    python3 scripts/fetch-voice-runtime.py                    # this machine's target and the model
    python3 scripts/fetch-voice-runtime.py --target aarch64-apple-ios --target x86_64-apple-darwin
    python3 scripts/fetch-voice-runtime.py --all-targets

voice/vendor/manifest.json names every file. A staged file that already verifies is kept
without any network access, and a file that does not verify is never staged. A target with
no manifest entry is a stub build, which needs nothing. See openspec, voice-runtime.
"""
import argparse
import hashlib
import json
import os
import platform
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "voice/vendor/manifest.json"
STAGE = ROOT / "build/voice-runtime"
MODEL_NAME = "voice-model.bin"


class Mismatch(Exception):
    """A file is not the pinned one."""


def verifies(path, pin):
    if not path.is_file() or path.stat().st_size != pin["size"]:
        return False
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest() == pin["sha256"]


def install(data, pin, destination):
    """Write data to destination only if it is the pinned file, in one rename."""
    if len(data) != pin["size"] or hashlib.sha256(data).hexdigest() != pin["sha256"]:
        raise Mismatch(f"{destination.name}: not the pinned file ({len(data)} bytes, expected {pin['size']})")
    destination.parent.mkdir(parents=True, exist_ok=True)
    pending = destination.with_name(destination.name + f".{os.getpid()}.part")
    try:
        pending.write_bytes(data)
        pending.replace(destination)
    finally:
        pending.unlink(missing_ok=True)


def download(source, pin):
    """The pinned file's bytes from the first address that has it. The hash decides, not the address."""
    problems = []
    for base in source["base_urls"]:
        url = base.format(revision=source["revision"]) + pin["path"]
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "neptype-runtime-fetch/1.0"})
            with urllib.request.urlopen(request, timeout=60) as response:
                data = response.read(pin["size"] + 1)
        except OSError as error:
            problems.append(f"{url}: {error}")
            continue
        if len(data) == pin["size"] and hashlib.sha256(data).hexdigest() == pin["sha256"]:
            return data
        problems.append(f"{url}: not the pinned file")
    raise Mismatch("; ".join(problems))


def fetch(source, pin, destination):
    if not verifies(destination, pin):
        destination.unlink(missing_ok=True)
        install(download(source, pin), pin, destination)


def fetch_library(source, entry, destination):
    """Extract the one pinned shared library from its pinned wheel."""
    if verifies(destination, entry["library"]):
        return
    destination.unlink(missing_ok=True)
    wheel = destination.parent / Path(entry["wheel"]["path"]).name
    fetch(source, entry["wheel"], wheel)
    try:
        with zipfile.ZipFile(wheel) as archive:
            info = archive.getinfo(entry["library"]["member"])
            if info.file_size != entry["library"]["size"]:
                raise Mismatch(f"{destination.name}: wrong size inside the wheel")
            install(archive.read(info), entry["library"], destination)
    finally:
        wheel.unlink(missing_ok=True)


def staged(manifest, targets, stage=STAGE, model=True):
    """(path, pin, how to fetch it) for every file those targets need."""
    runtime, speech = manifest["runtime"], manifest["model"]
    files = []
    entries = {target: runtime["targets"][target] for target in targets if target in runtime["targets"]}
    if entries or model:
        files += [
            (stage / "licenses/RUNTIME-LICENSE", runtime["licence"], lambda p, d: fetch(runtime, p, d)),
            (stage / "licenses/MODEL-LICENSE", speech["licence"], lambda p, d: fetch(speech, p, d)),
            (stage / "licenses/MODEL-NOTICE", speech["notice"], lambda p, d: fetch(speech, p, d)),
        ]
    if model:
        files.append((stage / MODEL_NAME, speech["file"], lambda p, d: fetch(speech, p, d)))
    for target, entry in entries.items():
        if entry["link"] == "static":
            for part in ("archive", "header"):
                files.append((stage / target / Path(entry[part]["path"]).name, entry[part], lambda p, d: fetch(runtime, p, d)))
        else:
            files.append((stage / target / entry["library"]["file"], entry["library"],
                          lambda p, d, entry=entry: fetch_library(runtime, entry, d)))
    return files


def host_target():
    arch = {"arm64": "aarch64", "aarch64": "aarch64", "x86_64": "x86_64", "AMD64": "x86_64", "ARM64": "aarch64"}.get(platform.machine())
    if sys.platform == "darwin":
        # A Python running under Rosetta reports x86_64 on an Apple silicon Mac; that is still a valid target.
        return f"{arch}-apple-darwin"
    if sys.platform == "win32":
        return f"{arch}-pc-windows-msvc"
    return f"{arch}-unknown-linux-{'gnu' if platform.libc_ver()[0] == 'glibc' else 'musl'}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--target", action="append", help="Rust target; repeat for several (default: this machine)")
    parser.add_argument("--all-targets", action="store_true")
    parser.add_argument("--no-model", action="store_true", help="only the runtime files, for example to link a build")
    args = parser.parse_args()
    manifest = json.loads(MANIFEST.read_text(encoding="utf8"))
    targets = list(manifest["runtime"]["targets"]) if args.all_targets else args.target or [host_target()]
    for target in targets:
        if target not in manifest["runtime"]["targets"]:
            print(f"{target}: no speech runtime is published for it; the voice library builds as a stub")
    try:
        for path, pin, get in staged(manifest, targets, model=not args.no_model):
            get(pin, path)
            print("verified", path.relative_to(STAGE))
    except (Mismatch, KeyError, zipfile.BadZipFile) as error:
        raise SystemExit(f"Voice runtime fetch failed, nothing unverified was staged: {error}")


if __name__ == "__main__":
    main()
