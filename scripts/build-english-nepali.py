#!/usr/bin/env python3
"""Build engine/data/english-nepali.tsv: how English words are written in Nepali.

In All Nepali mode an English word must be written in Nepali letters. Spelling it letter
by letter gives स्चूल for "school"; Nepali writes स्कुल. This script spells each word from
its pronunciation in CMUdict (data/sources/cmudict.dict) using the conventions Nepali uses
for English loanwords (t and d as ट and ड, the vowel of "cat" as ्या, -er as र), tries a
few variants of the uncertain sounds, and keeps the variant that Nepali Wikipedia actually
uses (engine/data/trusted-words.tsv) when one appears there.

    python3 scripts/build-english-nepali.py

Kept: every common English word (engine/data/english-common-words.txt) with a
pronunciation, and any other CMUdict word whose spelling is attested 5+ times in the
trusted list. Nothing here reads either test set or the Nepalipi benchmark.
"""
import itertools
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

CONSONANTS = {
    "B": ["ब"], "CH": ["च"], "D": ["ड"], "DH": ["द"], "F": ["फ"], "G": ["ग"], "HH": ["ह"],
    "JH": ["ज"], "K": ["क"], "L": ["ल"], "M": ["म"], "N": ["न"], "NG": ["ङ"], "P": ["प"],
    "R": ["र"], "S": ["स"], "SH": ["श", "स"], "T": ["ट"], "TH": ["थ"], "V": ["भ"],
    "W": ["व"], "Y": ["य"], "Z": ["ज"], "ZH": ["ज"],
}
# Vowel sign after a consonant, independent vowel at the start or after a vowel. "" is
# the inherent vowel. The first option is the default.
VOWELS = {
    "AA": (["ा", ""], ["आ", "अ"]),
    "AE": (["्या", "ा", "े"], ["ए", "आ"]),
    "AH": (["", "ा", "ु"], ["अ", "आ"]),
    "AO": (["ो", "", "ा"], ["अ", "ओ"]),
    "AW": (["ाउ"], ["आउ"]),
    "AY": (["ाइ"], ["आइ"]),
    "EH": (["े"], ["ए"]),
    "ER": (["र", "र्"], ["अर"]),
    "EY": (["े"], ["ए"]),
    "IH": (["ि", "ी"], ["इ"]),
    "IY": (["ी", "ि"], ["ई", "इ"]),
    "OW": (["ो"], ["ओ"]),
    "OY": (["ोइ", "वाइ"], ["ओइ"]),
    "UH": (["ु"], ["उ"]),
    "UW": (["ु", "ू"], ["उ", "ऊ"]),
}
MAX_VARIANTS = 64


def spellings(phones):
    """Nepali spellings for an ARPAbet pronunciation as (changes from the default, word),
    fewest changes first."""
    slots = []  # (kind, options)
    for p in phones:
        base = p.rstrip("012")
        if base in CONSONANTS:
            slots.append(("C", CONSONANTS[base]))
        elif base in VOWELS:
            slots.append(("V", VOWELS[base]))
        else:
            return []
    choices = [range(len(o if k == "C" else o[0])) for k, o in slots]
    results = {}
    for combo in itertools.islice(itertools.product(*choices), 4096):
        changes = sum(1 for c in combo if c)
        if changes > 2:
            continue
        out, pending = [], False
        for (kind, options), pick in zip(slots, combo):
            if kind == "C":
                if pending:
                    out.append("्")
                out.append(options[pick])
                pending = True
            elif pending:
                sign = options[0][pick]
                out.append(sign)
                # A vowel closes the consonant; -er leaves र open so the next one joins it.
                pending = sign == "र"
            else:
                out.append(options[1][min(pick, len(options[1]) - 1)])
                pending = False
        word = "".join(out)
        if word not in results or changes < results[word]:
            results[word] = changes
    return sorted(((c, w) for w, c in results.items()), key=lambda x: x[0])


# Reviewed spellings for everyday chat loanwords where the CMUdict reading is not how
# Nepali writes the word (papa -> पाप, mobile -> मोबल). Applied after generation. See #23.
OVERRIDES = {
    "birthday": "बर्थडे",
    "call": "कल",
    "college": "कलेज",
    "cousin": "कजिन",
    "homework": "होमवर्क",
    "message": "म्यासेज",
    "mobile": "मोबाइल",
    "mummy": "मम्मी",
    "papa": "पापा",
    "password": "पासवर्ड",
    "result": "रिजल्ट",
    "sorry": "सरी",
    "update": "अपडेट",
    "video": "भिडियो",
}


def main():
    freq = {}
    for line in (ROOT / "engine/data/trusted-words.tsv").read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            w, c = line.split("\t")
            freq[w] = int(c)
    common = {l for l in (ROOT / "engine/data/english-common-words.txt").read_text().splitlines()
              if l and not l.startswith("#")}
    pronunciations = {}
    for line in (ROOT / "data/sources/cmudict.dict").read_text(encoding="latin-1").splitlines():
        if not line or line.startswith(";;;"):
            continue
        word, *phones = line.split()
        word = word.split("(")[0].lower()
        if word.isalpha() and word.isascii():
            pronunciations.setdefault(word, []).append(phones)
    kept = {}
    attested = 0
    for word, prons in pronunciations.items():
        if len(word) < 2:
            continue
        best = None  # (attested, changes, word)
        for phones in prons:
            options = spellings(phones)
            if not options:
                continue
            attested_options = [(c, w) for c, w in options if freq.get(w, 0) >= 5]
            seen = min(attested_options, key=lambda cw: (cw[0], -freq[cw[1]])) if attested_options else None
            candidate = (1, -seen[0], seen[1]) if seen else (0, 0, options[0][1])
            if best is None or candidate > best:
                best = candidate
        if best is None:
            continue
        if best[0]:
            attested += 1
            kept[word] = best[2]
        elif word in common:
            kept[word] = best[2]
    kept.update(OVERRIDES)
    out = ROOT / "engine/data/english-nepali.tsv"
    lines = [f"# English words as written in Nepali, from CMUdict pronunciations (see "
             f"scripts/build-english-nepali.py); {len(kept)} words, {attested} attested in the trusted list."]
    lines += [f"{w}\t{kept[w]}" for w in sorted(kept)]
    out.write_text("\n".join(lines) + "\n", encoding="utf8")
    print(f"{len(kept)} words ({attested} attested in Nepali Wikipedia) -> {out}")


if __name__ == "__main__":
    main()
