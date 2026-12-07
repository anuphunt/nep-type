#!/usr/bin/env python3
"""Write the Roman words the tap simulation types, one file per set, into build/tap-simulation/.

None of these sets is used to build the keyboard's letter table, except that english-held-out is the
fifth of the common English words that scripts/build-key-model.py leaves out.
"""
import json, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build/tap-simulation"
WORD = re.compile(r"[a-z]+")


def lines(path):
    for line in path.read_text(encoding="utf8").splitlines():
        if line.strip() and not line.startswith("#"):
            yield line


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sets = {}
    folder = ROOT / "evaluation/realtext"
    sets["realtext"] = [w for p in sorted([*folder.glob("sentences*.tsv"), *folder.glob("mixed-*.tsv")])
                        for line in lines(p) for w in WORD.findall(line.split("\t")[1].lower())]
    data = ROOT / "evaluation/verify/data/nepalipi-v1.1.0"
    sets["nepalipi-sentences"] = [w for case in json.loads((data / "sentence-cases.json").read_text())["cases"]
                                  for w in WORD.findall(case["roman"].lower())]
    sets["nepalipi-words"] = [w for case in json.loads((data / "word-cases.json").read_text())["cases"]
                              for w in WORD.findall(case["roman"].lower())]
    english = [w.strip().lower() for w in lines(ROOT / "engine/data/english-common-words.txt")]
    english = [w for w in english if w.isascii() and w.isalpha()]
    sets["english-held-out"] = [w for i, w in enumerate(english) if i % 5 == 0]
    for name, words in sets.items():
        (OUT / f"{name}.txt").write_text("\n".join(words) + "\n", encoding="utf8")
        print(f"{name}: {len(words)} words")


if __name__ == "__main__":
    main()
