"""Run the shared NepType engine on Nepalipi's published benchmark word sets.

Nepalipi publishes every test input, its accepted spellings and each engine's
ranked outputs. This script scores NepType on the same inputs and prints it
beside the published engines. Before trusting the comparison it re-scores the
published outputs and checks that the counts match Nepalipi's own summaries.

    python3 evaluation/nepalipi/run.py

Build the shared engine first (scripts/build-shared-engine.sh) so it matches
the current dictionary.
"""

import argparse
import json
from pathlib import Path
import sys
import unicodedata
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
SOURCE = "https://nepalipi.github.io/benchmark/large-comparison-2.4.8-v2.json"
# Mixed is the app's default and may keep a word in English; All Nepali always converts.
MODES = {"NepType, mixed mode (default)": 0, "NepType, All Nepali mode": 2}
sys.path.insert(0, str(ROOT / "shared/python"))


def nfc(word):
    return unicodedata.normalize("NFC", word)


def rank(candidates, references):
    targets = {nfc(word) for word in references}
    distinct = dict.fromkeys(nfc(word) for word in candidates)
    return next((i for i, word in enumerate(distinct, 1) if word in targets), None)


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        previous, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            previous, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, previous + (x != y))
    return row[-1]


def character_error(candidates, references):
    """(edit distance, reference length) from the first suggestion to its closest reference."""
    first = nfc(candidates[0]) if candidates else ""
    return min((distance(first, nfc(ref)), len(nfc(ref))) for ref in references)


def score(cases, outputs):
    ranks = [rank(out, case["references"]) for case, out in zip(cases, outputs)]
    errors = [character_error(out, case["references"]) for case, out in zip(cases, outputs)]
    return {
        "n": len(cases),
        "firstCount": sum(r == 1 for r in ranks),
        "withinThreeCount": sum(r is not None and r <= 3 for r in ranks),
        "withinFiveCount": sum(r is not None and r <= 5 for r in ranks),
        "cer": sum(e for e, _ in errors) / sum(n for _, n in errors),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", type=Path, default=HERE / "large-comparison-2.4.8-v2.json")
    parser.add_argument("--out", type=Path, default=HERE / "results.json")
    args = parser.parse_args()

    if not args.data.exists():
        print(f"Downloading {SOURCE}")
        urllib.request.urlretrieve(SOURCE, args.data)
    published = json.loads(args.data.read_text())

    from neptype_engine import Engine
    engine = Engine()
    try:
        manifest = json.loads((ROOT / "engine/data/manifest.json").read_text())
        if engine.dictionary_id != manifest["id"]:
            raise SystemExit("Rebuild the shared engine so it matches the current dictionary")
        inputs = sorted({case["roman"] for suite in published["suites"] for case in suite["cases"]})
        predictions = {name: {roman: engine.candidates(roman, mode)[:5] for roman in inputs}
                       for name, mode in MODES.items()}
        dictionary_id = engine.dictionary_id
    finally:
        engine.close()

    labels = {p["id"]: f'{p["label"]} {p["version"]}' for p in published["providers"]}
    labels["current"] = "Nepalipi " + published["engineVersion"]
    result = {"source": SOURCE, "nepalipiVersion": published["engineVersion"],
              "neptypeDictionary": dictionary_id, "scorerChecks": [], "suites": []}
    keys = ("firstCount", "withinThreeCount", "withinFiveCount")

    for suite in published["suites"]:
        cases = suite["cases"]
        rows = [(name, score(cases, [words[c["roman"]] for c in cases])) for name, words in predictions.items()]
        for provider, seen in suite["observations"].items():
            if not seen.get("available", True) or "outputs" not in seen:
                continue
            mine, theirs = score(cases, seen["outputs"]), seen["summary"]
            result["scorerChecks"].append({
                "suite": suite["id"], "engine": provider,
                "countsMatch": all(mine[k] == theirs[k] for k in keys),
                "cerMatch": abs(mine["cer"] - theirs["cer"]) < 0.001,
            })
            rows.append((labels.get(provider, provider), theirs))
        rows.sort(key=lambda row: -row[1]["firstCount"])
        result["suites"].append({"id": suite["id"], "label": suite["label"], "n": len(cases),
                                 "rows": [{"engine": name, **{k: s[k] for k in (*keys, "cer")}} for name, s in rows]})

        print(f'\n{suite["label"]} ({len(cases)} words)')
        print(f'{"Engine":34}{"First":>8}{"Top 3":>8}{"Top 5":>8}{"Char err":>10}')
        for name, s in rows:
            n = len(cases)
            print(f'{name:34}{s["firstCount"] / n:8.2%}{s["withinThreeCount"] / n:8.2%}'
                  f'{s["withinFiveCount"] / n:8.2%}{s["cer"]:10.2%}')

    checks = result["scorerChecks"]
    counts_ok = sum(c["countsMatch"] for c in checks)
    cer_ok = sum(c["cerMatch"] for c in checks)
    print(f"\nScorer check against Nepalipi's own summaries: match counts {counts_ok}/{len(checks)}, "
          f"character error within 0.1 point {cer_ok}/{len(checks)}")
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(f"Wrote {args.out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
