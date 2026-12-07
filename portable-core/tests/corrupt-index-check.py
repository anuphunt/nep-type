#!/usr/bin/env python3
"""Check offline engine fallback against small malformed index files.

This is a subprocess test, not a guarantee for all corruption or host behavior.
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

exe = sys.argv[1]
fixtures = {
    "empty": b"",
    "invalid_utf8": b"bhaisakeko\t\xff\xfe\n",
    "no_tab": b"bhaisakeko\n",
    "truncated": b"bhaisakeko\t\xe0\xa4",
    "binary": bytes(range(256)) * 8,
    "long_unterminated": b"bhaisakeko\t" + b"x" * 65536,
    "ascii_candidate": b"bhaisakeko\tattack\n",
    "mixed_candidate": "bhaisakeko\tभइसकेको\tattack\n".encode(),
    "oversized_candidate": ("bhaisakeko\t" + "क" * 61 + "\n").encode(),
    "empty_candidate": "bhaisakeko\tभइसकेको\t\n".encode(),
}
commands = [{"id":"s","op":"create"}, {"id":"s","op":"append","text":"bhaisakeko"}, {"id":"s","op":"cancel"}]

def run(env):
    p = subprocess.run([exe], input="".join(json.dumps(x)+"\n" for x in commands), text=True, capture_output=True, env=env, timeout=10, check=True)
    return [json.loads(line) for line in p.stdout.splitlines()]

# The embedded dictionary's own answer, with no external index files at all.
clean_env = {k: v for k, v in os.environ.items() if k not in ("NEPTYPE_ALIAS_INDEX", "NEPTYPE_AKSHARANTAR_INDEX")}
baseline = run(clean_env)[1]["state"]
assert baseline["markedText"] and baseline["markedText"] != "bhaisakeko", baseline

with tempfile.TemporaryDirectory(prefix="neptype-corrupt-index-") as directory:
    root = Path(directory)
    for name, raw in fixtures.items():
        index = root / (name + ".tsv")
        index.write_bytes(raw)
        rows = run(dict(clean_env, NEPTYPE_ALIAS_INDEX=str(index), NEPTYPE_AKSHARANTAR_INDEX=str(index)))
        assert len(rows) == 3 and rows[1]["ok"] and rows[2].get("result") == "bhaisakeko", (name, rows)
        assert "bhaisakeko" in rows[1]["state"]["candidates"], name
        # A malformed external file must not change what the embedded dictionary gives.
        assert rows[1]["state"]["markedText"] == baseline["markedText"], (name, rows[1]["state"]["markedText"][:100])
        assert rows[1]["state"]["candidates"] == baseline["candidates"], (name, rows[1]["state"]["candidates"][:10])
        assert all(len(value) <= 60 for value in rows[1]["state"]["candidates"]), name
        print("PASS:", name, "keeps original available and cancellable")
