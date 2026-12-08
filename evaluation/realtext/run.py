"""Score the shared NepType engine on real sentences, word by word.

Unlike the Nepalipi word benchmark, these sentences are not drawn from the data
the dictionary was built from. They are for measuring only: never tune on them.

    python3 evaluation/realtext/run.py

Every sentences*.tsv and mixed-*.tsv file here is one batch. sentences.tsv is batch 1; later batches were
added before a fix aimed at misses seen in earlier ones, and each is reported on its own.

Build the shared engine first (scripts/build-shared-engine.sh).
"""

import argparse
import json
from pathlib import Path
import re
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
MODES = {"mixed (default)": 0, "All Nepali": 2}
# Joiners belong to the word (र्‍य is written with one), as in evaluation/verify/verify.py.
WORD = re.compile("[A-Za-zऀ-ॣ०-ॿ/‌‍]+")
sys.path.insert(0, str(ROOT / "shared/python"))


def clean(word):
    """NFC without joiners, so र्‍य and र्य compare equal."""
    return unicodedata.normalize("NFC", word).replace("‌", "").replace("‍", "")


def load(path):
    """Rows of a batch. mixed-*.tsv files have a fourth column with the All Nepali answer;
    in sentences*.tsv one answer serves both modes."""
    rows = []
    mixed = path.name.startswith("mixed")
    for number, line in enumerate(path.read_text(encoding="utf8").splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        kind, roman, nepali, *rest = line.split("\t")
        typed = WORD.findall(roman)
        answers = {0: nepali, 2: rest[0] if mixed else nepali}
        accepted = {}
        for mode, answer in answers.items():
            accepted[mode] = [{clean(w) for w in word.split("/")} for word in WORD.findall(answer)]
            if len(typed) != len(accepted[mode]):
                raise SystemExit(f"{path.name} line {number}: {len(typed)} Roman words but "
                                 f"{len(accepted[mode])} words in the mode {mode} answer")
        rows.append({"kind": kind, "roman": roman, "typed": typed, "accepted": accepted, "batch": path.stem})
    return rows


def keys(row):
    return [f'{batch}|{kind}' for batch in (row["batch"], "all batches") for kind in (row["kind"], "all")]


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", type=Path, nargs="+", default=sorted([*HERE.glob("sentences*.tsv"), *HERE.glob("mixed-*.tsv")],
                                         key=lambda p: (p.stem != "sentences", p.stem)))
    parser.add_argument("--out", type=Path, default=HERE / "results.json")
    parser.add_argument("--misses", action="store_true", help="print every wrong word")
    parser.add_argument("--words", default="ma,pani", help="comma-separated Roman words to report one by one")
    args = parser.parse_args()
    rows = [row for path in args.data for row in load(path)]
    batches = list(dict.fromkeys(row["batch"] for row in rows))
    focus = [w for w in args.words.split(",") if w]

    from neptype_engine import Engine
    engine = Engine()
    result = {"sentences": len(rows), "words": sum(len(r["typed"]) for r in rows),
              "batches": batches, "dictionary": engine.dictionary_id, "modes": {}}
    try:
        for name, mode in MODES.items():
            tally, misses, words = {}, [], {}
            for row in rows:
                written = [clean(w) for w in WORD.findall(engine.document(row["roman"], mode)["output"])]
                aligned = len(written) == len(row["typed"])
                for i, (typed, accepted) in enumerate(zip(row["typed"], row["accepted"][mode])):
                    first = aligned and written[i] in accepted
                    top = {clean(w) for w in engine.candidates(typed.lower(), mode)[:5]}
                    if typed.lower() in focus:
                        w = words.setdefault(typed.lower(), {"seen": 0, "first": 0})
                        w["seen"] += 1
                        w["first"] += first
                    for key in keys(row):
                        t = tally.setdefault(key, {"words": 0, "first": 0, "topFive": 0, "sentences": 0, "perfect": 0})
                        t["words"] += 1
                        t["first"] += first
                        t["topFive"] += bool(first or top & accepted)
                    if not first:
                        misses.append({"batch": row["batch"], "kind": row["kind"], "typed": typed,
                                       "got": written[i] if aligned else None, "want": sorted(accepted)})
                perfect = aligned and all(w in a for w, a in zip(written, row["accepted"][mode]))
                for key in keys(row):
                    tally[key]["sentences"] += 1
                    tally[key]["perfect"] += perfect
            result["modes"][name] = {"tally": tally, "focusWords": words, "misses": misses}
            for batch in batches + (["all batches"] if len(batches) > 1 else []):
                print(f"\nNepType, {name}, {batch}")
                print(f'{"Kind":10}{"Words":>7}{"First":>9}{"Top 5":>9}{"Whole sentences right":>24}')
                for kind in ("chat", "everyday", "formal", "mixed", "all"):
                    t = tally.get(f"{batch}|{kind}")
                    if t:
                        print(f'{kind:10}{t["words"]:7}{t["first"] / t["words"]:9.1%}{t["topFive"] / t["words"]:9.1%}'
                              f'{t["perfect"]:>17}/{t["sentences"]}')
            if words:
                print("Focus words, first choice: " + ", ".join(
                    f'{w} {v["first"]}/{v["seen"]}' for w, v in words.items()))
            if args.misses:
                for m in misses:
                    print(f'  {m["batch"]:22} {m["kind"]:9} {m["typed"]} → {m["got"]} (want {"/".join(m["want"])})')
    finally:
        engine.close()
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(f"\nWrote {args.out}")


if __name__ == "__main__":
    main()
