#!/usr/bin/env python3
"""Committed accuracy check for the English swipe decoder.

Uses project-authored deterministic synthetic swipe traces over the existing
English vocabulary and a fixed QWERTY geometry. No third-party swipe corpus is
shipped or required. The perturbed sample enforces the committed floor:

    top-1 >= 75% and top-3 >= 85%

The local FUTO sample remains an optional, uncommitted tuning aid.
"""
import argparse
import ctypes
import json
import math
import os
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORDS = ROOT / "engine/data/english-suggestions.tsv"
SAMPLE_SIZE = 360
JITTER = 3.0
FLOOR_TOP1 = 0.75
FLOOR_TOP3 = 0.85

# Fixed phone QWERTY geometry in pixels (same coordinates for points and key frames).
ROWS = [("qwertyuiop", 18.0, 8.0), ("asdfghjkl", 36.0, 62.0), ("zxcvbnm", 54.0, 116.0)]
PITCH = 36.0
KEY_W, KEY_H = 32.0, 43.0


def layout():
    keys, centers = [], {}
    for letters, x0, y in ROWS:
        for i, ch in enumerate(letters):
            cx = x0 + i * PITCH
            cy = y + KEY_H / 2.0
            centers[ch] = (cx, cy)
            keys.append({"letter": ch, "x": cx - KEY_W / 2.0, "y": y, "width": KEY_W, "height": KEY_H})
    return keys, centers


def load_words():
    seen = set()
    rows = []
    for line in WORDS.read_text(encoding="utf8").splitlines():
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        form, score = parts[0], parts[1]
        if len(parts) > 2 or any(c.isspace() for c in form):
            continue
        if not all(c.isascii() and (c.isalpha() or c in "'-") for c in form):
            continue
        key = "".join(c for c in form.lower() if c.isalpha())
        if not (3 <= len(key) <= 10) or key in seen:
            continue
        try:
            value = float(score)
        except ValueError:
            continue
        seen.add(key)
        rows.append((value, form, key))
    rows.sort(key=lambda row: (-row[0], row[1]))
    return rows[:SAMPLE_SIZE]


def trace(key, centers, rng=None):
    points = []
    previous = None
    for ch in key:
        cx, cy = centers[ch]
        if rng is not None:
            cx += rng.uniform(-JITTER, JITTER)
            cy += rng.uniform(-JITTER, JITTER)
        if previous == ch:
            r = 7.0
            points.extend([
                (cx + r, cy), (cx + r, cy - r), (cx - r, cy - r),
                (cx - r, cy + r), (cx + r, cy + r), (cx, cy),
            ])
        else:
            if points:
                px, py = points[-1]
                for step in (1, 2):
                    t = step / 3.0
                    points.append((px + (cx - px) * t, py + (cy - py) * t))
            points.append((cx, cy))
        previous = ch
    return [[round(x, 3), round(y, 3)] for x, y in points]


def default_library():
    env = os.environ.get("NEPTYPE_ENGINE_LIBRARY")
    if env:
        return Path(env)
    candidates = [
        ROOT / "build/shared-engine/libNepTypeEngine.so",
        ROOT / "build/shared-engine/libNepTypeEngine.dylib",
        ROOT / "build/shared-engine/libNepTypeEngine.dll",
        ROOT / "engine/target/release/libneptype_engine.so",
        ROOT / "engine/target/release/libneptype_engine.dylib",
        ROOT / "engine/target/release/neptype_engine.dll",
        ROOT / "engine/target/ci-test/libneptype_engine.so",
        ROOT / "engine/target/ci-test/libneptype_engine.dylib",
        ROOT / "engine/target/ci-test/neptype_engine.dll",
    ]
    return next((path for path in candidates if path.exists()), candidates[0])


class Engine:
    def __init__(self, library):
        path = Path(library).resolve()
        if not path.exists():
            raise SystemExit(f"Shared engine library not found at {path}")
        self.lib = ctypes.CDLL(str(path))
        self.lib.neptype_engine_query.argtypes = [ctypes.c_char_p]
        self.lib.neptype_engine_query.restype = ctypes.c_void_p
        self.lib.neptype_string_destroy.argtypes = [ctypes.c_void_p]
        self.lib.neptype_string_destroy.restype = None

    def query(self, payload):
        request = json.dumps(payload, ensure_ascii=False).encode("utf8")
        raw = self.lib.neptype_engine_query(request)
        if not raw:
            raise RuntimeError(f"engine rejected request {payload!r}")
        try:
            text = ctypes.string_at(raw).decode("utf8")
        finally:
            self.lib.neptype_string_destroy(raw)
        return json.loads(text)


def score_words(engine, keys, centers, rows, rng=None, show=False):
    top1 = top3 = 0
    misses = []
    for _, form, key in rows:
        result = engine.query({
            "op": "swipe",
            "points": trace(key, centers, rng),
            "keys": keys,
            "case": "lower",
        })
        candidates = result.get("candidates", [])
        target = form.lower()
        if candidates[:1] and candidates[0].lower() == target:
            top1 += 1
        if any(c.lower() == target for c in candidates[:3]):
            top3 += 1
        else:
            misses.append((form, candidates[:3]))
        if show:
            print(f"{form}: {candidates[:3]}")
    total = len(rows)
    return top1 / total, top3 / total, misses


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--library", type=Path, default=None)
    parser.add_argument("--show-all", action="store_true")
    parser.add_argument("--floor-top1", type=float, default=FLOOR_TOP1)
    parser.add_argument("--floor-top3", type=float, default=FLOOR_TOP3)
    args = parser.parse_args()

    keys, centers = layout()
    engine = Engine(args.library or default_library())
    warm = engine.query({"op": "swipeWarm", "keys": keys})
    if not warm.get("ready"):
        raise SystemExit(f"swipeWarm failed: {warm}")
    rows = load_words()
    if len(rows) < 300:
        raise SystemExit(f"only {len(rows)} sample words, need at least 300")

    clean1, clean3, _ = score_words(engine, keys, centers, rows, None, args.show_all)
    rng = random.Random(20261222)
    noisy1, noisy3, misses = score_words(engine, keys, centers, rows, rng, args.show_all)

    for word, expected in [("hello", "hello"), ("world", "world"), ("computer", "computer"),
                           ("dont", "don't"), ("iphone", "iPhone")]:
        result = engine.query({
            "op": "swipe",
            "points": trace("".join(c for c in word if c.isalpha()), centers),
            "keys": keys,
            "case": "lower",
        })
        found = [c.lower() for c in result.get("candidates", [])[:3]]
        if expected.lower() not in found:
            raise SystemExit(f"clean sanity failed for {word}: expected {expected}, got {result.get('candidates', [])[:3]}")

    print(f"English swipe evaluation: {len(rows)} words, library={args.library or default_library()}")
    print(f"clean:     top-1 {clean1:.1%}  top-3 {clean3:.1%}")
    print(f"perturbed: top-1 {noisy1:.1%}  top-3 {noisy3:.1%}  (floor {FLOOR_TOP1:.0%}/{FLOOR_TOP3:.0%})")
    if misses and args.show_all:
        for form, got in misses:
            print(f"  miss: {form} -> {got}")
    floor_top1 = max(FLOOR_TOP1, args.floor_top1)
    floor_top3 = max(FLOOR_TOP3, args.floor_top3)
    failed = False
    if noisy1 < floor_top1:
        print(f"FAIL: perturbed top-1 {noisy1:.1%} is below floor {floor_top1:.0%}")
        failed = True
    if noisy3 < floor_top3:
        print(f"FAIL: perturbed top-3 {noisy3:.1%} is below floor {floor_top3:.0%}")
        failed = True
    if failed:
        sys.exit(1)
    print("Passed.")


if __name__ == "__main__":
    main()
