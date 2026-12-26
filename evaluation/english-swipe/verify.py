#!/usr/bin/env python3
"""Committed accuracy check for the English swipe decoder.

Uses project-authored deterministic synthetic swipe traces over the whole
eligible English vocabulary and a fixed QWERTY geometry. The realistic noisy
sample enforces the committed floor. A separate fixture holds fixed test-word
traces recorded on the Android and iOS keyboards and is replayed unchanged.
No third-party swipe corpus or user data is committed or required.

    realistic top-1 >= 64.0% and top-3 >= 80.5%
    recorded  top-1 >= 95.0% and top-3 >= 100.0%

The local FUTO sample remains an optional, uncommitted tuning aid.
"""
import argparse
import ctypes
import json
import math
import os
import random
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORDS = ROOT / "engine/data/english-suggestions.tsv"
HAND_TRACES = Path(__file__).resolve().parent / "hand-traces.json"
SAMPLE_SIZE = 1200
SAMPLE_SEED = 20261225
TRACE_SEED = 20261226
FLOOR_TOP1 = 0.64
FLOOR_TOP3 = 0.805
HAND_FLOOR_TOP1 = 0.95
HAND_FLOOR_TOP3 = 1.0

# Realistic finger-path noise. Distances are pixels on the fixed geometry below.
JITTER_STD = 7.0
START_OFFSET = 14.0
OVERSHOOT = 1.6
TREMOR_AMPLITUDE = (3.5, 6.0)

# Fixed phone QWERTY geometry in pixels (same coordinates for points and key frames).
ROWS = [("qwertyuiop", 18.0, 8.0), ("asdfghjkl", 36.0, 62.0), ("zxcvbnm", 54.0, 116.0)]
PITCH = 36.0
KEY_W, KEY_H = 32.0, 43.0

CLEAN_SANITY = [
    ("hello", "hello"),
    ("world", "world"),
    ("computer", "computer"),
    ("coffee", "coffee"),
    ("letter", "letter"),
    ("dont", "don't"),
    ("iphone", "iPhone"),
    ("nepal", "Nepal"),
    ("its", "its"),
    ("its", "it's"),
    ("well", "well"),
    ("well", "we'll"),
    ("were", "were"),
    ("were", "we're"),
    ("hell", "hell"),
    ("hell", "he'll"),
    ("shell", "shell"),
    ("shell", "she'll"),
]


def layout():
    keys, centers = [], {}
    for letters, x0, y in ROWS:
        for i, ch in enumerate(letters):
            cx = x0 + i * PITCH
            cy = y + KEY_H / 2.0
            centers[ch] = (cx, cy)
            keys.append({"letter": ch, "x": cx - KEY_W / 2.0, "y": y, "width": KEY_W, "height": KEY_H})
    return keys, centers


def key_of(form):
    return "".join(c for c in form.lower() if c.isalpha())


def eligible_words():
    """Every distinct spelling the swipe decoder can consider, keeping the highest score."""
    rows = {}
    for line in WORDS.read_text(encoding="utf8").splitlines():
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 2:
            continue
        form, score = parts
        if any(c.isspace() for c in form):
            continue
        if not all(c.isascii() and (c.isalpha() or c in "'-") for c in form):
            continue
        key = key_of(form)
        if not (2 <= len(key) <= 32):
            continue
        collapsed = 1 + sum(1 for a, b in zip(key, key[1:]) if a != b)
        if collapsed < 2:
            continue
        try:
            value = float(score)
        except ValueError:
            continue
        previous = rows.get(form)
        if previous is None or value > previous[0]:
            rows[form] = (value, form, key)
    return list(rows.values())


def length_band(key):
    size = len(key)
    if size <= 3:
        return "0-3"
    if size <= 5:
        return "4-5"
    if size <= 7:
        return "6-7"
    if size <= 9:
        return "8-9"
    if size <= 12:
        return "10-12"
    return "13+"


def frequency_band(score):
    if score >= 80:
        return "high"
    if score >= 70:
        return "mid-high"
    if score >= 60:
        return "mid"
    if score >= 40:
        return "low"
    return "tail"


def stratified_sample(rows, target=SAMPLE_SIZE):
    rng = random.Random(SAMPLE_SEED)
    special = [r for r in rows if "'" in r[1] or any(c.isupper() for c in r[1])]
    picked = {r[1] for r in special}
    target = min(target, len(rows))
    need = max(0, target - len(picked))
    cells = defaultdict(list)
    for row in rows:
        if row[1] not in picked:
            cells[(length_band(row[2]), frequency_band(row[0]))].append(row)
    order = sorted(cells)
    for key in order:
        rng.shuffle(cells[key])
    quota = {}
    capacity = {}
    for key in order:
        quota[key] = min(3, len(cells[key]))
        capacity[key] = len(cells[key]) - quota[key]
    remaining = need - sum(quota.values())
    weights = {key: math.sqrt(len(cells[key])) for key in order}
    while remaining > 0:
        open_keys = [key for key in order if capacity[key] > 0]
        if not open_keys:
            break
        total = sum(weights[key] for key in open_keys)
        allocated = 0
        shares = []
        for key in open_keys:
            share = remaining * weights[key] / total
            add = min(capacity[key], int(share))
            quota[key] += add
            capacity[key] -= add
            allocated += add
            shares.append((share - add, key))
        remaining -= allocated
        if allocated == 0:
            _, key = max(shares, key=lambda item: (item[0], item[1]))
            quota[key] += 1
            capacity[key] -= 1
            remaining -= 1
    for key in order:
        for row in cells[key][:quota[key]]:
            picked.add(row[1])
    return sorted((row for row in rows if row[1] in picked), key=lambda row: row[1])


def gauss(rng):
    # Box-Muller from rng.random() keeps the sample deterministic across Python versions.
    u = max(rng.random(), 1e-12)
    v = rng.random()
    return math.sqrt(-2.0 * math.log(u)) * math.cos(2.0 * math.pi * v)


def catmull_rom(points, samples_per=8):
    if len(points) < 2:
        return list(points)
    extended = [points[0]] + points + [points[-1]]
    out = []
    for i in range(1, len(extended) - 2):
        p0, p1, p2, p3 = extended[i - 1], extended[i], extended[i + 1], extended[i + 2]
        for step in range(samples_per):
            t = step / samples_per
            t2, t3 = t * t, t * t * t
            x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            out.append((x, y))
    out.append(points[-1])
    return out


def resample_polyline(points, count):
    cumulative = [0.0]
    for i in range(1, len(points)):
        cumulative.append(cumulative[-1] + math.dist(points[i - 1], points[i]))
    total = cumulative[-1]
    if total <= 0 or count < 2:
        return [[round(points[0][0], 3), round(points[0][1], 3)]]
    out = []
    j = 0
    for k in range(count):
        distance = total * k / (count - 1)
        while j + 2 < len(points) and cumulative[j + 1] < distance:
            j += 1
        segment = cumulative[j + 1] - cumulative[j]
        t = 0.0 if segment <= 0 else (distance - cumulative[j]) / segment
        x = points[j][0] + (points[j + 1][0] - points[j][0]) * t
        y = points[j][1] + (points[j + 1][1] - points[j][1]) * t
        out.append([round(x, 3), round(y, 3)])
    return out


def clean_trace(key, centers):
    points = []
    previous = None
    for ch in key:
        cx, cy = centers[ch]
        if previous == ch:
            r = 7.0
            points.extend([
                (cx + r, cy), (cx + r, cy - r), (cx - r, cy - r),
                (cx - r, cy + r), (cx + r, cy + r), (cx, cy),
            ])
        else:
            points.append((cx, cy))
        previous = ch
    return [[round(x, 3), round(y, 3)] for x, y in points]


def realistic_trace(key, centers, rng):
    waypoints = []
    previous = None
    previous_point = None
    for index, ch in enumerate(key):
        cx, cy = centers[ch]
        jitter_x = max(-11.0, min(11.0, gauss(rng) * JITTER_STD))
        jitter_y = max(-14.0, min(14.0, gauss(rng) * JITTER_STD * 1.1))
        px, py = cx + jitter_x, cy + jitter_y
        if index == 0 or index == len(key) - 1:
            px = cx + rng.uniform(-START_OFFSET, START_OFFSET)
            py = cy + rng.uniform(-START_OFFSET * 1.25, START_OFFSET * 1.25)
        if previous == ch:
            radius = rng.uniform(8.0, 13.0)
            angle = rng.uniform(-0.6, 0.6)
            loop = [
                (px + radius * math.cos(angle), py + radius * math.sin(angle)),
                (px + radius * math.cos(angle + 1.8), py + radius * math.sin(angle + 1.8)),
                (px + radius * 1.15 * math.cos(angle + 3.6), py + radius * 1.15 * math.sin(angle + 3.6)),
                (px + radius * math.cos(angle + 5.2), py + radius * math.sin(angle + 5.2)),
                (px, py),
            ]
            waypoints.extend((x + gauss(rng) * 1.2, y + gauss(rng) * 1.2) for x, y in loop)
        else:
            if previous_point is not None and index < len(key) - 1:
                vx, vy = px - previous_point[0], py - previous_point[1]
                length = math.hypot(vx, vy) or 1.0
                nx, ny = centers[key[index + 1]]
                wx, wy = nx - cx, ny - cy
                next_length = math.hypot(wx, wy) or 1.0
                turn = (vx / length) * (wx / next_length) + (vy / length) * (wy / next_length)
                if turn < 0.65:
                    overshoot = rng.uniform(3.0, 9.0) * OVERSHOOT
                    waypoints.append((
                        px + vx / length * overshoot + gauss(rng) * 1.5,
                        py + vy / length * overshoot + gauss(rng) * 1.5,
                    ))
            waypoints.append((px, py))
        previous = ch
        previous_point = (px, py)
    dense = catmull_rom(waypoints, samples_per=8)
    phase1, phase2 = rng.uniform(0, 2 * math.pi), rng.uniform(0, 2 * math.pi)
    wavelength1, wavelength2 = rng.uniform(28, 55), rng.uniform(12, 24)
    amplitude1 = rng.uniform(*TREMOR_AMPLITUDE)
    amplitude2 = rng.uniform(0.4, 1.0)
    noisy = []
    traveled = 0.0
    for index, (x, y) in enumerate(dense):
        if index > 0:
            traveled += math.hypot(x - dense[index - 1][0], y - dense[index - 1][1])
        dx = amplitude1 * math.sin(2 * math.pi * traveled / wavelength1 + phase1) \
            + amplitude2 * math.sin(2 * math.pi * traveled / wavelength2 + phase2)
        dy = amplitude1 * math.cos(2 * math.pi * traveled / wavelength1 * 0.85 + phase1 * 1.3) \
            + amplitude2 * math.cos(2 * math.pi * traveled / wavelength2 + phase2 * 0.7)
        noisy.append((x + dx + gauss(rng) * 0.45, y + dy + gauss(rng) * 0.45))
    total = sum(math.dist(noisy[i - 1], noisy[i]) for i in range(1, len(noisy)))
    events = max(8, int(total / rng.uniform(5.0, 8.0)))
    return resample_polyline(noisy, events)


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
        points = clean_trace(key, centers) if rng is None else realistic_trace(key, centers, rng)
        result = engine.query({"op": "swipe", "points": points, "keys": keys, "case": "lower"})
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


def check_clean_sanity(engine, keys, centers):
    for typed, expected in CLEAN_SANITY:
        result = engine.query({
            "op": "swipe",
            "points": clean_trace(typed, centers),
            "keys": keys,
            "case": "lower",
        })
        found = [c.lower() for c in result.get("candidates", [])[:10]]
        if expected.lower() not in found:
            raise SystemExit(f"clean sanity failed for {typed} -> {expected}: got {result.get('candidates', [])[:10]}")


def score_recorded(engine, show=False):
    fixture = json.loads(HAND_TRACES.read_text(encoding="utf8"))
    traces = fixture.get("traces", [])
    if not traces:
        raise SystemExit(f"no recorded traces in {HAND_TRACES}")
    keyboards = fixture.get("keyboards", {})
    top1 = top3 = 0
    misses = []
    for trace in traces:
        keys = trace.get("keys") or keyboards.get(trace.get("keyboard"))
        if not keys:
            raise SystemExit(f"no keyboard geometry for recorded trace {trace.get('word')!r}")
        result = engine.query({
            "op": "swipe",
            "points": trace["points"],
            "keys": keys,
            "case": "lower",
        })
        candidates = result.get("candidates", [])
        target = trace["expected"].lower()
        if candidates[:1] and candidates[0].lower() == target:
            top1 += 1
        if any(c.lower() == target for c in candidates[:3]):
            top3 += 1
        else:
            misses.append((trace["expected"], candidates[:3]))
        if show:
            print(f"recorded {trace['word']}: {candidates[:3]}")
    total = len(traces)
    return total, top1 / total, top3 / total, misses


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--library", type=Path, default=None)
    parser.add_argument("--show-all", action="store_true")
    parser.add_argument("--floor-top1", type=float, default=FLOOR_TOP1)
    parser.add_argument("--floor-top3", type=float, default=FLOOR_TOP3)
    parser.add_argument("--hand-floor-top1", type=float, default=HAND_FLOOR_TOP1)
    parser.add_argument("--hand-floor-top3", type=float, default=HAND_FLOOR_TOP3)
    args = parser.parse_args()

    keys, centers = layout()
    engine = Engine(args.library or default_library())
    warm = engine.query({"op": "swipeWarm", "keys": keys})
    if not warm.get("ready"):
        raise SystemExit(f"swipeWarm failed: {warm}")
    rows = stratified_sample(eligible_words())
    if len(rows) < 1000:
        raise SystemExit(f"only {len(rows)} sample words, need at least 1000")
    check_clean_sanity(engine, keys, centers)

    clean1, clean3, _ = score_words(engine, keys, centers, rows, None, args.show_all)
    noisy1, noisy3, misses = score_words(engine, keys, centers, rows, random.Random(TRACE_SEED), args.show_all)
    total_recorded, hand1, hand3, hand_misses = score_recorded(engine, args.show_all)

    print(f"English swipe evaluation: {len(rows)} words sampled across the eligible vocabulary, "
          f"library={args.library or default_library()}")
    print(f"clean:     top-1 {clean1:.1%}  top-3 {clean3:.1%}")
    print(f"realistic: top-1 {noisy1:.1%}  top-3 {noisy3:.1%}  "
          f"(floor {FLOOR_TOP1:.1%}/{FLOOR_TOP3:.1%})")
    print(f"recorded:  {total_recorded} traces, top-1 {hand1:.1%}  top-3 {hand3:.1%}  "
          f"(floor {HAND_FLOOR_TOP1:.1%}/{HAND_FLOOR_TOP3:.1%})")
    if misses and args.show_all:
        for form, got in misses:
            print(f"  miss: {form} -> {got}")
    if hand_misses and args.show_all:
        for form, got in hand_misses:
            print(f"  recorded miss: {form} -> {got}")
    floor_top1 = max(FLOOR_TOP1, args.floor_top1)
    floor_top3 = max(FLOOR_TOP3, args.floor_top3)
    hand_floor_top1 = max(HAND_FLOOR_TOP1, args.hand_floor_top1)
    hand_floor_top3 = max(HAND_FLOOR_TOP3, args.hand_floor_top3)
    failed = False
    for label, value, floor in [
        ("realistic top-1", noisy1, floor_top1),
        ("realistic top-3", noisy3, floor_top3),
        ("recorded top-1", hand1, hand_floor_top1),
        ("recorded top-3", hand3, hand_floor_top3),
    ]:
        if value < floor:
            print(f"FAIL: {label} {value:.1%} is below floor {floor:.1%}")
            failed = True
    if failed:
        sys.exit(1)
    print("Passed.")


if __name__ == "__main__":
    main()
