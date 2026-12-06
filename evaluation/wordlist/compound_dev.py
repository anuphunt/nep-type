"""Dev set for joined endings: rare inflected words from Nepali Wikipedia.

    python3 scripts/build-trusted-wordlist.py --dump DUMP --out build/wordlist/words-all.tsv --limit 100000000 --min-count 1
    python3 evaluation/wordlist/compound_dev.py > build/wordlist/compound-dev.tsv

Words seen once or twice (so not in the trusted list) that are a trusted word (20+
appearances) followed by a common ending (हरू, लाई, को, मा, बाट, सँग...), typed with the
random habits of devset.py. Words in either test set are left out. The engine has to
build these from the stem and the ending, because no list holds them whole.
"""
import random
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from devset import habits, romanize, test_words  # noqa: E402

ENDINGS = ["हरूलाई", "हरूको", "हरूका", "हरूले", "हरूमा", "हरूबाट", "हरूसँग", "हरू", "लाई", "को", "का",
           "की", "ले", "मा", "बाट", "सँग", "देखि", "सम्म", "द्वारा", "भित्र", "माथि", "बीच"]


def main():
    trusted = {}
    for line in (ROOT / "engine/data/trusted-words.tsv").read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            w, c = line.split("\t")
            trusted[w] = int(c)
    excluded = test_words()
    rows = []
    for line in (ROOT / "build/wordlist/words-all.tsv").read_text(encoding="utf8").splitlines():
        if line.startswith("#"):
            continue
        w, c = line.split("\t")
        if int(c) > 2 or w in trusted or w in excluded:
            continue
        for e in ENDINGS:
            stem = w[: -len(e)]
            if w.endswith(e) and len(stem) >= 2 and trusted.get(stem, 0) >= 20 and stem not in excluded:
                rows.append(w)
                break
    rng = random.Random(20261206)
    for w in rng.sample(rows, min(1500, len(rows))):
        roman = romanize(w, habits(rng))
        if roman:
            print(f"{roman}\t{w}")


if __name__ == "__main__":
    main()
