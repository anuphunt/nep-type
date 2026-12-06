"""Propose corrections to reviewed dictionary entries whose first spelling is a clear
misspelling, using the trusted word list as evidence (step 3 of the plan).

    (cd engine && cargo run --release --example calibration_pool -- 1) > build/wordlist/lexicon-pools.jsonl
    python3 evaluation/wordlist/audit_corrections.py build/wordlist/lexicon-pools.jsonl [--apply]

Three rules, each conservative:
  visarga  The first spelling ends in ः, the Roman key does not end in h (so nobody typed
           the visarga), and the spelling without it appears 20+ times (अग्रसरः → अग्रसर).
  abbrev   The first spelling ends in the abbreviation sign ॰ and the plain spelling
           appears 500+ times (ji: जी॰ → जी).
  unseen   The key has 4+ letters, the first spelling never appears in the trusted list,
           and an ordinary reading of the key (no unusual step, typed long vowels and
           doubled consonants kept) appears 200+ times (अंधिकार → अधिकार). Spellings ending
           in ँ or ं are skipped: they are mostly first-person verbs (पढेँ), which Wikipedia
           rarely contains.
The corrected spelling goes first and the old spellings stay after it as suggestions.
Keys already in common-spelling-preferences.json are left alone. Every change is listed
in data/review/spelling-audit-2026-12-05.tsv for the owner to check. Nothing here reads
either test set.
"""
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
PREFS = ROOT / "engine/data/common-spelling-preferences.json"
REVIEW = ROOT / "data/review/spelling-audit-2026-12-05.tsv"


def respects(roman, nepali):
    long_i = roman.count("ii") + roman.count("ee")
    long_u = roman.count("uu") + roman.count("oo")
    doubled = any(a == b and a not in "aeiouhy" for a, b in zip(roman, roman[1:]))
    return (sum(c in "ीई" for c in nepali) >= long_i and sum(c in "ूऊ" for c in nepali) >= long_u
            and (not doubled or "्" in nepali))


def main():
    rows = [json.loads(l) for l in open(sys.argv[1], encoding="utf8")]
    prefs = json.loads(PREFS.read_text(encoding="utf8"))
    freq = {}
    for line in (ROOT / "engine/data/trusted-words.tsv").read_text(encoding="utf8").splitlines():
        if not line.startswith("#"):
            w, c = line.split("\t")
            freq[w] = int(c)
    changes = []
    for r in rows:
        key, first, reviewed = r["key"], r["target"], r["reviewed"]
        if key in prefs["spellings"] or not reviewed:
            continue
        new = rule = None
        if first.endswith("ः") and not key.endswith("h") and freq.get(first[:-1], 0) >= 20:
            new, rule = first[:-1], "visarga"
        elif first.endswith("॰") and freq.get(first.rstrip("॰"), 0) >= 500 and "॰" not in first.rstrip("॰"):
            new, rule = first.rstrip("॰"), "abbrev"
        elif len(key) >= 4 and freq.get(first, 0) == 0 and not first.endswith(("ँ", "ं")):
            options = [c for c in r["pool"] if c["cost"] is not None and c["cost"] < 20 and respects(key, c["w"])]
            best = max(options, key=lambda c: c["count"], default=None)
            if best and best["count"] >= 200:
                new, rule = best["w"], "unseen"
        if new and new != first:
            changes.append((key, rule, first, freq.get(first, 0), new, freq.get(new, 0),
                            [new] + [s for s in reviewed if s != new]))
    print(f"{len(changes)} corrections: " + ", ".join(
        f"{rule} {sum(c[1] == rule for c in changes)}" for rule in ("visarga", "abbrev", "unseen")))
    REVIEW.parent.mkdir(parents=True, exist_ok=True)
    with REVIEW.open("w", encoding="utf8") as out:
        out.write("# Corrections to reviewed entries proposed by evaluation/wordlist/audit_corrections.py on\n"
                  "# 2026-12-05 and applied to engine/data/common-spelling-preferences.json. Not checked by a\n"
                  "# Nepali reader: please mark each line ok or wrong. Counts are appearances in\n"
                  "# engine/data/trusted-words.tsv (Nepali Wikipedia).\n")
        out.write("roman\trule\told first\told count\tnew first\tnew count\towner check\n")
        for key, rule, old, oc, new, nc, _ in sorted(changes):
            out.write(f"{key}\t{rule}\t{old}\t{oc}\t{new}\t{nc}\t\n")
    if "--apply" in sys.argv:
        for key, *_, values in changes:
            prefs["spellings"][key] = values
        prefs["additional_provenance"]["audit-2026-12-05"] = (
            f"{len(changes)} reviewed entries whose first spelling was a clear misspelling (stray visarga, "
            "abbreviation sign, or a spelling absent from Nepali Wikipedia while an ordinary reading is common), "
            "corrected by evaluation/wordlist/audit_corrections.py; old spellings kept after the new one. "
            "Listed in data/review/spelling-audit-2026-12-05.tsv. Awaiting review by a Nepali reader.")
        PREFS.write_text(json.dumps(prefs, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
        print(f"Applied to {PREFS}")


if __name__ == "__main__":
    main()
