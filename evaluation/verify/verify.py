"""Check that an engine change breaks no word that worked before.

    python3 evaluation/verify/verify.py             # compare with the baseline; exit 1 if anything broke
    python3 evaluation/verify/verify.py --update    # accept the current results as the new baseline
    python3 evaluation/verify/verify.py --quick     # one case in ten, for a fast local loop
    python3 evaluation/verify/verify.py --words DIR # with the word update saved in DIR (words.txt)

Every case is run through the shared engine (build it first with scripts/build-shared-engine.sh)
in mixed mode (0, the app default) and, where the set has an All Nepali answer, All Nepali mode (2).
Each result is stored as one code: 1 = right as the first choice, 2-5 = right but lower in the
top five (sentence words use t instead), 0 = not in the top five. The run fails when any case
that was 1 in the baseline is no longer 1, or when a case that was in the top five drops out of it. Fixes never fail the run; they are listed so the
baseline can be updated on purpose. The baseline is one plain TSV per set in baseline/, so a pull
request's diff shows exactly which words changed. See README.md for the sets and how to read the report.
"""

import argparse
import gzip
import hashlib
import json
import multiprocessing as mp
import os
import re
import sys
import time
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
BASELINE = HERE / "baseline"
# Sets built from the private dictionary exports (data/compiled, not in git). Their baseline holds
# those Roman spellings, so it stays on this machine in a git-ignored folder, and CI skips them.
PRIVATE_BASELINE = HERE / "private-baseline"
PRIVATE_SETS = {"reviewed", "variants", "typos"}
PRIVATE_FILES = [ROOT / "data/compiled" / n for n in
                 ("roman-nepali-reviewed.json", "roman-nepali-intentional.tsv.gz", "roman-nepali-typos.tsv.gz")]
CHANGES = HERE / "CHANGES.md"
MODE_NAMES = {0: "mixed", 2: "all-nepali"}
# Joiners stay inside a word (गर्‍यो is one word); clean() drops them before comparing.
WORD = re.compile("[A-Za-zऀ-ॣ०-ॿ/\u200c\u200d]+")
sys.path.insert(0, str(ROOT / "shared/python"))


def clean(word):
    """NFC without joiners, lower-case for Roman, so र्‍य and र्य or Food and food compare equal."""
    return unicodedata.normalize("NFC", word).replace("‌", "").replace("‍", "").lower()


def comment_free(path):
    for line in path.read_text(encoding="utf8").splitlines():
        if line.strip() and not line.startswith("#"):
            yield line


# ---------------------------------------------------------------- test sets
# A word set is {roman: {mode: accepted spellings}}. A sentence set is a list of
# (key, roman sentence, {mode: [accepted spellings for each typed word]}).

def realtext():
    rows = []
    folder = ROOT / "evaluation/realtext"
    for path in sorted([*folder.glob("sentences*.tsv"), *folder.glob("mixed-*.tsv")]):
        for number, line in enumerate(path.read_text(encoding="utf8").splitlines(), 1):
            if not line.strip() or line.startswith("#"):
                continue
            kind, roman, nepali, *rest = line.split("\t")
            answers = {0: nepali, 2: rest[0] if path.name.startswith("mixed") else nepali}
            accepted = {m: [{clean(w) for w in word.split("/")} for word in WORD.findall(a)] for m, a in answers.items()}
            rows.append((f"{path.stem}:{number}", roman, accepted))
    return rows


def nepalipi_sentences():
    data = json.loads((HERE / "data/nepalipi-v1.1.0/sentence-cases.json").read_text(encoding="utf8"))
    rows = []
    for case in data["cases"]:
        words = [{clean(w)} for w in WORD.findall(case["references"][0])]
        rows.append((case["id"], case["roman"], {0: words, 2: words}))
    return rows


def nepalipi_words():
    data = json.loads((HERE / "data/nepalipi-v1.1.0/word-cases.json").read_text(encoding="utf8"))
    out = {}
    for case in data["cases"]:
        accepted = {clean(r) for r in case["references"]}
        out.setdefault(case["roman"].lower(), {0: set(), 2: set()})
        for mode in (0, 2):
            out[case["roman"].lower()][mode] |= accepted
    return out


def reviewed():
    data = json.loads((ROOT / "data/compiled/roman-nepali-reviewed.json").read_text(encoding="utf8"))
    return {roman: {0: {clean(w) for w in words}, 2: {clean(w) for w in words}} for roman, words in data.items()}


def _trusted_pairs(path):
    """Roman spellings whose Nepali word is one of the 109,000 most used (Nepali Wikipedia)."""
    trusted = {line.split("\t")[0] for line in comment_free(ROOT / "engine/data/trusted-words.tsv")}
    out = {}
    with gzip.open(path, "rt", encoding="utf8") as rows:
        for line in rows:
            roman, nepali = line.rstrip("\n").split("\t")[:2]
            if nepali in trusted:
                out.setdefault(roman, {0: set(), 2: set()})
                for mode in (0, 2):
                    out[roman][mode].add(clean(nepali))
    return out


def variants():
    """Every spelling variant in the engine's data for the most used Nepali words."""
    return _trusted_pairs(ROOT / "data/compiled/roman-nepali-intentional.tsv.gz")


def typos():
    """Common typing slips of the most used Nepali words, with the word that was meant."""
    return _trusted_pairs(ROOT / "data/compiled/roman-nepali-typos.tsv.gz")


def english_kept():
    """Common English words should stay in Roman letters in mixed mode."""
    return {w: {0: {w}} for w in (l.strip().lower() for l in comment_free(ROOT / "engine/data/english-common-words.txt")) if w.isalpha()}


def english_in_nepali():
    """English words written in Nepali letters, for All Nepali mode."""
    out = {}
    for line in comment_free(ROOT / "engine/data/english-nepali.tsv"):
        english, nepali = line.split("\t")[:2]
        out.setdefault(english.lower(), {2: set()})[2].add(clean(nepali))
    return out


WORD_SETS = {"reviewed": reviewed, "variants": variants, "typos": typos, "nepalipi-words": nepalipi_words,
             "english-kept": english_kept, "english-in-nepali": english_in_nepali}
SENTENCE_SETS = {"realtext": realtext, "nepalipi-sentences": nepalipi_sentences}
DESCRIPTIONS = {
    "realtext": "Real sentences written for NepType (evaluation/realtext), every word",
    "nepalipi-sentences": "Nepalipi benchmark v1.1.0, 120 long sentences, every word",
    "nepalipi-words": "Nepalipi benchmark v1.1.0, 4,092 words",
    "reviewed": "Reviewed Roman to Nepali pairs in the engine's own data",
    "variants": "Spelling variants of the most used Nepali words (engine data)",
    "typos": "Typing slips of the most used Nepali words (engine data)",
    "english-kept": "Common English words kept in Roman letters",
    "english-in-nepali": "English words written in Nepali letters",
}


# ---------------------------------------------------------------- running the engine
_engine = None
_problem = None


def words_revision(folder):
    """The revision of the word update in `folder`, which every process here must use."""
    return json.loads((folder / "words.txt").read_bytes().split(b"\n", 1)[1])["revision"]


def open_engine(words):
    """An engine with the word update in the folder `words`, or with the built-in words."""
    from neptype_engine import Engine
    if words is None:
        return Engine()
    engine, wanted = Engine(words=words), words_revision(words)
    if engine.words_revision() != wanted:
        raise RuntimeError(f"The engine uses word revision {engine.words_revision()}, not {wanted}")
    return engine


def _start(words):
    # A pool starts a failed worker again for ever, so the first job reports the problem instead.
    global _engine, _problem
    try:
        _engine = open_engine(words)
    except Exception as error:
        _problem = f"{type(error).__name__}: {error}"


def _words(job):
    """[(roman, mode, accepted)] -> [(code, first suggestion)]"""
    out = []
    for roman, mode, accepted in job:
        top = [clean(c) for c in _engine.candidates(roman, mode)[:5]]
        rank = next((i for i, c in enumerate(top) if c in accepted), None)
        out.append(("0" if rank is None else str(rank + 1), top[0] if top else ""))
    return out


def _sentences(job):
    """[(key, roman, mode, accepted per word)] -> [(key#i, code, written word)]"""
    out = []
    for key, roman, mode, accepted in job:
        typed = WORD.findall(roman)
        written = [clean(w) for w in WORD.findall(_engine.document(roman, mode)["output"])]
        aligned = len(written) == len(typed)
        for i, (word, want) in enumerate(zip(typed, accepted)):
            if aligned and written[i] in want:
                code = "1"
            else:
                top = [clean(c) for c in _engine.candidates(word.lower(), mode)[:5]]
                code = "t" if set(top) & want else "0"
            out.append((f"{key}#{i}", code, written[i] if aligned else "(words out of line)"))
    return out


def available(name):
    return name not in PRIVATE_SETS or all(p.exists() for p in PRIVATE_FILES)


def run(quick, workers, words=None):
    """{set|mode: {key: (code, got, want)}}"""
    jobs, meta = [], []
    for name, load in WORD_SETS.items():
        if not available(name):
            print(f"Skipping {name}: the private dictionary exports are not on this machine.")
            continue
        data = load()
        if quick:
            data = {k: v for k, v in data.items() if int(hashlib.sha1(k.encode()).hexdigest()[:4], 16) % 10 == 0}
        for mode in (0, 2):
            cases = [(roman, mode, modes[mode]) for roman, modes in data.items() if mode in modes]
            for i in range(0, len(cases), 500):
                jobs.append((_words, cases[i:i + 500]))
                meta.append((f"{name}|{MODE_NAMES[mode]}", "word", cases[i:i + 500]))
    for name, load in SENTENCE_SETS.items():
        rows = load()
        for mode in (0, 2):
            cases = [(key, roman, mode, accepted[mode]) for key, roman, accepted in rows if mode in accepted]
            for i in range(0, len(cases), 20):
                jobs.append((_sentences, cases[i:i + 20]))
                meta.append((f"{name}|{MODE_NAMES[mode]}", "sentence", cases[i:i + 20]))
    with mp.get_context("spawn").Pool(workers, initializer=_start, initargs=(words,)) as pool:
        answers = pool.map(_call, jobs, chunksize=1)
    results = {}
    for (label, kind, cases), answer in zip(meta, answers):
        bucket = results.setdefault(label, {})
        if kind == "word":
            for (roman, _, want), (code, got) in zip(cases, answer):
                bucket[roman] = (code, got, "/".join(sorted(want)))
        else:
            wants = {f"{key}#{i}": "/".join(sorted(w)) for key, _, _, acc in cases for i, w in enumerate(acc)}
            for key, code, got in answer:
                bucket[key] = (code, got, wants[key])
    return results


def _call(job):
    if _problem:
        raise RuntimeError(_problem)
    function, cases = job
    return function(cases)


# ---------------------------------------------------------------- baseline and report

def load_baseline():
    """{set|mode: {key: code}} from baseline/<set>.tsv (columns: key, mixed code, all-nepali code)."""
    out = {}
    for path in sorted([*BASELINE.glob("*.tsv"), *PRIVATE_BASELINE.glob("*.tsv")]):
        for line in path.read_text(encoding="utf8").splitlines():
            if line.startswith("#"):
                continue
            key, *codes = line.split("\t")
            for mode, code in zip(MODE_NAMES.values(), codes):
                if code != "-":
                    out.setdefault(f"{path.stem}|{mode}", {})[key] = code
    return out


def save_baseline(results, engine_id):
    for name in [*WORD_SETS, *SENTENCE_SETS]:
        if not available(name):
            continue  # keep the stored baseline of a set that could not run here
        folder = PRIVATE_BASELINE if name in PRIVATE_SETS else BASELINE
        folder.mkdir(exist_ok=True)
        columns = [results.get(f"{name}|{mode}", {}) for mode in MODE_NAMES.values()]
        keys = sorted(set().union(*columns))
        lines = [f"# {DESCRIPTIONS[name]}. Engine dictionary {engine_id[:12]}. Columns: typed, mixed, all-nepali "
                 "(1 first, 2-5 or t lower in the top five, 0 missing, - not tested)."]
        lines += ["\t".join([key, *(col[key][0] if key in col else "-" for col in columns)]) for key in keys]
        (folder / f"{name}.tsv").write_text("\n".join(lines) + "\n", encoding="utf8")


def scores(codes):
    n = len(codes)
    first = sum(c == "1" for c in codes)
    top = sum(c != "0" for c in codes)
    return n, first, top


def compare(results, baseline):
    rows, broken, fixed, dropped = [], {}, {}, {}
    for label in results:
        now = results[label]
        old = baseline.get(label, {})
        b, f, d = [], [], []
        for key, (code, got, want) in now.items():
            before = old.get(key)
            if before is None:
                continue
            if before == "1" and code != "1":
                b.append((key, got, want))
            elif before != "1" and code == "1":
                f.append((key, got, want))
            elif before not in ("0", "1") and code == "0":
                d.append((key, got, want))
        broken[label], fixed[label], dropped[label] = b, f, d
        shared = [k for k in now if k in old]
        rows.append((label, scores([old[k] for k in shared]) if old else None, scores([now[k][0] for k in now]),
                     len(f), len(b), len(d), len(now) - len(shared)))
    return rows, broken, fixed, dropped


def pct(part, whole):
    return f"{100 * part / whole:.1f}%" if whole else "-"


def report(rows, broken, fixed, dropped, engine_id, seconds, limit=40, public_only=False):
    lines = ["# NepType accuracy check", "",
             f"Engine dictionary `{engine_id[:12]}`, {sum(r[2][0] for r in rows):,} cases in {seconds:.0f} s.", "",
             "| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |",
             "|---|---|---:|---:|---:|---:|---:|---:|---:|"]
    for label, old, now, nf, nb, nd, new in rows:
        name, mode = label.split("|")
        before = pct(old[1], old[0]) if old else "new"
        lines.append(f"| {name} | {mode} | {now[0]:,} | {before} | {pct(now[1], now[0])} | {pct(now[2], now[0])} | {nf} | **{nb}** | {nd} |")
    for title, table in (("Broken: right first before, not now", broken), ("Fell out of the top five", dropped), ("Fixed", fixed)):
        items = [(label, item) for label in table for item in table[label]
                 if not (public_only and label.split("|")[0] in PRIVATE_SETS)]
        if not items:
            continue
        lines += ["", f"## {title} ({len(items):,})", "", "| Set | Typed | First choice now | Expected |", "|---|---|---|---|"]
        for label, (key, got, want) in items[:limit]:
            lines.append(f"| {label} | `{key}` | {got} | {want} |")
        if len(items) > limit:
            lines.append(f"| … | {len(items) - limit:,} more | | |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--update", action="store_true", help="write the current results as the new baseline")
    parser.add_argument("--quick", action="store_true", help="run one case in ten (cannot be used with --update)")
    parser.add_argument("--report", type=Path, help="also write the report to this Markdown file")
    parser.add_argument("--words", type=Path, help="use the word update saved in this folder")
    parser.add_argument("--results", type=Path, help="also write every result, and the skipped sets, to this JSON file")
    parser.add_argument("--workers", type=int, default=min(8, os.cpu_count() or 2))
    args = parser.parse_args()
    if args.quick and args.update:
        parser.error("--update needs a full run")
    if args.words and args.update:
        parser.error("the baseline is for the built-in words")

    try:
        probe = open_engine(args.words)
    except Exception as error:
        raise SystemExit(f"The check did not run. {type(error).__name__}: {error}")
    engine_id = probe.dictionary_id
    probe.close()

    start = time.time()
    try:
        results = run(args.quick, args.workers, args.words)
    except RuntimeError as error:
        raise SystemExit(f"The check did not finish. {error}")
    seconds = time.time() - start
    baseline = load_baseline()
    rows, broken, fixed, dropped = compare(results, baseline)
    text = report(rows, broken, fixed, dropped, engine_id, seconds)
    print(text)
    if args.report:
        args.report.write_text(text, encoding="utf8")
    if args.results:
        args.results.write_text(json.dumps({
            "engine": engine_id, "revision": words_revision(args.words) if args.words else None,
            "skipped": [name for name in WORD_SETS if not available(name)],
            "results": {label: {key: [code, got] for key, (code, got, _) in cases.items()} for label, cases in results.items()},
        }, ensure_ascii=False), encoding="utf8")

    if args.update:
        save_baseline(results, engine_id)
        # CHANGES.md is committed, so it lists words from the public sets only.
        CHANGES.write_text(report(rows, broken, fixed, dropped, engine_id, seconds, public_only=True), encoding="utf8")
        print(f"Wrote {BASELINE.relative_to(ROOT)} and {CHANGES.relative_to(ROOT)}. Commit both with the engine change.")
        return 0
    if not baseline:
        print("No baseline yet: run with --update.")
        return 2
    # A first-choice count can only fall if some case broke, so these two lists are the whole rule.
    if any(broken.values()) or any(dropped.values()):
        print("FAILED: some words that were right first, or were in the top five, no longer are. If that is "
              "intended, review the lists above, then run with --update and commit the new baseline.")
        return 1
    if any(fixed.values()):
        print("Passed, with improvements. Run with --update to lock them in.")
    else:
        print("Passed: no changes.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
