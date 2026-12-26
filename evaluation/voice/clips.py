"""Gets the recordings the voice accuracy check uses, and makes the silent and noisy ones.
Everything lands in evaluation/voice/audio/, which Git ignores, except the project's private
recordings: those go to a temporary folder that the check deletes."""
import hashlib
import io
import math
import os
import random
import shutil
import struct
import tarfile
import urllib.request
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
AUDIO = HERE / "audio"
RATE = 16000
CLIP_FIELDS = {"id", "speaker", "sentence", "noise", "sha256", "reference", "accepted"}


class Wrong(Exception):
    """A recording is not the one the manifest names, or cannot be had."""


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def fetch_fleurs(entry, folder=None, download=None):
    """{clip id: path}. Downloads only the start of the pinned archive, and only once."""
    folder = folder or AUDIO / "fleurs"
    paths = {clip["id"]: folder / (clip["id"] + ".wav") for clip in entry["clips"]}
    missing = {c["id"] + ".wav": c for c in entry["clips"]
               if not paths[c["id"]].is_file() or sha256(paths[c["id"]].read_bytes()) != c["sha256"]}
    if missing:
        folder.mkdir(parents=True, exist_ok=True)
        compressed = (download or download_start)(entry)
        # The archive is cut off, so it is unpacked as far as it goes.
        data = zlib.decompressobj(wbits=31).decompress(compressed)
        archive = tarfile.open(fileobj=io.BytesIO(data), mode="r|")
        try:
            for member in archive:
                clip = missing.pop(Path(member.name).name, None)
                if clip:
                    sound = archive.extractfile(member).read()
                    if sha256(sound) != clip["sha256"]:
                        raise Wrong(f"FLEURS clip {clip['id']} is not the pinned one")
                    paths[clip["id"]].write_bytes(sound)
                if not missing:
                    break
        except tarfile.ReadError:
            pass
        if missing:
            raise Wrong(f"{len(missing)} FLEURS clips are not in the part of the archive that was fetched")
    return paths


def download_start(entry):
    needed = entry["archive_bytes_needed"]
    request = urllib.request.Request(entry["archive"].format(revision=entry["revision"]), headers={
        "Range": f"bytes=0-{needed - 1}", "User-Agent": "neptype-voice-check/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return response.read(needed)
    except OSError as error:
        raise Wrong(f"FLEURS cannot be fetched: {error}") from error


def check_private_manifest(manifest):
    """The committed manifest says nothing about a speaker but a number."""
    for name in ("read", "held_out"):
        for clip in manifest[name]["clips"]:
            extra = set(clip) - CLIP_FIELDS
            if extra:
                raise Wrong(f"{name}: a clip has fields that must not be committed: {', '.join(sorted(extra))}")
            if not isinstance(clip.get("speaker"), int):
                raise Wrong(f"{name}: a speaker is a number")


def private_clips(manifest, name):
    """The clips of a set with their reference text and accepted spellings."""
    clips = []
    for clip in manifest[name]["clips"]:
        source = manifest["read"]["sentences"][clip["sentence"] - 1] if name == "read" else clip
        clips.append({"id": clip["id"], "speaker": clip["speaker"], "sha256": clip["sha256"],
                      "reference": source["reference"], "accepted": source.get("accepted", {})})
    return clips


def fetch_private(clips, folder, location=None, token=None):
    """{clip id: path}, or None when this run has no access. The location is a folder or an
    https address that <clip id>.wav is appended to; it comes from the environment, never from
    a committed file."""
    location = os.environ.get("NEPTYPE_VOICE_CLIPS") if location is None else location
    token = os.environ.get("NEPTYPE_VOICE_CLIPS_TOKEN") if token is None else token
    if not location:
        return None
    paths = {}
    for clip in clips:
        name = clip["id"] + ".wav"
        if location.startswith("https://"):
            request = urllib.request.Request(location.rstrip("/") + "/" + name, headers={
                "Accept": "application/vnd.github.raw", "User-Agent": "neptype-voice-check/1.0"})
            if token:
                # Not sent on to where the address redirects.
                request.add_unredirected_header("Authorization", "Bearer " + token)
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    sound = response.read()
            except OSError:
                # Without the address: it is private too.
                raise Wrong(f"recording {clip['id']} cannot be fetched") from None
        else:
            try:
                sound = (Path(location) / name).read_bytes()
            except OSError:
                raise Wrong(f"recording {clip['id']} is not in the folder") from None
        if sha256(sound) != clip["sha256"]:
            raise Wrong(f"recording {clip['id']} is not the one in the manifest")
        paths[clip["id"]] = Path(folder) / name
        paths[clip["id"]].write_bytes(sound)
    return paths


def write_wav(path, samples):
    data = b"".join(struct.pack("<h", max(-32768, min(32767, round(s * 32767)))) for s in samples)
    header = struct.pack("<4sI8sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVEfmt ", 16, 1, 1, RATE, RATE * 2, 2, 16, b"data", len(data))
    path.write_bytes(header + data)


def at_level(samples, dbfs):
    level = math.sqrt(sum(s * s for s in samples) / len(samples))
    return [s * 10 ** (dbfs / 20) / level for s in samples]


def make_fixtures(folder=None):
    """{name: path} of recordings nobody speaks in. The same samples every time."""
    folder = folder or AUDIO / "fixtures"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    dice = random.Random(7)
    seconds = lambda n: range(int(RATE * n))
    white = lambda n: [dice.gauss(0, 1) for _ in seconds(n)]

    def room(n):
        level, samples = 0.0, []
        for _ in seconds(n):
            level = 0.98 * level + dice.gauss(0, 1)
            samples.append(level)
        return samples

    click = [0.0] * RATE * 3
    for i in range(80):
        click[RATE + i] = 0.9 * math.exp(-i / 15) * (-1) ** i
    keys = at_level(room(8), -60)
    for press in range(12):
        for i in range(400):
            keys[int(RATE * (0.5 + 0.6 * press)) + i] += 0.3 * math.exp(-i / 60) * dice.gauss(0, 1)
    fixtures = {
        "digital-silence": [0.0] * RATE * 5,
        "quiet-room": at_level(room(8), -60),
        "hiss": at_level(white(8), -50),
        "near-silent-0.8s": at_level(room(0.8), -55),
        "click": click,
        "keyboard": keys,
        "mains-hum": at_level([sum(math.sin(2 * math.pi * 50 * k * i / RATE) / k for k in (1, 2, 3, 5)) for i in seconds(8)], -30),
        "loud-fan": at_level(room(8), -30),
        "very-loud-hiss": at_level(white(8), -20),
        # A microphone gives zeros while it starts. New ones go last, so the others keep their samples.
        "zeros-then-room": [0.0] * (RATE // 5) + at_level(room(6), -45),
    }
    paths = {}
    for name, samples in fixtures.items():
        paths[name] = folder / (name + ".wav")
        write_wav(paths[name], samples)
    return paths


if __name__ == "__main__":
    import json
    print(len(fetch_fleurs(json.loads((HERE / "manifest.json").read_text(encoding="utf8"))["fleurs"])), "FLEURS clips verified,",
          len(make_fixtures()), "silent and noisy recordings made")
