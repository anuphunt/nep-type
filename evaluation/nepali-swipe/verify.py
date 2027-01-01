#!/usr/bin/env python3
"""Measure swipe typing in Nepali + EN and All Nepali.

    cargo build --locked --release --manifest-path engine/Cargo.toml
    python3 evaluation/nepali-swipe/verify.py             # every measured set
    python3 evaluation/nepali-swipe/verify.py --development   # the sentences for tuning

Paths come from the generator of the English swipe check, so both use the same finger noise, with
fixed seeds. Sentences are swiped word by word with the correct words before as context. A word
that the lists cannot reach counts as a miss, and its share is reported as missing.

Swipes recorded by hand on phones are measured beside them once recorded.json is here:
    {"floors": {"All Nepali": [0.6, 0.8]},
     "swipes": [{"phone": "iPhone", "mode": "All Nepali", "roman": "ma", "word": "म",
                 "keys": [{"letter": "m", "x": 0, "y": 0, "width": 30, "height": 40}, ...],
                 "points": [[12.5, 20.0], ...]}, ...]}
"""
import argparse
import hashlib
import importlib.util
import json
import random
import re
import statistics
import sys
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RECORDED = HERE / "recorded.json"
WORDS = ROOT / "engine/data/nepali-swipe.tsv"
SEED = 20261229
NEPALI_ENGLISH, ALL_NEPALI = 0, 2
MODES = {NEPALI_ENGLISH: "Nepali + EN", ALL_NEPALI: "All Nepali"}
# Places in the list by count, and how many words are taken from each.
BANDS = [("2,000 most common", 0, 2000), ("2,000 to 10,000", 2000, 10000), ("rarer", 10000, None)]
BAND_SAMPLE = 500
TIMED = 400
# Real-text files with one kind of word form only; the others are general sentences.
PATTERN_FILES = ("patterns", "joined", "retroflex", "future", "verb")
# The lowest first and first-three results that pass, 1 to 2 points under what was measured. They
# only go up; the word sample's were set again when its words came to be chosen by hash.
FLOORS = {
    ("Nepali word sample", ALL_NEPALI): (0.635, 0.845),
    ("General sentences", ALL_NEPALI): (0.730, 0.840),
    ("Mixed sentences", ALL_NEPALI): (0.660, 0.780),
    ("Nepali word sample", NEPALI_ENGLISH): (0.585, 0.805),
    ("General sentences", NEPALI_ENGLISH): (0.720, 0.830),
    ("Mixed sentences", NEPALI_ENGLISH): (0.760, 0.840),
    ("English word sample", NEPALI_ENGLISH): (0.620, 0.760),
}
# (swiped before, swiped, mode, written)
EXAMPLES = [
    ("", "ma", 0, "म"), ("ma", "office", 0, "office"), ("ma office", "janchu", 0, "जान्छु"),
    ("ma", "office", 2, "अफिस"), ("", "nepalko", 2, "नेपालको"),
    ("", "pani", 2, "पनि"), ("tato", "pani", 2, "पानी"),
]


def english_check():
    spec = importlib.util.spec_from_file_location("english_swipe", ROOT / "evaluation/english-swipe/verify.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


english = english_check()


def bare(word):
    return word.replace("\u200c", "").replace("\u200d", "")


def folded(spelling):
    return re.sub(r"(.)\1+", r"\1", spelling)


def nepali(word):
    return re.search("[\u0900-\u097f]", word) is not None


def nepali_rows():
    rows = []
    for line in WORDS.read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            word, count, spellings = line.split("\t")
            rows.append((word, int(count), spellings.split(" ")))
    return rows


class Swipe:
    """One word to swipe: its path, the words before it and the spellings that count as right."""

    def __init__(self, group, roman, wanted, points, before=(), after_nepali=False):
        self.group, self.roman, self.points, self.keys = group, roman, points, None
        self.wanted = {bare(w) if nepali(w) else w.lower() for w in wanted}
        self.nepali = any(map(nepali, wanted))
        self.state = {"roman": "", "context": list(before)[-4:], "selection": 0, "sentence_has_nepali": after_nepali}

    def place(self, choices):
        """Where the right word is among the choices, or None."""
        for i, choice in enumerate(choices):
            text = choice["text"]
            if (bare(text) if nepali(text) else text.lower()) in self.wanted:
                return i
        return None


def word_sample(rows, centers):
    """Words chosen by a hash, each with a seed of its own, so a word added to the list changes at
    most a word or two of the sample and no other path."""
    ordered = sorted(rows, key=lambda r: (-r[1], r[0]))
    place = lambda row: hashlib.sha256(f"{SEED} {row[0]}".encode("utf8")).digest()
    out = []
    for band, start, end in BANDS:
        for word, _, spellings in sorted(ordered[start:end], key=place)[:BAND_SAMPLE]:
            rng = random.Random(f"{SEED} {word}")
            roman = rng.choice(spellings)
            out.append(Swipe(band, roman, [word], english.realistic_trace(roman, centers, rng)))
    return out


def english_sample(centers):
    rng = random.Random(SEED)
    rows = english.stratified_sample(english.eligible_words())
    return [Swipe("English", key, [form], english.realistic_trace(key, centers, rng)) for _, form, key in rows]


def clean(token):
    return token.strip(".,?!;:\"'()-।॥“”‘’…")


def sentences(files, mode, centers, rounds=1):
    """The words of the sentences that can be swiped, and how many sentences did not line up.
    `files` holds (group, path, index of the first column)."""
    out, skipped = [], 0
    for turn in range(rounds):
        for group, path, column in files:
            rng = random.Random(f"{SEED} {path.name} {turn}")
            for line in path.read_text(encoding="utf8").splitlines():
                cells = line.split("\t")
                if line.startswith("#") or len(cells) < column + 2:
                    continue
                own = column + 2 if mode == ALL_NEPALI and len(cells) > column + 2 else column + 1
                roman, wanted = cells[column].split(), cells[own].split()
                if cells[own] == "-":
                    continue
                if len(roman) != len(wanted):
                    skipped += 1
                    continue
                before, after_nepali = [], False
                for typed, right in zip(roman, wanted):
                    word, right = clean(typed).lower(), [clean(w) for w in right.split("/")]
                    if re.fullmatch("[a-z]+", word) and len(folded(word)) > 1:
                        points = english.realistic_trace(word, centers, rng)
                        out.append(Swipe(group, word, right, points, before, after_nepali))
                    before.append(word)
                    after_nepali |= any(map(nepali, right))
    return out, skipped


def plain(text):
    return " " + " ".join(re.sub(r"[^a-z\s\"]", " ", text.lower()).replace('"', " ").split()) + " "


def measured_sentences(development):
    """Sentences for tuning that are also in a test set, which would make its result worthless."""
    tests = [p for folder in ("realtext", "nepalipi") for p in (ROOT / "evaluation" / folder).rglob("*")
             if p.is_file() and p.suffix != ".py"]
    if not tests:
        raise SystemExit("the test sets to compare with are missing")
    text = "".join(plain(p.read_text(encoding="utf8", errors="ignore")) for p in tests)
    own = [line.split("\t")[0] for line in development.read_text(encoding="utf8").splitlines() if not line.startswith("#")]
    return [sentence for sentence in own if plain(sentence) in text]


class Check:
    def __init__(self, library, threads):
        self.engine = english.Engine(library or english.default_library())
        self.keys, self.centers = english.layout()
        self.pool = ThreadPoolExecutor(threads)
        self.rows = nepali_rows()
        self.failed = []
        self.reach = {(folded(s), bare(word)) for word, _, spellings in self.rows for s in spellings}
        self.reach_english = {(folded(key), form.lower()) for _, form, key in english.eligible_words()}

    def swipe(self, swipe, mode, learned=None):
        return self.engine.query({"op": "swipe", "mode": mode, "points": swipe.points, "keys": swipe.keys or self.keys, "case": "lower",
                                  "state": {**swipe.state, "mode": mode}, "learned": learned or {}})["choices"]

    def missing(self, swipe):
        path = folded(swipe.roman)
        return not any((path, w) in (self.reach if nepali(w) else self.reach_english) for w in swipe.wanted)

    def measure(self, name, swipes, mode, show=False, floors=None):
        answers = list(self.pool.map(lambda s: self.swipe(s, mode), swipes))
        places = [s.place(a) for s, a in zip(swipes, answers)]
        groups = Counter(s.group for s in swipes)
        split = {"": range(len(swipes))}
        if len(groups) > 1:
            split.update({g: [i for i, s in enumerate(swipes) if s.group == g] for g in groups})
        if len({s.nepali for s in swipes}) > 1:
            split["Nepali words"] = [i for i, s in enumerate(swipes) if s.nepali]
            split["English words"] = [i for i, s in enumerate(swipes) if not s.nepali]
        for part, members in split.items():
            total = len(members)
            first, three, ten = (sum(places[i] is not None and places[i] < n for i in members) / total for n in (1, 3, 10))
            missing = sum(self.missing(swipes[i]) for i in members) / total
            label = f"  {part}" if part else f"{name}, {MODES[mode]}"
            print(f"{label:<44}{total:>6}  {first:6.1%} {three:6.1%} {ten:6.1%}  {missing:6.1%}")
            if not part:
                for kind, value, floor in zip(("first", "first three"), (first, three), floors or FLOORS.get((name, mode), ())):
                    if value < floor:
                        self.failed.append(f"{name}, {MODES[mode]}: {kind} {value:.1%} is below the floor {floor:.1%}")
        if show:
            wrong = Counter((s.roman, "/".join(sorted(s.wanted)), " ".join(c["text"] for c in a[:3]), "missing" if self.missing(s) else "")
                            for s, a, p in zip(swipes, answers, places) if p != 0)
            for (roman, wanted, got, note), count in wrong.most_common(show):
                print(f"    {count}x {roman} ({wanted}): {got} {note}")

    def recorded(self, path, show):
        """Swipes made by hand, each with the key frames of its phone and no words before it."""
        data = json.loads(path.read_text(encoding="utf8"))
        for mode, name in MODES.items():
            swipes = []
            for row in data["swipes"]:
                if row["mode"] == name:
                    swipes.append(Swipe(row["phone"], row["roman"], [row["word"]], row["points"]))
                    swipes[-1].keys = row["keys"]
            if swipes:
                self.measure("Recorded by hand", swipes, mode, show, data["floors"][name])

    def examples(self):
        for before, roman, mode, written in EXAMPLES:
            words = before.split()
            swipe = Swipe("", roman, [written], english.clean_trace(roman, self.centers), words, bool(words))
            got = [c["text"] for c in self.swipe(swipe, mode)]
            if got[:1] != [written]:
                self.failed.append(f"{before} [{roman}] in {MODES[mode]}: {got[:3]}, not {written}")

    def finish(self):
        for line in self.failed:
            print(f"FAIL: {line}")
        if self.failed:
            sys.exit(1)
        print("Passed.")

    def time(self, swipes, mode):
        """Milliseconds for whole swipes, one after the other. Each mode has its own words, as a
        spelling the engine has looked up before is much quicker."""
        times = []
        shuffled = random.Random(SEED).sample(swipes, len(swipes))
        start = TIMED * list(MODES).index(mode)
        for swipe in shuffled[start:start + TIMED]:
            start = time.perf_counter()
            self.swipe(swipe, mode)
            times.append((time.perf_counter() - start) * 1000)
        times.sort()
        print(f"time, {MODES[mode]}: median {statistics.median(times):.1f} ms, 95% within {times[len(times) * 95 // 100]:.1f} ms, "
              f"longest {times[-1]:.1f} ms")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--library", type=Path, default=None)
    parser.add_argument("--development", action="store_true", help="measure only the sentences for tuning")
    parser.add_argument("--threads", type=int, default=6)
    parser.add_argument("--misses", type=int, default=0, help="print this many of the most frequent mistakes of each set")
    parser.add_argument("--recorded", type=Path, help="measure only the hand-recorded swipes of this file")
    args = parser.parse_args()
    # A Windows console may not have Devanagari.
    sys.stdout.reconfigure(encoding="utf8")
    check = Check(args.library, args.threads)
    for mode in MODES:
        warm = check.engine.query({"op": "swipeWarm", "mode": mode, "keys": check.keys})
        if not warm.get("ready"):
            raise SystemExit(f"swipeWarm failed: {warm}")
    print(f"{warm['words']} Nepali words, index {warm['indexBytes'] / 1e6:.2f} MB, list {WORDS.stat().st_size / 1e6:.2f} MB")
    header = f"{'':<44}{'words':>6}  {'first':>6} {'three':>6} {'ten':>6}  {'missing':>7}"

    if args.development:
        shared = measured_sentences(HERE / "development.tsv")
        if shared:
            raise SystemExit(f"sentences for tuning are in the test sets: {shared}")
        files = [("development", HERE / "development.tsv", 0)]
        print(header)
        for mode in MODES:
            check.measure("Development", sentences(files, mode, check.centers, rounds=6)[0], mode, args.misses)
        return

    if args.recorded:
        print(header)
        check.recorded(args.recorded, args.misses)
        return check.finish()

    texts = sorted((ROOT / "evaluation/realtext").glob("*.tsv"))
    general = [("general", p, 1) for p in texts if "mixed" not in p.name and not any(n in p.name for n in PATTERN_FILES)]
    mixed = [("mixed", p, 1) for p in texts if "mixed" in p.name]
    words = word_sample(check.rows, check.centers)
    for mode in MODES:
        check.time(words, mode)
    print(header)
    for mode in (ALL_NEPALI, NEPALI_ENGLISH):
        check.measure("Nepali word sample", words, mode, args.misses)
        for name, files in (("General sentences", general), ("Mixed sentences", mixed)):
            swipes, skipped = sentences(files, mode, check.centers)
            check.measure(name, swipes, mode, args.misses)
            if skipped:
                print(f"  {skipped} sentences left out: their words do not line up")
    check.measure("English word sample", english_sample(check.centers), NEPALI_ENGLISH, args.misses)
    if RECORDED.exists():
        check.recorded(RECORDED, args.misses)
    else:
        print("No hand-recorded swipes yet.")
    check.examples()
    check.finish()


if __name__ == "__main__":
    main()
