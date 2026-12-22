#!/usr/bin/env python3
"""Build the phone keyboards' next-letter tables.

The keyboards use them to settle taps that land near the edge between two letter keys: the
letter that more often comes next in what people type wins the edge. Each is a letter-trigram
table over a-z, with the start of a word as its own context symbol.

Two tables:
- nepali, for Nepali + EN and All Nepali: Roman spellings of the 109,000 most used Nepali words
  (data/compiled intentional variants, joined with engine/data/trusted-words.tsv counts from
  Nepali Wikipedia; each word's count is shared among its Roman spellings), mixed with 15%
  common English words (engine/data/english-common-words.txt).
- english, for English mode: the same common English words only, each weighted by the square
  root of its Google Books count (engine/data/english-suggestions.tsv).
Both leave out every fifth common English word, so the tap simulation can test English it has
not seen.

Outputs: platforms/ios/NepTypeKeyboard/KeyLetterModel.swift (both tables in base64) and, with
the same bytes, platforms/android/app/src/main/res/raw/key_letter_model.bin (nepali) and
key_letter_model_english.bin. Each table is 27 x 27 x 26 bytes; each byte is
-log2(P(letter | two letters before)) * 16, capped at 255.
"""
import base64, gzip, math, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "platforms/ios/NepTypeKeyboard/KeyLetterModel.swift"
ANDROID = ROOT / "platforms/android/app/src/main/res/raw"
ENGLISH_SHARE = 0.15   # share of all letters that comes from English words
SCALE = 16
UNSCORED = 20          # english-suggestions.tsv's score for a word Google Books does not count


def comment_free(path):
    for line in path.open(encoding="utf8"):
        if line.strip() and not line.startswith("#"):
            yield line.rstrip("\n")


def english_words(held_out):
    words = [w.strip().lower() for w in comment_free(ROOT / "engine/data/english-common-words.txt")]
    words = [w for w in words if w.isascii() and w.isalpha()]
    return [w for i, w in enumerate(words) if (i % 5 == 0) == held_out]


def english_weights():
    """Square root of each word's Google Books count; the file's scores are 10 * log10(count)."""
    scores = {}
    for line in comment_free(ROOT / "engine/data/english-suggestions.tsv"):
        word, score = line.split("\t")[:2]
        scores[word] = int(score)
    return {w: 10 ** (scores.get(w, UNSCORED) / 20) for w in english_words(held_out=False)}


def nepali_weights():
    counts = {}
    for line in comment_free(ROOT / "engine/data/trusted-words.tsv"):
        word, count = line.split("\t")[:2]
        counts[word] = int(count)
    spellings = defaultdict(list)
    with gzip.open(ROOT / "data/compiled/roman-nepali-intentional.tsv.gz", "rt", encoding="utf8") as rows:
        for line in rows:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 2 or parts[1] not in counts:
                continue
            roman = parts[0].lower()
            if roman.isascii() and roman.isalpha():
                spellings[parts[1]].append(roman)
    weights = defaultdict(float)
    for nepali, romans in spellings.items():
        for roman in set(romans):
            weights[roman] += counts[nepali] / len(set(romans))
    return weights


def code(ch):
    return ord(ch) - 96  # a=1 ... z=26, 0 = start of word


def add(table, word, weight):
    a = b = 0
    for ch in word:
        c = code(ch)
        table[0][c] += weight
        table[1][b][c] += weight
        table[2][a][b][c] += weight
        a, b = b, c


def empty():
    return [[0.0] * 27, [[0.0] * 27 for _ in range(27)], [[[0.0] * 27 for _ in range(27)] for _ in range(27)]]


def encode(tables):
    """tables: (primary, secondary, scale) counts; the secondary is added times scale."""
    first, second, scale = tables
    out = bytearray()
    for a in range(27):
        for b in range(27):
            tri = [first[2][a][b][c] + second[2][a][b][c] * scale for c in range(1, 27)]
            bi = [first[1][b][c] + second[1][b][c] * scale for c in range(1, 27)]
            uni = [first[0][c] + second[0][c] * scale for c in range(1, 27)]
            ts, bs, us = sum(tri), sum(bi), sum(uni)
            for c in range(26):
                p = 0.1 * (uni[c] + 1) / (us + 26) + 0.3 * (bi[c] + 1) / (bs + 26)
                p += 0.6 * ((tri[c] + 1) / (ts + 26) if ts else (bi[c] + 1) / (bs + 26))
                out.append(min(255, round(-math.log2(p) * SCALE)))
    return bytes(out)


def swift_block(table):
    data = base64.b64encode(table).decode()
    return "\n".join(data[i:i + 100] for i in range(0, len(data), 100))


def main():
    if not (ROOT / "data/compiled/roman-nepali-intentional.tsv.gz").exists():
        sys.exit("data/compiled/roman-nepali-intentional.tsv.gz is missing (private dictionary export)")
    nepali, english, common = empty(), empty(), empty()
    for roman, weight in nepali_weights().items():
        add(nepali, roman, weight)
    for word in english_words(held_out=False):
        add(english, word, 1.0)
    for word, weight in english_weights().items():
        add(common, word, weight)
    n_total, e_total = sum(nepali[0]), sum(english[0])
    scale_e = ENGLISH_SHARE / (1 - ENGLISH_SHARE) * n_total / e_total
    nepali_table = encode((nepali, english, scale_e))
    english_table = encode((common, empty(), 0))
    (ANDROID / "key_letter_model.bin").write_bytes(nepali_table)
    (ANDROID / "key_letter_model_english.bin").write_bytes(english_table)
    OUT.write_text(f'''// Generated by scripts/build-key-model.py. Do not edit.
import Foundation

/// How likely each letter is after the two letters before it, for settling taps between letter keys.
struct KeyLetterModel {{
    /// -log2(probability) * {SCALE} for [before-before][before][letter]; 0 before means the start of a word.
    let costs: [UInt8]

    /// Roman Nepali with some English, for Nepali + EN and All Nepali.
    static let nepali = KeyLetterModel(costs: Array(Data(base64Encoded: """
{swift_block(nepali_table)}
""", options: .ignoreUnknownCharacters)!))

    /// English words only, weighted by how often they are used, for English mode.
    static let english = KeyLetterModel(costs: Array(Data(base64Encoded: """
{swift_block(english_table)}
""", options: .ignoreUnknownCharacters)!))

    /// Cost in bits of typing `letter` (a-z) after `context` (the word so far). Unknown letters cost nothing.
    func bits(_ letter: Character, after context: Substring) -> Double {{
        guard let c = Self.index(letter) else {{ return 0 }}
        var a = 0, b = 0
        for ch in context.suffix(2) {{ a = b; b = Self.index(ch).map {{ $0 + 1 }} ?? 0 }}
        return Double(costs[(a * 27 + b) * 26 + c]) / {SCALE}
    }}

    private static func index(_ ch: Character) -> Int? {{
        guard let v = ch.lowercased().unicodeScalars.first?.value, v >= 97, v <= 122, ch.isASCII else {{ return nil }}
        return Int(v) - 97
    }}
}}
''', encoding="utf8")
    print(f"Wrote {OUT.relative_to(ROOT)} and {ANDROID.relative_to(ROOT)}/key_letter_model*.bin "
          f"({len(nepali_table)} entries each)")


if __name__ == "__main__":
    main()
