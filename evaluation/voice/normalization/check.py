#!/usr/bin/env python3
"""The word rules of voice transcripts, checked on text alone: no recording, model or voice
library. Run it with scripts/verify-dictated-text.sh.

    cases.tsv      transcript, mode, flags and what must come out
    ordinary.tsv   Nepali sentences that no rule may change
    baseline.tsv   the words the rules change in the FLEURS reference sentences; a change that is
                   not listed fails the check

    --update       write baseline.tsv again (its difference shows in the pull request)"""
import argparse
import difflib
import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MODES = {"mixed": "nepali", "english": "english", "nepali": "allNepali"}
# English words in English (1) and numbers as digits (2), in Nepali + EN mode.
BOTH = 3


def rows(path):
    """The lines of a file without comments, split at tabs."""
    return [line.split("\t") for line in path.read_text(encoding="utf8").splitlines() if line and not line.startswith("#")]


def engine(tool):
    """process([(transcript, mode, flags)]) -> [(output, transcript offered back or None)]"""
    def process(requests):
        lines = [{"id": "check", "op": "create"}] + [
            {"id": "check", "op": "voice_text", "raw": raw, "before": "", "after": "", "flags": flags, "language": MODES[mode]}
            for raw, mode, flags in requests]
        done = subprocess.run([str(tool)], input="".join(json.dumps(line) + "\n" for line in lines).encode(), capture_output=True, check=True)
        answers = [json.loads(line) for line in done.stdout.decode("utf8").splitlines()][1:]
        if len(answers) != len(requests) or not all(answer["ok"] and answer["result"] for answer in answers):
            raise SystemExit("The typing engine did not process every transcript")
        return [(answer["result"]["output"].strip(), next((text.strip() for text in answer["result"]["candidates"]), None))
                for answer in answers]
    return process


def changes(before, after):
    """[(words before, words after)] where two texts differ."""
    a, b = before.split(), after.split()
    return [(" ".join(a[i:j]), " ".join(b[k:m])) for tag, i, j, k, m in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes()
            if tag != "equal"]


def case_problems(cases, process):
    problems = []
    results = process([(raw, mode, int(flags)) for raw, mode, flags, _ in cases])
    for (raw, mode, flags, expected), (output, offered) in zip(cases, results):
        where = f"{raw} ({mode}, flags {flags})"
        if output != expected:
            problems.append(f"{where}\n    expected {expected}\n    got      {output}")
        elif (offered or raw) != raw or (offered is None and output != raw and mode != "nepali"):
            problems.append(f"{where}: the transcript is not offered back")
    return problems


def ordinary_problems(sentences, process):
    results = process([(sentence, "mixed", BOTH) for sentence in sentences])
    return [f"an ordinary sentence changed: {sentence}\n    " + ", ".join(f"{a} -> {b}" for a, b in changes(sentence, output))
            for sentence, (output, _) in zip(sentences, results) if output != sentence]


def reference_changes(references, process):
    """[[id, before, after]] for {id: sentence}. The sentences are read as speech: without marks."""
    said = {name: " ".join("".join(c if c.isalnum() or c in "\u200c\u200d" or "\u0900" <= c <= "\u0963" else " " for c in text).split())
            for name, text in references.items()}
    results = process([(text, "mixed", BOTH) for text in said.values()])
    return [[name, a, b] for (name, text), (output, _) in zip(said.items(), results) for a, b in changes(text, output)]


def reference_problems(found, listed, references):
    left, problems = [list(row) for row in listed], []
    for row in found:
        if row in left:
            left.remove(row)
        else:
            problems.append(f"a change that the baseline does not list: {row[1]} -> {row[2]}\n    in {row[0]}: {references[row[0]]}")
    return problems, [f"no longer changed: {row[1]} -> {row[2]} in {row[0]}" for row in left]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    suffix = ".exe" if sys.platform == "win32" else ""
    parser.add_argument("--engine", type=Path, default=ROOT / f"engine/target/release/neptype-conformance{suffix}")
    parser.add_argument("--update", action="store_true")
    args = parser.parse_args()
    process = engine(args.engine)
    cases, sentences = rows(HERE / "cases.tsv"), [row[0] for row in rows(HERE / "ordinary.tsv")]
    manifest = json.loads((HERE.parent / "manifest.json").read_text(encoding="utf8"))
    references = {clip["id"]: clip["reference"] for clip in manifest["fleurs"]["clips"]}
    problems = case_problems(cases, process) + ordinary_problems(sentences, process)
    found = reference_changes(references, process)
    baseline = HERE / "baseline.tsv"
    if args.update:
        head = "# Words the voice rules change in the FLEURS reference sentences: clip, before, after. Written by --update.\n"
        baseline.write_text(head + "".join("\t".join(row) + "\n" for row in found), encoding="utf8")
    unlisted, gone = reference_problems(found, rows(baseline), references)
    print(f"{len(cases)} transcripts, {len(sentences)} ordinary sentences, {len(references)} reference sentences with {len(found)} changes")
    print("\n".join(gone + problems + unlisted + ["FAILED" if problems or unlisted else "PASSED"]))
    sys.exit(1 if problems or unlisted else 0)


if __name__ == "__main__":
    main()
