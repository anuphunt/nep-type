"""List common Nepali words with ट, ठ, ड or ढ that the engine does not give first when they
are typed the plain chat way (t, th, d, dh), for the owner to review.

    bash scripts/build-shared-engine.sh
    python3 evaluation/wordlist/retroflex_misses.py [--min-count 100] [--out FILE]

The raw list is noisy (names, foreign words); data/review/retroflex-review-2026-12-08.tsv
holds the everyday words picked from it for review.

Words come from engine/data/trusted-words.tsv (Nepali Wikipedia counts). Each word is
romanised the way people usually type in chat: short vowels (ा → a, ी → i, ू → u),
retroflex letters typed like the dental ones, the inherent vowel dropped at the end of a
word, ँ and ं typed as n before a consonant and left out at the end. The word is then
looked up in both typing modes, and every word that does not come first is written to
the output file with one of these findings:

  missing   not in the first five suggestions at all
  low       in the first five, and what comes first is rarer on Nepali Wikipedia than
            this word, or not on the trusted list at all: a reviewed spelling would fix it
  shared    what comes first is another real word at least as common, typed the same
            way (साथी and साठी are both sathi): a list entry would break the other word,
            so only context can fix these

Nothing here reads the realtext test batches.
"""
import argparse
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "shared/python"))
TRUSTED = ROOT / "engine/data/trusted-words.tsv"
RETROFLEX = set("टठडढ")

CONSONANTS = {
    "क": "k", "ख": "kh", "ग": "g", "घ": "gh", "ङ": "ng", "च": "ch", "छ": "chh", "ज": "j",
    "झ": "jh", "ञ": "n", "ट": "t", "ठ": "th", "ड": "d", "ढ": "dh", "ण": "n", "त": "t",
    "थ": "th", "द": "d", "ध": "dh", "न": "n", "प": "p", "फ": "ph", "ब": "b", "भ": "bh",
    "म": "m", "य": "y", "र": "r", "ल": "l", "व": "b", "श": "s", "ष": "s", "स": "s", "ह": "h",
}
VOWELS = {"अ": "a", "आ": "a", "इ": "i", "ई": "i", "उ": "u", "ऊ": "u", "ऋ": "ri", "ए": "e",
          "ऐ": "ai", "ओ": "o", "औ": "au"}
SIGNS = {"ा": "a", "ि": "i", "ी": "i", "ु": "u", "ू": "u", "ृ": "ri", "े": "e", "ै": "ai",
         "ो": "o", "ौ": "au"}
NASAL = "ँं"
LOANS = ROOT / "engine/data/english-nepali.tsv"
# Spellings that differ only in these ways are the same word written two accepted ways
# (ठूलो and ठुलो, सङ्गठन and संगठन, झण्डा and झन्डा): either is a fine first choice.
VARIANTS = [("ङ्", "ं"), ("ञ्", "ं"), ("ण्", "ं"), ("न्", "ं"), ("म्", "ं"), ("ँ", "ं"),
            ("ी", "ि"), ("ू", "ु"), ("ई", "इ"), ("ऊ", "उ"), ("श", "स"), ("ष", "स"), ("व", "ब")]


def plain(word):
    for old, new in VARIANTS:
        word = word.replace(old, new)
    return word.rstrip("्")
VIRAMA = "्"


def romanise(word, medial_chandrabindu="n"):
    """The usual chat spelling of a Devanagari word, or None if it has other characters.
    A ँ before a consonant is typed n by some people and left out by others (हिँड्नु is
    hindnu or hidnu); medial_chandrabindu says which."""
    out = []
    chars = [c for c in word if c not in "‌‍"]
    for i, c in enumerate(chars):
        nxt = chars[i + 1] if i + 1 < len(chars) else ""
        if c == "ङ" and nxt == VIRAMA:
            out.append("n")  # ढुङ्गा is typed dhunga
        elif c in CONSONANTS:
            out.append(CONSONANTS[c])
            # The inherent vowel is typed unless a sign, a virama or the word end follows.
            if nxt and nxt not in SIGNS and nxt != VIRAMA and nxt not in NASAL:
                out.append("a")
            elif nxt and nxt in NASAL:
                out.append("a")
        elif c in VOWELS:
            out.append(VOWELS[c])
        elif c in SIGNS:
            out.append(SIGNS[c])
        elif c in NASAL:
            # Typed before a consonant (ठण्डा, डाँडा → danda); left out at the end (ठाउँ → thau).
            if nxt and nxt in CONSONANTS:
                out.append("n" if c == "ं" else medial_chandrabindu)
        elif c in (VIRAMA, "ः"):
            continue
        else:
            return None
    roman = "".join(out)
    return roman if roman.isascii() and roman.isalpha() else None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--min-count", type=int, default=100)
    parser.add_argument("--out", type=Path, default=ROOT / "build/wordlist/retroflex-misses.tsv")
    args = parser.parse_args()

    counts = {}
    for line in TRUSTED.read_text(encoding="utf8").splitlines()[1:]:
        word, count = line.split("\t")
        counts[word] = int(count)
    words = sorted((w for w, n in counts.items() if n >= args.min_count and set(w) & RETROFLEX),
                   key=lambda w: -counts[w])

    loans = {}
    for line in LOANS.read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            english, nepali = line.split("\t")[:2]
            loans[english] = nepali

    from neptype_engine import Engine
    engine = Engine()
    rows, checked, right, variants, english = [], 0, 0, 0, 0
    for word, roman in ((w, r) for w in words for r in dict.fromkeys(
            [romanise(w), romanise(w, "")]) if r and len(r) >= 2):
        checked += 1
        mixed = engine.candidates(roman, 0)
        nepali = engine.candidates(roman, 2)
        if nepali and nepali[0] == word and mixed and mixed[0] == word:
            right += 1
            continue
        top = nepali[:5]
        first = nepali[0] if nepali else ""
        if first and plain(first) == plain(word) and (mixed[0] == word or plain(mixed[0]) == plain(word)):
            variants += 1  # another accepted spelling of the same word comes first
            continue
        if first and plain(first) == plain(word) and mixed and mixed[0] == roman and plain(loans.get(roman, "")) == plain(word):
            english += 1  # an English word written in Nepali; the default mode keeps English by design
            continue
        if word not in top:
            finding = "missing"
        elif counts.get(first, 0) >= counts[word]:
            finding = "shared"
        else:
            finding = "low"
        if first and plain(first) == plain(word):
            # Right in All Nepali; only the default mode keeps it in English letters.
            finding = "english-first" if mixed and mixed[0] == roman else finding
        rows.append((roman, word, counts[word], mixed[0] if mixed else "", first,
                     counts.get(first, 0), top.index(word) + 1 if word in top else "", finding))
    engine.close()

    order = {"low": 0, "missing": 1, "english-first": 2, "shared": 3}
    rows.sort(key=lambda r: (order[r[7]], -r[2]))
    header = [
        "# Common words with ट ठ ड ढ that do not come first when typed the plain chat way.",
        f"# Made by evaluation/wordlist/retroflex_misses.py (--min-count {args.min_count}) on 2026-12-08:",
        f"# {checked} word spellings checked: {right} right first in both modes, {variants} with another",
        f"# accepted spelling first (ठुलो/ठूलो), {english} English words kept in English in the default",
        f"# mode by design, {len(rows)} listed here.",
        "# Counts are appearances on Nepali Wikipedia (engine/data/trusted-words.tsv), which has many",
        "# names and formal words. finding: low = a reviewed spelling would fix it; missing = not in",
        "# the first five; english-first = right in All Nepali, English first in the default mode;",
        "# shared = another real word at least as common is typed the same way (needs context).",
        "# owner check: write ok to add the word as the first choice for that Roman spelling,",
        "# skip to leave it, or another spelling to use instead.",
        "roman\tword\twiki count\tfirst (default mode)\tfirst (All Nepali)\tfirst's wiki count\tword's place\tfinding\towner check",
    ]
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text("\n".join(header + ["\t".join(map(str, r)) + "\t" for r in rows]) + "\n", encoding="utf8")
    by = {}
    for r in rows:
        by[r[7]] = by.get(r[7], 0) + 1
    print(f"{checked} checked, {right} right, {variants} variants, {english} English by design; listed {len(rows)}: {by}")
    print(f"Wrote {args.out}")


if __name__ == "__main__":
    main()
