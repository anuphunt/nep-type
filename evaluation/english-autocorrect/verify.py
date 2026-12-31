#!/usr/bin/env python3
"""Verify the English autocorrect evaluation set through the shared Rust engine.

The fixture evaluation/english-autocorrect/cases.tsv has columns:

    input <TAB> mode <TAB> category <TAB> expected_correction <TAB> expect_suggestion

`input` is the text before the caret (the word being typed ends at the caret), `mode`
is 0 Nepali + EN, 1 English, or 2 All Nepali, and `expected_correction` is empty when
no automatic correction may apply. `expect_suggestion` is true/false for whether any
suggestion is expected.

Limits enforced:
- zero wrong automatic changes on every keep and keep-nepali case;
- overall wrong automatic-change rate at most 0.5% across all cases;
- zero changes where the correction equals the typed word;
- every expected automatic correction and suggestion-presence expectation matches;
- zero automatic changes on the public nepalipi word benchmark where the first
  Devanagari candidate matches the benchmark references.
"""
import argparse
import ctypes
import json
import os
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CASES = Path(__file__).resolve().parent / "cases.tsv"
CATEGORIES = ("typo", "keep", "keep-nepali", "mode")
MINIMUMS = {"typo": 200, "keep": 150, "keep-nepali": 200}
MAX_WRONG_RATE = 0.005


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
    def __init__(self, library, words=None):
        path = Path(library).resolve()
        if not path.exists():
            raise SystemExit(
                f"Shared engine library not found at {path}; build it with "
                "cargo build --locked --release --manifest-path engine/Cargo.toml"
            )
        self.lib = ctypes.CDLL(str(path))
        self.lib.neptype_engine_query.argtypes = [ctypes.c_char_p]
        self.lib.neptype_engine_query.restype = ctypes.c_void_p
        self.lib.neptype_string_destroy.argtypes = [ctypes.c_void_p]
        self.lib.neptype_string_destroy.restype = None
        if words is not None:
            # Before any query, which would settle the engine on its built-in words.
            wanted = json.loads((words / "words.txt").read_bytes().split(b"\n", 1)[1])["revision"]
            load = self.lib.neptype_words_load
            load.argtypes, load.restype = [ctypes.c_char_p], ctypes.c_int64
            used = load(str(words).encode("utf8"))
            if used != wanted:
                raise SystemExit(f"The check did not run. The engine uses word revision {used}, not {wanted}")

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

    def suggestions(self, before, mode):
        return self.query({"op": "englishSuggestions", "before": before, "after": "", "mode": mode})

    def candidates(self, before):
        return self.query({"op": "candidates", "source": before})


def load_cases(path):
    rows = []
    for number, line in enumerate(path.read_text(encoding="utf8").splitlines(), 1):
        if not line.strip() or (line.startswith("#") and "\t" not in line) or line.startswith("input\t"):
            continue
        columns = line.split("\t")
        if len(columns) != 5:
            raise SystemExit(f"{path}:{number}: expected 5 columns, got {len(columns)}")
        before, mode, category, expected, expect_suggestion = columns
        if mode not in ("0", "1", "2"):
            raise SystemExit(f"{path}:{number}: invalid mode {mode!r}")
        if category not in CATEGORIES:
            raise SystemExit(f"{path}:{number}: invalid category {category!r}")
        if expect_suggestion not in ("true", "false"):
            raise SystemExit(f"{path}:{number}: expect_suggestion must be true or false")
        rows.append(
            {
                "line": number,
                "input": before,
                "mode": int(mode),
                "category": category,
                "expected": expected or None,
                "expect_suggestion": expect_suggestion == "true",
            }
        )
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--cases", type=Path, default=CASES)
    parser.add_argument("--library", type=Path, default=None)
    parser.add_argument("--words", type=Path, help="use the word update saved in this folder (words.txt)")
    parser.add_argument("--results", type=Path, help="also write every result, and the skipped sets, to this JSON file")
    parser.add_argument("--show-all", action="store_true", help="print every case result")
    args = parser.parse_args()

    cases = load_cases(args.cases)
    counts = Counter(case["category"] for case in cases)
    for category, minimum in MINIMUMS.items():
        if counts[category] < minimum:
            raise SystemExit(f"{category}: {counts[category]} cases, need at least {minimum}")

    engine = Engine(args.library or default_library(), args.words)
    results = []
    stats = {
        category: {
            "total": 0,
            "changes": 0,
            "wrong": 0,
            "missed": 0,
            "suggestion_mismatch": 0,
        }
        for category in CATEGORIES
    }
    wrong = []
    missed = []
    suggestion_mismatches = []
    identity_changes = []

    for case in cases:
        result = engine.suggestions(case["input"], case["mode"])
        actual = result.get("correction") if isinstance(result, dict) else None
        suggestions = result.get("suggestions", []) if isinstance(result, dict) else []
        category = case["category"]
        row = stats[category]
        row["total"] += 1
        if actual:
            row["changes"] += 1
        mismatch = False
        if actual is not None and actual != case["expected"]:
            row["wrong"] += 1
            wrong.append((case, actual, suggestions))
            mismatch = True
        if actual is None and case["expected"] is not None:
            row["missed"] += 1
            missed.append((case, actual, suggestions))
            mismatch = True
        if bool(suggestions) != case["expect_suggestion"]:
            row["suggestion_mismatch"] += 1
            suggestion_mismatches.append((case, suggestions))
            mismatch = True
        results.append({"case": f"{case['input']}|{case['mode']}", "correction": actual, "right": not mismatch})
        if actual is not None and actual == case["input"]:
            identity_changes.append((case, actual))
        if args.show_all:
            print(
                f"{case['line']}: mode={case['mode']} {category} {case['input']!r} "
                f"-> {actual!r} suggestions={suggestions}"
            )

    total = len(cases)
    total_wrong = sum(row["wrong"] for row in stats.values())
    total_missed = sum(row["missed"] for row in stats.values())
    total_suggestion_mismatch = sum(row["suggestion_mismatch"] for row in stats.values())
    wrong_rate = total_wrong / total if total else 0.0

    print(f"English autocorrect evaluation: {total} cases, library={args.library or default_library()}")
    print(f"{'category':<12} {'cases':>5} {'expected':>8} {'changes':>7} {'wrong':>5} {'missed':>6} {'sug-mis':>7}")
    for category in CATEGORIES:
        row = stats[category]
        expected = sum(1 for c in cases if c["category"] == category and c["expected"] is not None)
        print(
            f"{category:<12} {row['total']:>5} {expected:>8} {row['changes']:>7} "
            f"{row['wrong']:>5} {row['missed']:>6} {row['suggestion_mismatch']:>7}"
        )
    print(
        f"wrong automatic changes: {total_wrong}/{total} ({wrong_rate:.3%}), "
        f"limit {MAX_WRONG_RATE:.3%}"
    )

    for case, actual, suggestions in wrong:
        print(
            f"WRONG CHANGE line {case['line']} mode {case['mode']} {case['category']}: "
            f"{case['input']!r} expected {case['expected']!r}, got {actual!r}; suggestions={suggestions}"
        )
    for case, actual, suggestions in missed:
        print(
            f"MISSED CORRECTION line {case['line']} mode {case['mode']} {case['category']}: "
            f"{case['input']!r} expected {case['expected']!r}, got {actual!r}; suggestions={suggestions}"
        )
    for case, suggestions in suggestion_mismatches:
        print(
            f"SUGGESTION PRESENCE line {case['line']} mode {case['mode']} {case['category']}: "
            f"{case['input']!r} expected presence={case['expect_suggestion']}, got {suggestions}"
        )
    for case, actual in identity_changes:
        print(f"IDENTITY CHANGE line {case['line']}: {case['input']!r} -> {actual!r}")

    benchmark_changes = []
    benchmark_path = ROOT / "evaluation/verify/data/nepalipi-v1.1.0/word-cases.json"
    if benchmark_path.exists():
        benchmark = json.loads(benchmark_path.read_text(encoding="utf8"))
        for case in benchmark.get("cases", []):
            references = set(case.get("references") or [])
            if not references:
                continue
            candidates = engine.candidates(case["roman"])
            if not candidates or candidates[0] not in references:
                continue
            result = engine.suggestions(case["roman"], 0)
            actual = result.get("correction") if isinstance(result, dict) else None
            if actual:
                benchmark_changes.append((case["roman"], actual, candidates[0]))
        print(f"nepalipi benchmark words kept: {len(benchmark.get('cases', [])) - len(benchmark_changes)}/{len(benchmark.get('cases', []))} (changed where Nepali first was right: {len(benchmark_changes)})")
        for roman, actual, first in benchmark_changes[:20]:
            print(f"BENCHMARK WRONG CHANGE: {roman!r} first={first!r} correction={actual!r}")

    if args.results:
        args.results.write_text(json.dumps({
            "skipped": [] if benchmark_path.exists() else ["nepalipi-words"], "results": results,
            "benchmark": [[roman, actual] for roman, actual, _ in benchmark_changes],
        }, ensure_ascii=False), encoding="utf8")

    violations = []
    if benchmark_changes:
        violations.append(f"{len(benchmark_changes)} benchmark words with the right Nepali first choice were autocorrected (must be 0)")
    for category in ("keep", "keep-nepali"):
        if stats[category]["wrong"]:
            violations.append(f"{stats[category]['wrong']} wrong automatic changes on {category} cases (must be 0)")
    if wrong_rate > MAX_WRONG_RATE:
        violations.append(f"overall wrong automatic-change rate {wrong_rate:.3%} exceeds {MAX_WRONG_RATE:.3%}")
    if identity_changes:
        violations.append(f"{len(identity_changes)} corrections equal the typed word (must be 0)")
    if total_missed:
        violations.append(f"{total_missed} expected automatic corrections were missed (must be 0)")
    if total_suggestion_mismatch:
        violations.append(f"{total_suggestion_mismatch} suggestion-presence expectations failed (must be 0)")
    if violations:
        print("FAIL:")
        for violation in violations:
            print(f"- {violation}")
        return 1
    print("PASS: all wrong-change limits and expectations satisfied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
