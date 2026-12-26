"""How a transcript is scored against its reference. No files, no library: text in, counts out."""
import re
import unicodedata

INVISIBLE = "\u200b\u200c\u200d\ufeff"
LATIN, DEVANAGARI, OTHER = "latin", "devanagari", "other"
# Fewer speakers than this, and a set says nothing about people in general.
SPEAKERS_NEEDED = 5
MARK_PERCENT = 70


def words(text):
    """The words of a text: NFC, no punctuation or invisible characters, lower case."""
    text = unicodedata.normalize("NFC", text)
    kept = (" " if unicodedata.category(c)[0] in "PS" else "" if c in INVISIBLE else c for c in text)
    return "".join(kept).lower().split()


def word_errors(reference, output):
    """Substituted, missing and extra words between two lists."""
    row = list(range(len(output) + 1))
    for i, expected in enumerate(reference, 1):
        next_row = [i]
        for j, got in enumerate(output, 1):
            next_row.append(min(row[j] + 1, next_row[-1] + 1, row[j - 1] + (expected != got)))
        row = next_row
    return row[-1]


def has_numeral(text):
    return any(c.isdigit() for c in text)


def script(c):
    if c.isascii() and c.isalpha() or "LATIN" in unicodedata.name(c, ""):
        return LATIN
    return DEVANAGARI if "\u0900" <= c <= "\u097f" and not c.isdigit() else OTHER


def pieces(text):
    """(script, text) of each word, split where the script changes too: phoneको is phone + को.
    A hyphen or apostrophe between Latin letters is part of the word and is left out."""
    text = unicodedata.normalize("NFC", text)
    text = re.sub(r"(?<=[A-Za-z])[-'\u2010\u2011\u2019](?=[A-Za-z])", "", text)
    result = []
    for word in words(text):
        start = 0
        for end in range(1, len(word) + 1):
            if end == len(word) or script(word[end]) != script(word[start]):
                result.append((script(word[start]), word[start:end]))
                start = end
    return result


def align(reference, output, accepted):
    """[(reference piece or None, [output pieces])] with the fewest differences. An English word
    may be several Latin pieces of the output (e mail)."""
    def same(piece, parts):
        joined = "".join(text for _, text in parts)
        return piece[1] == joined or piece[0] == LATIN and joined in accepted.get(piece[1], ())

    n, m = len(reference), len(output)
    best = [[None] * (m + 1) for _ in range(n + 1)]
    best[0][0] = (0, 0, 0)
    for i in range(n + 1):
        for j in range(m + 1):
            options = []
            if i and j:
                # Of equally good places, one with a word of the same kind is likelier.
                kind = reference[i - 1][0] != output[j - 1][0]
                cost = best[i - 1][j - 1][0]
                options.append((cost if same(reference[i - 1], output[j - 1:j]) else cost + 1 + 0.1 * kind, 1, 1))
                if reference[i - 1][0] == LATIN:
                    for size in range(2, min(j, 4) + 1):
                        parts = output[j - size:j]
                        if all(part[0] == LATIN for part in parts) and same(reference[i - 1], parts):
                            options.append((best[i - 1][j - size][0], 1, size))
            if i:
                options.append((best[i - 1][j][0] + 1, 1, 0))
            if j:
                options.append((best[i][j - 1][0] + 1, 0, 1))
            if options:
                best[i][j] = min(options, key=lambda option: option[0])
    pairs, i, j = [], n, m
    while i or j:
        _, di, dj = best[i][j]
        pairs.append((reference[i - 1] if di else None, output[j - dj:j]))
        i, j = i - di, j - dj
    return pairs[::-1]


def english(reference, output, accepted=None):
    """What became of the reference's English words, and Latin words nobody said."""
    # Accepted spellings are compared in the form the pieces have.
    form = lambda text: "".join(piece for _, piece in pieces(text))
    accepted = {form(word): {form(other) for other in others} for word, others in (accepted or {}).items()}
    result = {"words": 0, "latin": 0, "devanagari": 0, "wrong": 0, "misses": [], "false_english": []}
    for expected, got in align(pieces(reference), pieces(output), accepted):
        text = "".join(piece for _, piece in got)
        if expected and expected[0] == LATIN:
            result["words"] += 1
            if text and (text == expected[1] or text in accepted.get(expected[1], ())):
                result["latin"] += 1
            else:
                kind = "devanagari" if got and got[0][0] == DEVANAGARI else "wrong"
                result[kind] += 1
                result["misses"].append([expected[1], text])
        else:
            result["false_english"] += [piece for kind, piece in got if kind == LATIN]
    return result


def total(clips):
    """Scores of a set. clips: dicts with id, reference, output, and for mixed speech accepted."""
    errors = {clip["id"]: word_errors(words(clip["reference"]), words(clip["output"])) for clip in clips}
    plain = [clip for clip in clips if not has_numeral(clip["reference"])]
    rate = lambda some: round(100 * sum(errors[c["id"]] for c in some) / max(1, sum(len(words(c["reference"])) for c in some)), 2)
    return {
        "clips": len(clips),
        "words": sum(len(words(clip["reference"])) for clip in clips),
        "wer": rate(clips),
        "wer_without_numerals": rate(plain),
        "errors": errors,
    }


def total_english(clips, key="output"):
    scores = {clip["id"]: english(clip["reference"], clip[key], clip.get("accepted")) for clip in clips}
    result = {name: sum(score[name] for score in scores.values()) for name in ("words", "latin", "devanagari", "wrong")}
    result["false_english"] = sum(len(score["false_english"]) for score in scores.values())
    return result, scores


def release_mark(sets, fixtures_pass, baseline_pass):
    """(met, reasons). sets: {name: None if not measured, or {speakers, words, latin}}."""
    reasons = []
    for name in ("read", "held_out"):
        score = sets.get(name)
        if not score:
            reasons.append(f"the {name.replace('_', '-')} set was not measured")
        elif score["speakers"] < SPEAKERS_NEEDED:
            reasons.append(f"the {name.replace('_', '-')} set has {score['speakers']} of at least {SPEAKERS_NEEDED} speakers, so it counts as not measured")
        elif 100 * score["latin"] < MARK_PERCENT * score["words"]:
            reasons.append(f"the {name.replace('_', '-')} set has {score['latin']} of {score['words']} English words right, less than {MARK_PERCENT}%")
    if not fixtures_pass:
        reasons.append("a silence or noise fixture gave text")
    if not baseline_pass:
        reasons.append("a score is worse than the baseline allows")
    return not reasons, reasons


def compare(before, now, tolerance=1.0):
    """Problems of `now` against the baseline `before`, each a sentence."""
    problems = []
    if now["fleurs"]["wer"] > round(before["fleurs"]["wer"] + tolerance, 2):
        problems.append(f"word error rate rose from {before['fleurs']['wer']}% to {now['fleurs']['wer']}%")
    for name in ("read", "held_out"):
        old, new = before.get(name), now.get(name)
        if old and new and new["latin"] < old["latin"]:
            problems.append(f"the {name.replace('_', '-')} set has {new['latin']} English words in Latin letters, {old['latin']} before")
    return problems
