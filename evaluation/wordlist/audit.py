"""Audit the first suggestion for the most frequent trusted words (step 3 of the plan).

    python3 evaluation/wordlist/audit.py [--top 3000] [--out build/wordlist/audit.json]

Each of the most frequent words in engine/data/trusted-words.tsv (words in either test
set left out) is typed two ways: casually (a for ा, i for ी, u for ू, short a dropped
where it is not pronounced, chandrabindu left out) and carefully (aa for ा, chandrabindu
typed as n). The engine is right when its first Nepali suggestion is the word itself.
A word the engine writes differently is not always a mistake: the Roman form may also
spell another common word (kam: काम or कम), or the engine may give an accepted variant
(हरु for हरू). The report lists the misses so a reader can sort them.

Set NEPTYPE_ENGINE_LIBRARY to audit another build, for example the engine before a change.
"""
import argparse
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "shared/python"))
sys.path.insert(0, str(HERE))
from devset import romanize, test_words  # noqa: E402

CASUAL = {"aa": False, "ee": False, "oo": False, "s_for_sh": False, "b_for_v": False, "v": False,
          "ch_for_chh": False, "candra": False, "drop": True}
CAREFUL = dict(CASUAL, aa=True, candra=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--top", type=int, default=3000)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    excluded = test_words()
    rows = []
    for line in (ROOT / "engine/data/trusted-words.tsv").read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            word, count = line.split("\t")
            if len(word) > 1 and word not in excluded:
                rows.append((int(count), word))
    rows.sort(reverse=True)
    rows = rows[: args.top]

    from neptype_engine import Engine
    engine = Engine()
    result = {"words": len(rows), "styles": {}}
    try:
        for style, habits in (("casual", CASUAL), ("careful", CAREFUL)):
            right, misses, seen = 0, [], 0
            for count, word in rows:
                roman = romanize(word, habits)
                if not roman:
                    continue
                seen += 1
                first = next((c for c in engine.candidates(roman, 2) if any("ऀ" <= ch <= "ॿ" for ch in c)), None)
                if first == word:
                    right += 1
                else:
                    top = engine.candidates(roman, 2)[:5]
                    misses.append({"roman": roman, "want": word, "count": count, "got": first, "inTopFive": word in top})
            result["styles"][style] = {"typed": seen, "right": right, "misses": misses}
            print(f"{style}: {right}/{seen} = {right / seen:.1%} first choice; "
                  f"{sum(m['inTopFive'] for m in misses)} of {len(misses)} misses have the word in the top five")
    finally:
        engine.close()
    if args.out:
        args.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    main()
