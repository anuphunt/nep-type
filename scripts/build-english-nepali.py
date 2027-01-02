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
trusted list. Everyday words reviewed by hand (data/sources/english-nepali-reviewed.tsv)
take precedence. Nothing here reads either test set or the Nepalipi benchmark.

CMUdict writes the reduced vowel of -ology as आ (आइडिआलजी, बाइआलजी). Nepali writes
ओलोजी, and यो where the English letters before -ology end in i or e (आइडियोलोजी,
बायोलोजी). The same rewrite is applied to -ologies, -ological and -ologically, then
Nepali Wikipedia decides among the rewritten forms when it uses one.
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
    "ER": (["र"], ["अर"]),
    "EY": (["े"], ["ए"]),
    "IH": (["ि", "ी"], ["इ"]),
    "IY": (["ी", "ि"], ["ई", "इ"]),
    "OW": (["ो"], ["ओ"]),
    "OY": (["ोइ", "वाइ"], ["ओइ"]),
    "UH": (["ु"], ["उ"]),
    "UW": (["ु", "ू"], ["उ", "ऊ"]),
}
def joined(a, b):
    """Whether Nepali writes the consonant sounds a, b inside a word as a joined pair:
    न्ट, स्ट, ल्ड, क्ट and a consonant before र or य are; the two halves of a compound are
    not (डेडलाइन, होमवर्क, वेबसाइट)."""
    return (
        b in ("R", "Y")
        or a == "R"
        or (a == "N" and b in ("T", "D", "S", "CH", "JH", "TH", "Z", "SH", "ZH", "F", "V", "K", "G"))
        or (a == "M" and b in ("P", "B", "F"))
        or (a == "NG" and b in ("K", "G"))
        or (a == "S" and b in ("T", "K", "P"))
        or (a == "L" and b not in ("L", "N", "HH", "W"))
        or (a in ("K", "P") and b in ("T", "S", "SH"))
        or (a == "F" and b == "T")
        or (a == "G" and b in ("N", "Z", "M"))
        or (a == "B" and b in ("JH", "S", "Z"))
        or (a == "D" and b == "V")
        or (a in ("P", "B", "K", "G", "F") and b == "L")
        or (a in ("K", "G", "S") and b == "W")
    )


def spellings(phones):
    """Nepali spellings for an ARPAbet pronunciation as (changes from the default, word),
    fewest changes first. Writing a vowel long or short, or a pair of consonants joined
    or apart, is not counted as a change: Nepali text decides those (टिम, not टीम)."""
    sounds = [p.rstrip("012") for p in phones]
    if any(p not in CONSONANTS and p not in VOWELS for p in sounds):
        return []
    vowels = [i for i, p in enumerate(sounds) if p in VOWELS]
    slots = []  # (kind, options, whether a change of this slot is free)
    for i, p in enumerate(sounds):
        if p in CONSONANTS:
            if i and sounds[i - 1] in CONSONANTS:
                inside = vowels and vowels[0] < i < vowels[-1]
                options = ["्"] if not inside else ["्", ""] if joined(sounds[i - 1], p) else ["", "्"]
                slots.append(("H", options, True))
            slots.append(("C", CONSONANTS[p], False))
        else:
            signs, alone = VOWELS[p]
            if p == "IY" and i != len(sounds) - 1:
                # Long only at the end of a word (पार्टी); inside one Nepali writes it short.
                signs, alone = signs[::-1], alone[::-1]
            slots.append(("V", (signs, alone), p in ("IY", "IH", "UW")))
    sizes = [len(o[0]) if k == "V" else len(o) for k, o, _ in slots]
    open_slots = [i for i, n in enumerate(sizes) if n > 1]
    picks = [()]
    picks += [((i, a),) for i in open_slots for a in range(1, sizes[i])]
    picks += [((i, a), (j, b)) for i, j in itertools.combinations(open_slots, 2) for a in range(1, sizes[i]) for b in range(1, sizes[j])]
    results = {}
    for changed in picks[:4096]:
        pick = dict(changed)
        out, pending, after_er = [], False, False
        for at, (kind, options, _) in enumerate(slots):
            choice = pick.get(at, 0)
            if kind == "H":
                out.append(options[choice])
            elif kind == "C":
                if after_er:
                    out.append("्")
                out.append(options[choice])
                pending, after_er = True, False
            elif pending:
                sign = options[0][choice]
                out.append(sign)
                # -er leaves र open so the next consonant joins it.
                after_er = sign == "र"
                pending = after_er
            else:
                out.append(options[1][min(choice, len(options[1]) - 1)])
                pending, after_er = False, False
        word = "".join(out).replace("र््", "र्")
        changes = sum(1 for at, _ in changed if not slots[at][2])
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

# Longest English ending first, with the CMUdict Nepali pieces it produces and the
# Nepali ending those pieces should become.
OLOGY_ENDINGS = [
    ("ologically", [
        ("अलाजिक्ली", "ोलोजिकली"), ("अलाजिकली", "ोलोजिकली"),
        ("लाजिक्ली", "ोलोजिकली"), ("लाजिकली", "ोलोजिकली"),
        ("ाजिक्ली", "ोजिक्ली"),
    ]),
    ("ological", [
        ("अलाजिकल", "ोलोजिकल"), ("लाजिकल", "ोलोजिकल"), ("ाजिकल", "ोजिकल"),
    ]),
    ("ologies", [
        ("आलजिज", "ओलोजीज"), ("ाालजिज", "ोलोजीज"), ("ालजिज", "ोलोजीज"),
        ("आलजीज", "ओलोजीज"), ("ालजीज", "ोलोजीज"),
    ]),
    ("ology", [
        ("आलजी", "ओलोजी"), ("ाालजी", "ोलोजी"), ("ालजी", "ोलोजी"), ("ोलजी", "ोलोजी"),
    ]),
]


def rewrite_ology(english, nepali):
    """Nepali -ology spelling: ओलोजी, with यो after an English i or e (biology, ideology)."""
    for ending, pairs in OLOGY_ENDINGS:
        if not english.endswith(ending):
            continue
        out = nepali
        for src, dst in pairs:
            if src in out:
                out = out.replace(src, dst)
                break
        stem = english[: -len(ending)]
        if stem.endswith(("i", "e", "y")):
            out = out.replace("ाइओ", "ायो").replace("ाइो", "ायो")
            out = out.replace("िओ", "ियो").replace("िो", "ियो")
            out = out.replace("ेओ", "ेयो")
        # zoological: जु + ोलोजिकल is not a Nepali cluster; Nepali writes जुलोजिकल.
        out = out.replace("ुोलो", "ुलो")
        return out
    return None


def apply_nepali_ology(kept, freq):
    """Prefer the Nepali -ology spelling, or a Wikipedia form of it."""
    for english, nepali in list(kept.items()):
        rewritten = rewrite_ology(english, nepali)
        if not rewritten:
            continue
        choices = [rewritten, nepali]
        if "techn" in english:
            choices = [c.replace("टेकन", "टेक्न") for c in choices] + choices
        attested = [c for c in dict.fromkeys(choices) if freq.get(c, 0) >= 5]
        if attested:
            kept[english] = max(attested, key=lambda w: freq[w])
        elif freq.get(nepali, 0) >= 5 and freq.get(rewritten, 0) < freq.get(nepali, 0):
            kept[english] = nepali
        else:
            kept[english] = rewritten


def apply_techn_conjunct(kept, freq):
    """English techn- is टेक्न in Nepali (टेक्निकल already, टेकनालजी was not)."""
    for english, nepali in list(kept.items()):
        if "techn" not in english or "टेकन" not in nepali:
            continue
        joined = nepali.replace("टेकन", "टेक्न")
        if freq.get(joined, 0) >= freq.get(nepali, 0):
            kept[english] = joined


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
            # Fewest changes first; among those the default spelling (short vowels inside
            # a word, as Nepali writes loanwords) when Nepali text uses it, else the most
            # used one.
            seen = None
            if attested_options:
                fewest = min(c for c, _ in attested_options)
                level = [w for c, w in attested_options if c == fewest]
                top = max(level, key=lambda w: freq[w])
                default = options[0][1]
                seen = (fewest, default if default in level else top)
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
    apply_nepali_ology(kept, freq)
    apply_techn_conjunct(kept, freq)
    reviewed = 0
    for line in (ROOT / "data/sources/english-nepali-reviewed.tsv").read_text(encoding="utf8").splitlines():
        if line and not line.startswith("#"):
            english, nepali = line.split("\t")
            kept[english] = nepali
            reviewed += 1
    kept.update(OVERRIDES)
    attested = sum(1 for w in kept.values() if freq.get(w, 0) >= 5)
    out = ROOT / "engine/data/english-nepali.tsv"
    lines = [f"# English words as written in Nepali, from CMUdict pronunciations (see "
             f"scripts/build-english-nepali.py); {len(kept)} words, {attested} attested in the trusted list, {reviewed} reviewed by hand."]
    lines += [f"{w}\t{kept[w]}" for w in sorted(kept)]
    out.write_text("\n".join(lines) + "\n", encoding="utf8")
    print(f"{len(kept)} words ({attested} attested in Nepali Wikipedia) -> {out}")


if __name__ == "__main__":
    main()
