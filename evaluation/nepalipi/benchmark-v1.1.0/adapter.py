"""Write Nepalipi benchmark v1.1.0 prediction files from the shared NepType engine.

usage: python3 -I neptype_adapter.py <repo root> <benchmark dir> <out dir>
A fresh engine is used: no personal preferences or learning.
"""
import json, sys
from pathlib import Path

root, bench, out = map(Path, sys.argv[1:4])
sys.path.insert(0, str(root / "shared/python"))
from neptype_engine import Engine  # noqa: E402

MODES = {"all-nepali": 2, "mixed": 0}
words = json.loads((bench / "data/word-cases.json").read_text())["cases"]
sentences = json.loads((bench / "data/sentence-cases.json").read_text())

out.mkdir(parents=True, exist_ok=True)
engine = Engine()
manifest = json.loads((root / "engine/data/manifest.json").read_text())
assert engine.dictionary_id == manifest["id"], "rebuild the shared engine"
errors = []
try:
    for name, mode in MODES.items():
        def ranked(roman, where):
            try:
                return list(engine.candidates(roman, mode))
            except Exception as e:  # log, keep the case with []
                errors.append(f"{name} {where}: {e}")
                return []
        word = {c["id"]: ranked(c["roman"], c["id"]) for c in words}
        editor = {}
        for c in sentences["cases"]:
            try:
                editor[c["id"]] = {"text": engine.document(c["roman"], mode)["output"]}
            except Exception as e:
                errors.append(f"{name} {c['id']}: {e}")
                editor[c["id"]] = {"text": "", "error": str(e)}
        tokens = {t: {"candidates": ranked(t, t)} for t in sentences["tokens"]}
        for fname, data in (("predictions", word), ("sentence-predictions", editor), ("token-predictions", tokens)):
            (out / f"{fname}-{name}.json").write_text(json.dumps(data, ensure_ascii=False))
    print("dictionary", engine.dictionary_id)
finally:
    engine.close()
(out / "errors.log").write_text("\n".join(errors) + ("\n" if errors else ""))
print("errors", len(errors))
