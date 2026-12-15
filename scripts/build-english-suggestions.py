#!/usr/bin/env python3
"""Build engine/data/english-suggestions.tsv: the words English mode suggests, with how common each is.

The words are the common English list (engine/data/english-common-words.txt, from SCOWL), the
hand-written everyday list (english-everyday-words.txt) and the short hand-written lists below.
How common a word is comes from Google Books Ngram counts as published by the gwordlist project
(https://github.com/hackerb9/gwordlist), which releases them under Creative Commons Attribution
3.0 like Google's own data:

    curl -LO https://raw.githubusercontent.com/hackerb9/gwordlist/5e9902468ab09802474884c3df00d77463e5cb24/frequency-alpha-alldicts.txt
    python3 scripts/build-english-suggestions.py frequency-alpha-alldicts.txt

Books hardly use chat words (hi, hello, ok) or contractions (Google splits don't into do n't), so
those get the scores written here. Each line is `word<TAB>score`, where score is ten times the
base-10 logarithm of the word's count. Lines are sorted by the word's letters in lower case
without apostrophes, which is how the engine looks them up (dont finds don't).
"""
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHA256 = "4ba1c1e1fe8eb29eed128bb906bb6ee11ed40c19233321b6ad75cbd7139702d6"
REVISION = "5e9902468ab09802474884c3df00d77463e5cb24"

# A word Google Books does not count is still a real word from the lists: it gets this score.
FLOOR = 20
# Everyday words people mix into chat (apps, brands, technology) are at least this common.
EVERYDAY = 62
# The chat words in data/sources/english-common-v1.json (hi, hello, ok, thanks) are at least this common.
CHAT = 80

# Contractions, written as people mean them; dont, im and youre find them. Scores are set by hand
# against words of similar use, because Google Books splits contractions apart.
CONTRACTIONS = {
    "I'm": 86, "don't": 86, "it's": 85, "that's": 82, "can't": 82, "I'll": 80, "didn't": 80,
    "you're": 80, "let's": 79, "doesn't": 78, "I've": 78, "there's": 77, "what's": 77, "isn't": 76,
    "won't": 76, "he's": 76, "she's": 75, "they're": 77, "we're": 77, "wasn't": 75, "I'd": 75,
    "aren't": 74, "couldn't": 74, "wouldn't": 74, "haven't": 74, "we'll": 73, "you'll": 73,
    "shouldn't": 72, "you've": 72, "we've": 72, "who's": 72, "they'll": 71, "hasn't": 70,
    "weren't": 70, "they've": 70, "where's": 70, "how's": 70, "you'd": 70, "he'll": 68, "she'll": 67,
    "it'll": 68, "here's": 70, "ain't": 62, "y'all": 60, "hadn't": 66, "mustn't": 55, "needn't": 55,
}
# Proper names and words always written with a capital: days, months, languages and places
# people in Nepal write about in English. The month May and the word may are both kept.
CAPITALISED = [
    "I", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "January",
    "February", "March", "April", "May", "June", "July", "August", "September", "October",
    "November", "December", "English", "Nepal", "Nepali", "Kathmandu", "Pokhara", "Lalitpur",
    "Bhaktapur", "Chitwan", "Everest", "Himalaya", "Himalayas", "America", "American", "Australia",
    "Canada", "Japan", "Korea", "Dubai", "Qatar", "London", "Christmas", "Dashain", "Tihar",
    "Facebook", "Google", "Instagram", "WhatsApp", "YouTube", "iPhone", "iPad", "Viber", "Gmail",
    "TikTok", "Messenger", "ChatGPT", "Android", "Netflix", "Zoom", "Twitter", "LinkedIn", "Spotify",
    "Wi-Fi", "OK",
]
# Chat shorthand and the word each stands for. Only these exact letters suggest the word.
SHORTHAND = {
    "u": "you", "ur": "your", "r": "are", "yu": "you", "pls": "please", "plz": "please", "thx": "thanks",
    "thnx": "thanks", "tnx": "thanks", "tmr": "tomorrow", "tmrw": "tomorrow", "msg": "message",
    "bcz": "because", "bcoz": "because", "coz": "because", "cuz": "because", "abt": "about",
    "gud": "good", "wud": "would", "shud": "should", "cud": "could", "nd": "and", "frm": "from",
    "wat": "what", "wht": "what", "dat": "that", "dis": "this", "hw": "how", "wen": "when",
    "wer": "where", "bday": "birthday", "pic": "picture", "pics": "pictures", "ppl": "people",
    "bro": "brother", "sis": "sister", "ofc": "of course", "nvm": "never mind", "idk": "I don't know",
}
# Letters and abbreviations from the common list that are not words to suggest.
NOT_SUGGESTED = {"m", "cs", "ms", "em", "mu"}
# Proper forms that come with a score of their own, as they are not counted under the capitalised word.
PROPER_SCORES = {"I": 99, "OK": 0, "Wi-Fi": 0}


def score(count):
    return round(10 * math.log10(count)) if count > 0 else 0


def key(word):
    return "".join(c for c in word.lower() if c.isalpha())


def words(path):
    return [w for w in (ROOT / path).read_text(encoding="utf8").split("\n") if w and not w.startswith("#")]


def main():
    source = Path(sys.argv[1])
    data = source.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if digest != SHA256:
        sys.exit(f"{source} is not the pinned gwordlist file (sha256 {digest}, expected {SHA256})")
    counts = {}
    for line in data.decode("utf8").splitlines()[1:]:
        parts = line.split()
        counts[parts[1]] = int(parts[2].replace(",", ""))

    common = set(words("engine/data/english-common-words.txt"))
    everyday = set(words("engine/data/english-everyday-words.txt"))
    chat = set(json.loads((ROOT / "data/sources/english-common-v1.json").read_text()))
    scores = {}
    for word in (common | everyday | chat) - NOT_SUGGESTED:
        value = max(score(counts.get(word, 0)), FLOOR)
        if word in everyday:
            value = max(value, EVERYDAY)
        if word in chat:
            value = max(value, CHAT)
        scores[word] = value
    for word in CAPITALISED:
        lower = word.lower()
        own = PROPER_SCORES.get(word, score(counts.get(word, 0)))
        # A brand or OK written the proper way takes the place of the lower-case word.
        if lower in scores and lower not in common:
            own = max(own, scores.pop(lower))
        elif key(word) in scores and key(word) not in common:
            own = max(own, scores.pop(key(word)))
        scores[word] = max(own, FLOOR)
    for word, value in CONTRACTIONS.items():
        scores[word] = value

    lines = [f"# English mode suggestions: {len(scores)} words with ten times the log10 of their Google Books "
             f"count (gwordlist {REVISION}, frequency-alpha-alldicts.txt, sha256 {digest}, CC BY 3.0; "
             "see data/sources/GWORDLIST-ATTRIBUTION.txt). Built by scripts/build-english-suggestions.py."]
    rows = [(key(w), w, s, "") for w, s in scores.items()]
    for short, word in SHORTHAND.items():
        rows.append((short, word, scores.get(word, CHAT), f"\t{short}"))
    lines += [f"{w}\t{s}{extra}" for _, w, s, extra in sorted(rows)]
    out = ROOT / "engine/data/english-suggestions.tsv"
    out.write_text("\n".join(lines) + "\n", encoding="utf8")
    (ROOT / "data/sources/GWORDLIST-ATTRIBUTION.txt").write_text(
        "engine/data/english-suggestions.tsv takes how common each English word is from the Google\n"
        "Books Ngram Viewer counts (version 3, 2020) as published by gwordlist:\n"
        f"https://github.com/hackerb9/gwordlist/blob/{REVISION}/frequency-alpha-alldicts.txt\n"
        "Google Books Ngram data and gwordlist's data are licensed under Creative Commons Attribution\n"
        "3.0 Unported (CC BY 3.0): https://creativecommons.org/licenses/by/3.0/\n"
        "Changes: NepType keeps only the counts of words in its own English lists, turns each into a\n"
        "rounded score (ten times its base-10 logarithm) and sets scores by hand for chat words,\n"
        "contractions and words the books do not count. Neither Google nor gwordlist endorses NepType.\n",
        encoding="utf8")
    print(f"{len(scores)} words -> {out}")


if __name__ == "__main__":
    main()
