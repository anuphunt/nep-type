#!/usr/bin/env python3
"""Build NepType's trusted Nepali word-frequency list from a Nepali Wikipedia dump.

The old 2.4 million-spelling inventory contains misspellings and lacks common words, so
the engine needs an independent list of words people really write, with how often they
appear. This script counts Devanagari words in the article text of a Nepali Wikipedia
dump and writes the most frequent ones.

    python3 scripts/build-trusted-wordlist.py \\
        --dump build/wordlist/newiki-20261201-pages-articles.xml.bz2 \\
        --out engine/data/trusted-words.tsv

The output has one JSON header line starting with "#", then "word<TAB>count" lines
sorted by UTF-8 bytes.

Source licence: Wikipedia text is CC BY-SA 4.0. The output is a list of word forms with
counts (no sentences), redistributed under the same licence with attribution; see
data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt.

Never feed either test set (evaluation/realtext, evaluation/nepalipi) into this list.
"""

import argparse
import bz2
import collections
import hashlib
import json
from pathlib import Path
import re
import unicodedata
import xml.etree.ElementTree as ET

# Letters, vowel signs, virama and nasal marks; no digits, no danda.
WORD = re.compile(r"[ऀ-ॣॱ-ॿ]+")
REMOVE = [
    re.compile(r"<!--.*?-->", re.S),
    re.compile(r"<ref[^>/]*/>"),
    re.compile(r"<ref[^>]*>.*?</ref>", re.S),
    re.compile(r"<(math|code|pre|syntaxhighlight|gallery|timeline|score)[^>]*>.*?</\1>", re.S | re.I),
    re.compile(r"\{\|.*?\|\}", re.S),  # tables, mostly bot-made statistics
    re.compile(r"\[\[(?:[^\]|]*:)[^\]]*\]\]"),  # files, categories, interlanguage links
    re.compile(r"https?://\S+"),
]
# NepType works only with Nepali. Nepali Wikipedia quotes Hindi songs, films and speeches. These words are Hindi and not
# Nepali; none of them is ever kept. A line with two or more of them and fewer clear
# Nepali words is treated as Hindi and skipped. है is not among them: Nepali uses it as
# a tag particle ("ल है"); nor is रही ("स्थिर रही").
HINDI_ONLY = frozenset(
    "कोई नहीं में भी क्या कुछ मैं तुम लेकिन क्योंकि किया करना होता अपने जाता हूँ हुआ हुई था थी "
    "सकता यह वह और हैं गया रहा".split())
# More Hindi grammar words that Nepali does not have, found in machine-translated articles and film
# titles. They are never kept either, but do not mark a line, so the other counts stay the same.
# Left out because Nepali has them too: तेरा, तेरी, उसका, उसकी, सिर्फ, फिर, बहुत, चाहिए ("चाहिए भन")
# and लेते (Lete, a village in Mustang).
HINDI_NEVER_KEPT = frozenset(
    "मुझे मुझसे मेरे तेरे हमारा हमारी हमारे हमको तुम्हारी तुम्हारे आपको अपना अपनी "
    "उनके उन्होंने इन्होंने उसने उसके उससे इसका इसकी इसमें इसे इसी इनके जिसके जिसमें जिसे किसी किसने "
    "सबसे सभी दूसरा दूसरे दूसरी पहले कभी अभी तभी क्यों नही हजारों "
    "इतना इतने इतनी कितने कितनी जितने ऐसा ऐसे ऐसी जैसा जैसे कैसे कैसी अच्छे "
    "होने होते होती होगा होगी होकर हुए सकते सकती करने करते करता करती करेगा करोगी करो करें किये "
    "कहते कहती कहता रहता रहती जाते जाएगा आते देता देते देती लेता लेती लेकर चाहता चाहते "
    "लगता लगते मिलता मिलते सुनो देखो कौन जिनके चलता पडता रखते समझते "
    "जाएगी जायेगी जायेंगे आएगा आएगी बनेगा बनेगी मिलेगी रहेगा".split())
# Hindi uses these constantly, but Nepali has them too (सरोकारवाला, घरवाली, चिया वाला):
# they help mark a Hindi line and are kept as words in every other line.
SHARED_WITH_HINDI = frozenset("वाला वाली वाले".split())
# Other Devanagari languages quoted in Nepali Wikipedia: Maithili, Bhojpuri and Marathi
# words that are not Nepali (never kept), and Sanskrit words that only mark a line.
OTHER_ONLY = frozenset(
    "अछि छैक छथि अपन हमर तोहर आओर सभकेँ रहल बाटे बाड़े हमनी तोहार गइल कइले "
    "आहे आणि आहेत नाही मध्ये झाला केला".split())
SANSKRIT_MARKERS = frozenset("इति च एव तस्य यः सः नमः भवति स्मृतम् तत् अहम् त्वम्".split())
NEVER_KEPT = HINDI_ONLY | HINDI_NEVER_KEPT | OTHER_ONLY
HINDI_MARKERS = HINDI_ONLY | SHARED_WITH_HINDI | OTHER_ONLY | SANSKRIT_MARKERS | {"है", "सभ"}
NEPALI_MARKERS = frozenset(
    "छ छन् छु छौ छैन थियो थिए हो हुन् हुन्छ मा को का ले लाई पनि र भएको गरेको यो त्यो उनी".split())
LINK = re.compile(r"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]")
TAG = re.compile(r"<[^>]+>")


def strip_templates(text):
    """Remove {{...}} blocks, nested ones included."""
    out, depth, i = [], 0, 0
    while i < len(text):
        if text.startswith("{{", i):
            depth += 1
            i += 2
        elif text.startswith("}}", i) and depth:
            depth -= 1
            i += 2
        else:
            if not depth:
                out.append(text[i])
            i += 1
    return "".join(out)


def clean(text):
    text = strip_templates(text)
    for pattern in REMOVE:
        text = pattern.sub(" ", text)
    text = LINK.sub(r"\1", text)
    return TAG.sub(" ", text)


def normalize(word):
    # NFC, no joiners, no nukta-only differences kept apart from the plain letter.
    word = unicodedata.normalize("NFC", word).replace("‌", "").replace("‍", "")
    return word


def pages(path):
    with bz2.open(path, "rb") as stream:
        for _, element in ET.iterparse(stream, events=("end",)):
            if element.tag.endswith("}page"):
                ns = element.find("{*}ns")
                redirect = element.find("{*}redirect")
                text = element.find("{*}revision/{*}text")
                if ns is not None and ns.text == "0" and redirect is None and text is not None and text.text:
                    yield text.text
                element.clear()


def valid(word):
    if len(word) < 1 or not ("अ" <= word[0] <= "ह" or word[0] in "ॠॡ"):
        return False  # must start with an independent vowel or a consonant
    if re.search(r"[ा-्ंँ]{3,}", word):
        return False
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dump", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--limit", type=int, default=150000, help="most frequent words to keep")
    parser.add_argument("--min-count", type=int, default=3)
    parser.add_argument("--bigrams", type=Path, help="also write word-pair counts for analysis (not shipped)")
    args = parser.parse_args()

    counts = collections.Counter()
    pairs = collections.Counter()
    articles = 0
    hindi_lines = 0
    for text in pages(args.dump):
        articles += 1
        for line in clean(text).split("\n"):
            tokens = [normalize(w) for w in WORD.findall(line)]
            hindi = sum(w in HINDI_MARKERS for w in tokens) + 2 * line.count("॥")
            if hindi >= 2 and hindi > sum(w in NEPALI_MARKERS for w in tokens):
                hindi_lines += 1
                continue
            # Sentence pieces: split at danda and other punctuation so pairs stay inside a clause.
            for piece in re.split(r"[।॥.,;:!?()\[\]\"'|=*#]", line):
                words = [normalize(w) for w in WORD.findall(piece)]
                words = [w for w in words if valid(w) and w not in NEVER_KEPT]
                counts.update(words)
                if args.bigrams:
                    pairs.update(zip(words, words[1:]))
    kept = [(w, c) for w, c in counts.most_common() if c >= args.min_count][: args.limit]
    # Sorted by UTF-8 bytes so the engine can binary-search the embedded file.
    kept.sort(key=lambda row: row[0].encode("utf8"))
    header = {
        "source": args.dump.name,
        "sha1": hashlib.sha1(args.dump.read_bytes()).hexdigest(),
        "articles": articles,
        "tokens": sum(counts.values()),
        "distinct": len(counts),
        "kept": len(kept),
        "minCount": args.min_count,
        "otherLanguageLinesSkipped": hindi_lines,
        "licence": "CC BY-SA 4.0 (Nepali Wikipedia contributors)",
    }
    with args.out.open("w", encoding="utf8") as out:
        out.write("# " + json.dumps(header, ensure_ascii=False) + "\n")
        for word, count in kept:
            out.write(f"{word}\t{count}\n")
    # The engine never suggests these words, whichever dictionary they come from.
    blocked = args.out.parent / "non-nepali-words.txt"
    blocked.write_text("# Hindi, Maithili, Bhojpuri and Marathi words that are not Nepali; NepType never "
                       "suggests them. Written by scripts/build-trusted-wordlist.py.\n"
                       + "\n".join(sorted(NEVER_KEPT, key=lambda w: w.encode("utf8"))) + "\n",
                       encoding="utf8")
    if args.bigrams:
        with args.bigrams.open("w", encoding="utf8") as out:
            for (a, b), c in pairs.most_common():
                if c < 3:
                    break
                out.write(f"{a} {b}\t{c}\n")
    print(json.dumps(header, ensure_ascii=False))


if __name__ == "__main__":
    main()
