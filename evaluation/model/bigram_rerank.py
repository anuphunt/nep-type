"""Offline measurement for step 5: what a small sentence-level model adds to the engine.

The model is a word-pair (bigram) model from Nepali Wikipedia that reorders the engine's
top five suggestions for each word using the word before it. Nothing is built into the
apps; this only measures accuracy, size and speed.

    python3 evaluation/model/bigram_rerank.py --dump build/wordlist/newiki-20261201-pages-articles.xml.bz2

1. Articles with an even position in the dump give the word and pair counts; articles
   with an odd position give 600 held-out dev sentences, typed in Roman with the random
   habits of evaluation/wordlist/devset.py.
2. The weight between the engine's order and the pair model is chosen on those dev
   sentences only.
3. With that weight, every test batch is scored once, engine alone against engine plus
   pair model. The test sets are not used to choose anything.

Two designs are measured. "all words": the model may reorder every word. "unreviewed
only": words with a reviewed dictionary entry or a spelling preference keep the engine's
choice, the shape the plan proposes. The reviewed keys come from
build/wordlist/lexicon-pools.jsonl (engine/examples/calibration_pool.rs -- 1).
"""
import argparse
import collections
import json
import math
from pathlib import Path
import random
import re
import sys
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "shared/python"))
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "evaluation/wordlist"))
sys.path.insert(0, str(ROOT / "evaluation/realtext"))
import importlib.util  # noqa: E402

spec = importlib.util.spec_from_file_location("wordlist", ROOT / "scripts/build-trusted-wordlist.py")
wordlist = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wordlist)
from devset import habits, romanize, test_words  # noqa: E402
import run as realtext  # noqa: E402

NATIVE = re.compile(r"[ऀ-ॿ]")


def pieces(dump):
    """(article index, clause words) for every clause in the dump."""
    for index, text in enumerate(wordlist.pages(dump)):
        for line in wordlist.clean(text).split("\n"):
            for piece in re.split(r"[।॥.,;:!?()\[\]\"'|=*#]", line):
                words = [wordlist.normalize(w) for w in wordlist.WORD.findall(piece)]
                words = [w for w in words if wordlist.valid(w)]
                if words:
                    yield index, words


class Model:
    def __init__(self, unigrams, bigrams):
        self.unigrams, self.bigrams = unigrams, bigrams
        self.total = sum(unigrams.values())

    def score(self, previous, word):
        """Stupid-backoff log score of `word` after `previous`."""
        pair = self.bigrams.get((previous, word), 0) if previous else 0
        if pair:
            return math.log(pair / self.unigrams[previous])
        return math.log(0.4 * (self.unigrams.get(word, 0) + 0.5) / self.total)


def rerank(model, options, weight):
    """Best path through per-word option lists. options[i] is the engine's order."""
    best = {None: (0.0, [])}
    for choices in options:
        step = {}
        for rank, word in enumerate(choices):
            prior = -weight * rank
            score, path = max(((s + prior + model.score(prev, word), p) for prev, (s, p) in best.items()),
                              key=lambda x: x[0])
            if word not in step or score > step[word][0]:
                step[word] = (score, path + [word])
        best = step
    return max(best.values(), key=lambda x: x[0])[1]


REVIEWED = set()


def options_for(engine, typed_words, first_choices, mode, protect=False):
    out = []
    for typed, first in zip(typed_words, first_choices):
        values = [first] + [c for c in engine.candidates(typed.lower(), mode)[:5] if c != first]
        if not NATIVE.search(first) or (protect and typed.lower() in REVIEWED):
            values = [first]  # kept as the engine wrote it
        out.append(values[:5])
    return out


def evaluate(engine, model, cases, protect, report):
    dev_options = [options_for(engine, t, f, 2, protect) for t, f, _ in cases]
    total = sum(len(c[2]) for c in cases)
    base = sum(f == w for _, first, want in cases for f, w in zip(first, want))
    print(f"  dev, engine alone: {base / total:.1%}")
    results = {}
    for weight in (0.5, 1, 2, 3, 4, 6, 8, 12):
        right = sum(g == w for (_, _, want), opts in zip(cases, dev_options)
                    for g, w in zip(rerank(model, opts, weight), want))
        results[weight] = right / total
        print(f"  dev, with pair model, weight {weight}: {right / total:.1%}")
    weight = max(results, key=results.get)
    print(f"  chosen weight on dev: {weight}")
    report.update({"devWords": total, "devEngine": base / total, "devWithModel": results, "weight": weight, "tests": {}})
    spent = words = 0
    for path in sorted(ROOT.joinpath("evaluation/realtext").glob("sentences*.tsv"),
                       key=lambda p: (p.stem != "sentences", p.stem)):
        rows = realtext.load(path)
        for name, mode in (("mixed", 0), ("All Nepali", 2)):
            alone = with_model = n = 0
            for row in rows:
                written = [realtext.clean(w) for w in realtext.WORD.findall(engine.document(row["roman"], mode)["output"])]
                n += len(row["typed"])
                if len(written) != len(row["typed"]):
                    continue
                opts = options_for(engine, row["typed"], written, mode, protect)
                t0 = time.perf_counter()
                better = rerank(model, opts, weight)
                spent += time.perf_counter() - t0
                words += len(opts)
                for w, b, acc in zip(written, better, row["accepted"][mode]):
                    alone += w in acc
                    with_model += realtext.clean(b) in acc
            report["tests"][f"{path.stem} {name}"] = [alone / n, with_model / n]
            print(f"  {path.stem:22} {name:10} engine {alone / n:6.1%}   with pair model {with_model / n:6.1%}")
    report["msPerWordPython"] = 1000 * spent / words
    print(f"  reranking time in Python (model only): {1000 * spent / words:.3f} ms per word")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dump", type=Path, required=True)
    parser.add_argument("--min-pair", type=int, default=2)
    args = parser.parse_args()

    excluded = test_words()
    unigrams, bigrams, dev_pool = collections.Counter(), collections.Counter(), []
    for index, words in pieces(args.dump):
        if index % 2 == 0:
            unigrams.update(words)
            bigrams.update(zip(words, words[1:]))
        elif 5 <= len(words) <= 12 and not excluded.intersection(words):
            dev_pool.append(words)
    bigrams = collections.Counter({k: v for k, v in bigrams.items() if v >= args.min_pair})
    model = Model(unigrams, bigrams)
    size = sum(len(a.encode()) + len(b.encode()) + 4 for a, b in bigrams)
    print(f"Pair model: {len(bigrams):,} pairs seen {args.min_pair}+ times, about {size / 1e6:.1f} MB as plain "
          f"pairs with 4-byte counts (before compression); {len(unigrams):,} words")
    for line in open(ROOT / "build/wordlist/lexicon-pools.jsonl", encoding="utf8"):
        REVIEWED.add(json.loads(line)["key"])
    REVIEWED.update(json.loads((ROOT / "engine/data/common-spelling-preferences.json").read_text())["spellings"])

    rng = random.Random(20261205)
    from neptype_engine import Engine
    engine = Engine()
    report = {"pairs": len(bigrams), "approxBytes": size, "designs": {}}
    try:
        cases = []
        for words in rng.sample(dev_pool, 600):
            h = habits(rng)
            typed = [romanize(w, h) for w in words]
            if not all(typed):
                continue
            first = re.findall(r"[^\s]+", engine.document(" ".join(typed), 2)["output"])
            if len(first) == len(typed):
                cases.append((typed, first, words))
        print(f"Dev: {len(cases)} held-out Wikipedia sentences")
        for design, protect in (("all words", False), ("unreviewed only", True)):
            print(f"\nDesign: {design}")
            report["designs"][design] = {}
            evaluate(engine, model, cases, protect, report["designs"][design])
    finally:
        engine.close()
    (HERE / "bigram-results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    main()
