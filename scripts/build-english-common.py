#!/usr/bin/env python3
"""Build engine/data/english-common-words.txt: common English words from SCOWL.

The engine's English word list (CMUdict, 117,493 entries) includes many names and
Nepali-looking words (dar, jan, mahila, riti). In mixed mode a Roman word that is a
common English word stays English; other words in that list may become Nepali when a
common Nepali word matches them. "Common" means SCOWL size 35 or below: the english,
american and british word lists at sizes 10, 20 and 35, lower-case words only (no
proper names, abbreviations or capitalised words).

    curl -LO https://downloads.sourceforge.net/project/wordlist/SCOWL/2020.12.07/scowl-2020.12.07.tar.gz
    python3 scripts/build-english-common.py scowl-2020.12.07.tar.gz

Licence: SCOWL's permissive notice, kept in data/sources/SCOWL-COPYRIGHT.txt.
"""
import hashlib
import re
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LISTS = re.compile(r"/final/(english|american|british)-words\.(10|20|35)$")


def main():
    archive = Path(sys.argv[1])
    words = set()
    with tarfile.open(archive) as tar:
        for member in tar.getmembers():
            if LISTS.search(member.name):
                text = tar.extractfile(member).read().decode("iso-8859-1")
                words.update(w for w in text.split() if re.fullmatch(r"[a-z]+", w))
            elif member.name.endswith("/Copyright"):
                notice = tar.extractfile(member).read().decode("iso-8859-1")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    out = ROOT / "engine/data/english-common-words.txt"
    lines = [f"# Common English words: SCOWL {archive.name} (sha256 {digest}), sizes 10-35, "
             f"lower-case only; {len(words)} words. See data/sources/SCOWL-COPYRIGHT.txt."]
    lines += sorted(words)
    out.write_text("\n".join(lines) + "\n", encoding="utf8")
    (ROOT / "data/sources/SCOWL-COPYRIGHT.txt").write_text(
        f"engine/data/english-common-words.txt is derived from SCOWL ({archive.name},\n"
        "http://wordlist.aspell.net/). The copyright and permission notice below is\n"
        "SCOWL's own and must accompany the list.\n\n" + notice, encoding="utf8")
    print(f"{len(words)} words -> {out}")


if __name__ == "__main__":
    main()
