"""Make a synthetic dev set for calibrating the word-list ranking: Nepali words sampled by
how often they appear in the trusted list, each typed in Roman the way people casually do.

    python3 evaluation/wordlist/devset.py > build/wordlist/dev.tsv

Columns: Roman, Nepali, count. Typing habits are chosen at random per word with fixed odds
(ा as a or aa, श and ष as s or sh, व as b, v or w, a dropped short a, and so on), so the
set is not written to suit the engine's reading rules. Every word that appears in either
test set (evaluation/realtext, evaluation/nepalipi) is left out, so calibrating on this set
cannot tune on them.
"""
import json
from pathlib import Path
import random
import re
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[2]
CONSONANTS = {
    "क": "k", "ख": "kh", "ग": "g", "घ": "gh", "ङ": "ng", "च": "ch", "छ": "chh", "ज": "j",
    "झ": "jh", "ञ": "n", "ट": "t", "ठ": "th", "ड": "d", "ढ": "dh", "ण": "n", "त": "t",
    "थ": "th", "द": "d", "ध": "dh", "न": "n", "प": "p", "फ": "ph", "ब": "b", "भ": "bh",
    "म": "m", "य": "y", "र": "r", "ल": "l", "व": "w", "श": "sh", "ष": "sh", "स": "s", "ह": "h",
}
SIGNS = {"ा": "aa", "ि": "i", "ी": "i", "ु": "u", "ू": "u", "ृ": "ri", "े": "e", "ै": "ai", "ो": "o", "ौ": "au"}
VOWELS = {"अ": "a", "आ": "aa", "इ": "i", "ई": "i", "उ": "u", "ऊ": "u", "ऋ": "ri", "ए": "e", "ऐ": "ai", "ओ": "o", "औ": "au"}
VIRAMA, ANUSVARA, CANDRA, VISARGA = "्", "ं", "ँ", "ः"


def habits(rng):
    return {
        "aa": rng.random() < 0.4,          # ा typed aa (else a)
        "ee": rng.random() < 0.15,         # ी typed ee
        "oo": rng.random() < 0.1,          # ू typed oo
        "s_for_sh": rng.random() < 0.35,   # श, ष typed s
        "b_for_v": rng.random() < 0.35,    # व typed b at the start of a word
        "v": rng.random() < 0.5,           # व typed v (else w)
        "ch_for_chh": rng.random() < 0.35, # छ typed ch
        "candra": rng.random() < 0.5,      # ँ typed n (else left out)
        "drop": rng.random() < 0.8,        # short a dropped where it is not pronounced
    }


def romanize(word, h):
    units = []  # (roman consonant or vowel, kind) with kind "C" or "V"
    chars = list(word)
    i = 0
    while i < len(chars):
        c = chars[i]
        if c in CONSONANTS:
            r = CONSONANTS[c]
            if c in "शष" and h["s_for_sh"]:
                r = "s"
            if c == "व":
                r = "b" if (not units and h["b_for_v"]) else ("v" if h["v"] else "w")
            if c == "छ" and h["ch_for_chh"]:
                r = "ch"
            if c == "क" and chars[i + 1:i + 3] == [VIRAMA, "ष"]:
                r, i = "ksh", i + 2
            elif c == "ज" and chars[i + 1:i + 3] == [VIRAMA, "ञ"]:
                r, i = "gy", i + 2
            vowel = "a"
            if i + 1 < len(chars) and chars[i + 1] in SIGNS:
                s = chars[i + 1]
                vowel = SIGNS[s]
                if s == "ा" and not h["aa"]:
                    vowel = "a"
                if s == "ी" and h["ee"]:
                    vowel = "ee"
                if s == "ू" and h["oo"]:
                    vowel = "oo"
                i += 1
                units.append([r, vowel, False])
            elif i + 1 < len(chars) and chars[i + 1] == VIRAMA:
                units.append([r, "", False])
                i += 1
            else:
                units.append([r, "a", True])  # inherent vowel
        elif c in VOWELS:
            v = VOWELS[c]
            if c == "आ" and not h["aa"]:
                v = "a"
            units.append(["", v, False])
        elif c == ANUSVARA:
            nxt = chars[i + 1] if i + 1 < len(chars) else ""
            units.append(["m" if nxt in "पफबभम" else "n", "", False])
        elif c == CANDRA:
            if h["candra"]:
                units.append(["n", "", False])
        elif c == VISARGA:
            units.append(["h", "", False])
        else:
            return None
        i += 1
    # Drop the unpronounced short a: at the end after a single consonant, and in the
    # middle where a vowel comes before it and a consonant with its own vowel after it.
    if h["drop"]:
        n = len(units)
        for k in range(n):
            if not units[k][2]:
                continue
            last = k == n - 1
            joined = k > 0 and units[k - 1][1] == ""
            if last and not joined and n > 1:
                units[k][1] = ""
            elif 0 < k < n - 2 and units[k - 1][1] and units[k + 1][0] and units[k + 1][1] and not units[k + 1][2]:
                units[k][1] = ""
    return "".join(r + v for r, v, _ in units) or None


def test_words():
    words = set()
    clean = lambda w: unicodedata.normalize("NFC", w).replace("‌", "").replace("‍", "")
    for path in (ROOT / "evaluation/realtext").glob("sentences*.tsv"):
        for line in path.read_text(encoding="utf8").splitlines():
            if line and not line.startswith("#"):
                for w in re.findall(r"[ऀ-ॿ]+", line.split("\t")[2]):
                    words.add(clean(w))
    bench = ROOT / "evaluation/nepalipi/large-comparison-2.4.8-v2.json"
    if bench.exists():
        for suite in json.loads(bench.read_text())["suites"]:
            for case in suite["cases"]:
                words.update(clean(w) for w in case["references"])
    return words


def main():
    rng = random.Random(20261205)
    excluded = test_words()
    rows = []
    for line in (ROOT / "engine/data/trusted-words.tsv").read_text(encoding="utf8").splitlines():
        if line.startswith("#"):
            continue
        word, count = line.split("\t")
        if word not in excluded and len(word) > 1:
            rows.append((word, int(count)))
    words = [w for w, _ in rows]
    weights = [c for _, c in rows]
    seen = set()
    out = []
    while len(out) < 4000:
        word = rng.choices(words, weights)[0]
        roman = romanize(word, habits(rng))
        if roman and len(roman) > 1 and (roman, word) not in seen:
            seen.add((roman, word))
            out.append((roman, word))
    counts = dict(rows)
    print(f"# {len(excluded)} test-set words excluded; seed 20261205", file=sys.stderr)
    for roman, word in out:
        print(f"{roman}\t{word}\t{counts[word]}")


if __name__ == "__main__":
    main()
