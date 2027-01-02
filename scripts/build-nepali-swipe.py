#!/usr/bin/env python3
"""Build engine/data/nepali-swipe.tsv: the Nepali words that can be swiped, with their Roman spellings.

    cargo build --locked --release --manifest-path engine/Cargo.toml
    python3 scripts/build-nepali-swipe.py
    python3 scripts/build-nepali-swipe.py --check    # the committed list, as CI does

A swipe is matched to a Roman spelling, so the engine needs the spellings people really use for
common words (nepalko, janchu). They come from files already in the repository:

- words and counts from engine/data/trusted-words.tsv (Nepali Wikipedia), from MIN_COUNT up, with
  spellings made by the rules below;
- the hand-set spellings in engine/data/common-spelling-preferences.json;
- English words written in Nepali (office: अफिस) from engine/data/english-nepali.tsv, when it
  is an everyday word, or the trusted list has the Nepali spelling and it is a common word or a
  name that English suggestions write with a capital (London: लन्डन).

A spelling is kept only if the engine offers the word for it, so the list never holds a word
that typing the same letters cannot reach.

One header line, then "word<TAB>count<TAB>spellings", the most usual spelling first, sorted by
UTF-8 bytes. The counts come from CC BY-SA 4.0 text, and the output is under the same licence;
see data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt. Nothing here reads evaluation/realtext or
evaluation/nepalipi.
"""
import argparse
import hashlib
import importlib.util
import itertools
import json
import random
import re
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "engine/data"
OUT = DATA / "nepali-swipe.tsv"
RULES = 2
MIN_COUNT = 10
MAX_SPELLINGS = 12
# A hand-set word this common is a Nepali word that an English one only sounds like (hoe and हो,
# calm and काम), so it takes no English spelling. बस is rarer and takes bus.
NATIVE_COUNT = 1000
MAX_BYTES = 2_500_000
# How many spellings --check tries in the engine.
CHECKED = 1000
# A name, which only its capital in the English suggestions brings in.
NAME = ("लन्डन", "london")
INPUTS = ["trusted-words.tsv", "common-spelling-preferences.json", "english-nepali.tsv",
          "english-everyday-words.txt", "english-common-words.txt",
          "english-suggestions.tsv", "non-nepali-words.txt"]

CONSONANTS = {
    "क": ["k"], "ख": ["kh"], "ग": ["g"], "घ": ["gh"], "ङ": ["ng"], "च": ["ch"], "छ": ["ch", "chh"],
    "ज": ["j"], "झ": ["jh"], "ञ": ["n"], "ट": ["t"], "ठ": ["th"], "ड": ["d"], "ढ": ["dh"], "ण": ["n"],
    "त": ["t"], "थ": ["th"], "द": ["d"], "ध": ["dh"], "न": ["n"], "प": ["p"], "फ": ["ph", "f"],
    "ब": ["b"], "भ": ["bh"], "म": ["m"], "य": ["y"], "र": ["r"], "ल": ["l"], "व": ["b", "w"],
    "श": ["sh", "s"], "ष": ["sh", "s"], "स": ["s"], "ह": ["h"],
}
VOWELS = {"अ": "a", "आ": "a", "इ": "i", "ई": "i", "उ": "u", "ऊ": "u", "ऋ": "ri", "ए": "e", "ऐ": "ai",
          "ओ": "o", "औ": "au"}
SIGNS = {"ा": "a", "ि": "i", "ी": "i", "ु": "u", "ू": "u", "ृ": "ri", "े": "e", "ै": "ai", "ो": "o", "ौ": "au"}
HALANT = "्"
# Joined letters that Roman does not spell letter by letter.
JOINED = {"ज्ञ": ["gy"], "क्ष": ["ksh", "chh", "ks"]}
# Endings written as they are after a word that keeps its own spelling (nepal + ko).
ENDINGS = ["हरूको", "हरूलाई", "हरूले", "हरू", "को", "का", "की", "ले", "लाई", "मा", "बाट", "सँग", "देखि",
           "सम्म", "नै", "लगायत"]


def bare(word):
    """The word without joiners, which text writes or leaves out freely."""
    return word.replace("\u200c", "").replace("\u200d", "")


def folded(spelling):
    """The keys a finger passes: a repeated letter is one key."""
    return re.sub(r"(.)\1+", r"\1", spelling)


def syllables(word):
    """[(ways to write it, kind)]: "v" ends in a vowel, "s" may carry the inherent a, "n" is a
    nasal mark and None a consonant joined to the next one."""
    out = []
    i = 0
    while i < len(word):
        c = word[i]
        joined = JOINED.get(word[i:i + 3])
        i += 3 if joined else 1
        following = word[i:i + 1]
        if c in CONSONANTS:
            ways = joined or CONSONANTS[c]
            if following == HALANT:
                out.append((ways, None))
                i += 1
            elif following and following in SIGNS:
                out.append(([w + SIGNS[following] for w in ways], "v"))
                i += 1
            else:
                out.append((ways, "s"))
        elif c in VOWELS:
            out.append(([VOWELS[c]], "v"))
        elif c in "ंँ":
            out.append((["n"] if i < len(word) else ["", "n"], "n"))
        elif c not in "्ः":
            return []
    return out


def plain_spellings(word):
    parts = syllables(word)
    ways = []
    for j, (options, kind) in enumerate(parts):
        if kind == "s":
            with_a = [o + "a" for o in options]
            before = parts[j - 1][1] if j else None
            if j == len(parts) - 1:
                # nepal, but garcha: the last a is written after joined consonants.
                options = options if j and before is not None else with_a
            elif before in ("v", "s") and parts[j + 1][1] == "v" and parts[j + 1][0][0][0] not in "aeiou":
                options = with_a + options  # sarakar, sarkar
            else:
                options = with_a
        ways.append(options)
    return list(dict.fromkeys("".join(p) for p in itertools.islice(itertools.product(*ways), 64)))


def spellings(word):
    for ending in ENDINGS:
        if word.endswith(ending) and len(word) > len(ending) + 1:
            tails = plain_spellings(ending)
            return [s + t for s in plain_spellings(word[:-len(ending)]) for t in tails][:MAX_SPELLINGS]
    return plain_spellings(word)[:MAX_SPELLINGS]


def lines(name):
    return [line for line in (DATA / name).read_text(encoding="utf8").splitlines() if line and not line.startswith("#")]


def wanted():
    """{word: spellings} before the engine is asked, and {word: count}."""
    counts = {word: int(count) for word, count in (line.split("\t") for line in lines("trusted-words.tsv"))}
    excluded = set(lines("non-nepali-words.txt"))
    preferences = json.loads((DATA / "common-spelling-preferences.json").read_text(encoding="utf8"))
    everyday = set(lines("english-everyday-words.txt"))
    common = set(lines("english-common-words.txt"))
    # english-common-words.txt has no names. The other pairs are left out: many only sound like a
    # Nepali word (mah and मा).
    suggested = (line.split("\t")[0] for line in lines("english-suggestions.tsv"))
    common |= {form.lower() for form in suggested if form != form.lower()}
    rows = {}
    # Hand-set spellings first: they are the most usual ones.
    for table in ("spellings", "forms"):
        for spelling, words in preferences[table].items():
            for word in words:
                rows.setdefault(bare(word), []).append(spelling.lower())
    handset = set(rows)
    for word, options in rows.items():
        # That file is in alphabetical order. People write janchu more than janchhu, but achha.
        if "च्छ" not in word:
            paths = list(map(folded, options))
            options.sort(key=lambda s: (paths.index(folded(s)), "chh" in s))
    for word, count in counts.items():
        if count >= MIN_COUNT:
            rows.setdefault(word, []).extend(spellings(word))
    for line in lines("english-nepali.tsv"):
        english, word = line.split("\t")[:2]
        word = bare(word)
        if word in handset and counts.get(word, 0) >= NATIVE_COUNT:
            continue
        if english in everyday or (english in common and word in counts):
            rows.setdefault(word, []).append(english)
    kept = {}
    for word, options in rows.items():
        options = [s for s in dict.fromkeys(options) if re.fullmatch("[a-z]{2,32}", s) and len(folded(s)) > 1]
        # The hand-set spellings also hold words kept in Roman letters (veg).
        if options and word not in excluded and re.fullmatch("[\u0900-\u097f]+", word):
            kept[word] = options
    return kept, counts


def load_engine(library=None):
    """The shared engine through its C interface, as the swipe accuracy check loads it."""
    spec = importlib.util.spec_from_file_location("english_swipe", ROOT / "evaluation/english-swipe/verify.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.Engine(library or module.default_library())


def offered(engine, spelling):
    """{word without joiners: word as written} for what typing the spelling offers in All Nepali."""
    reply = engine.query({"op": "session", "state": {"roman": "", "context": [], "selection": 0, "mode": 2},
                          "learned": {}, "actions": [{"op": "append", "text": spelling}]})
    return {bare(word): word for word in reply["candidates"]}


def header(rows):
    digests = {name: hashlib.sha256((DATA / name).read_bytes()).hexdigest() for name in INPUTS}
    return "# " + json.dumps({"built by": "scripts/build-nepali-swipe.py", "rules": RULES, "minCount": MIN_COUNT,
                              "words": len(rows), "spellings": sum(len(r[2]) for r in rows),
                              "licence": "CC BY-SA 4.0 (Nepali Wikipedia contributors)", "inputs": digests})


def build(engine):
    kept, counts = wanted()
    every = sorted({s for options in kept.values() for s in options})
    with ThreadPoolExecutor(8) as pool:
        answers = dict(zip(every, pool.map(lambda s: offered(engine, s), every, chunksize=64)))
    rows = []
    for word, options in kept.items():
        found = [s for s in options if word in answers[s]]
        if found:
            rows.append((answers[found[0]][word], counts.get(word, 0), found))
    rows.sort(key=lambda row: row[0].encode("utf8"))
    dropped = sum(map(len, kept.values())) - sum(len(r[2]) for r in rows)
    print(f"{len(rows)} words, {sum(len(r[2]) for r in rows)} spellings; {dropped} spellings the engine does not offer")
    return header(rows) + "\n" + "".join(f"{w}\t{c}\t{' '.join(s)}\n" for w, c, s in rows)


def check(engine, path):
    """What is wrong with the list at `path`, as lines to print."""
    head, *body = path.read_text(encoding="utf8").splitlines()
    try:
        info = json.loads(head.removeprefix("# "))
        rows = [(word, int(count), spelled.split(" ")) for word, count, spelled in (line.split("\t") for line in body)]
    except ValueError as error:
        return [f"{path.name} is not in the format of the build: {error}"]
    wrong = []
    for name in INPUTS:
        if info.get("inputs", {}).get(name) != hashlib.sha256((DATA / name).read_bytes()).hexdigest():
            wrong.append(f"{name} changed after {path.name} was built; run python3 scripts/build-nepali-swipe.py")
    if info.get("rules") != RULES or info.get("minCount") != MIN_COUNT:
        wrong.append(f"{path.name} was built by other rules; run python3 scripts/build-nepali-swipe.py")
    pairs = [(word, spelling) for word, _, spelled in rows for spelling in spelled]
    if (info.get("words"), info.get("spellings")) != (len(rows), len(pairs)):
        wrong.append("the header does not count the words and spellings")
    words = [word for word, _, _ in rows]
    if words != sorted(set(words), key=lambda word: word.encode("utf8")):
        wrong.append("the words are not sorted, or one is there twice")
    wrong += [f"not a Nepali word: {word}" for word in words if not re.fullmatch("[\u0900-\u097f\u200c\u200d]+", word)]
    wrong += [f"not a spelling that can be swiped: {word} {s}" for word, s in pairs if not re.fullmatch("[a-z]{2,32}", s) or len(folded(s)) < 2]
    wrong += [f"in non-nepali-words.txt: {word}" for word in set(map(bare, words)) & set(lines("non-nepali-words.txt"))]
    if NAME not in {(bare(word), spelling) for word, spelling in pairs}:
        wrong.append("not in the list: " + " ".join(NAME))
    size = path.stat().st_size
    if size > MAX_BYTES:
        wrong.append(f"{size} bytes is over the limit of {MAX_BYTES}")
    sample = random.Random(1).sample(pairs, min(CHECKED, len(pairs)))
    reached = sum(bare(word) in offered(engine, spelling) for word, spelling in sample)
    if reached < 0.99 * len(sample):
        wrong.append(f"the engine offers the listed word for only {reached} of {len(sample)} spellings")
    return wrong


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--library", help="shared engine library (default: the release build)")
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--check", type=Path, nargs="?", const=OUT, help="check the committed list instead of building it")
    args = parser.parse_args()
    sys.stdout.reconfigure(encoding="utf8")
    if args.check:
        wrong = check(load_engine(args.library), args.check)
        for line in wrong[:20]:
            print(f"FAIL: {line}")
        if wrong:
            sys.exit(1)
        print("Nepali swipe list: passed.")
        return
    text = build(load_engine(args.library))
    size = len(text.encode("utf8"))
    if size > MAX_BYTES:
        raise SystemExit(f"{size} bytes is over the limit of {MAX_BYTES}")
    args.out.write_text(text, encoding="utf8")
    print(f"wrote {args.out.name}: {size} bytes")


if __name__ == "__main__":
    main()
