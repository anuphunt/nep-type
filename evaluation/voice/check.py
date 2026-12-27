#!/usr/bin/env python3
"""Voice accuracy check: recordings through the voice library and the typing engine's transcript
step, compared with evaluation/voice/baseline.json. Run it with scripts/verify-voice-accuracy.sh.

    --update          write this computer's scores as its baseline (say why in the pull request)
    --show-held-out   print the words of the held-out set, to find a fault in a recording
    --report FILE     write the output to a Markdown file too

The project's own recordings are fetched only when NEPTYPE_VOICE_CLIPS says where they are."""
import argparse
import json
import platform
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import clips as recordings  # noqa: E402
import scoring  # noqa: E402

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASELINE = HERE / "baseline.json"
STAGE = ROOT / "build/voice-runtime"
# Reviewed loanwords in English (1) and number words as digits (2): on unless switched off.
DEFAULT_FLAGS = 3
# Platforms without their own baseline are compared with this one.
REFERENCE = "macos-arm64"
RATES = (44100, 48000)
RATE_TOLERANCE = 2.0
SETS = {"read": "read set", "held_out": "held-out set"}
MACHINES = {"arm64": "arm64", "aarch64": "arm64", "ARM64": "arm64", "x86_64": "x86_64", "AMD64": "x86_64"}
SYSTEMS = {"darwin": "macos", "win32": "windows", "linux": "linux"}


def this_platform():
    return f"{SYSTEMS.get(sys.platform, sys.platform)}-{MACHINES.get(platform.machine(), platform.machine())}"


class Voice:
    def __init__(self, runner, model, runtime, engine):
        self.command = [str(runner), "--model", str(model)] + (["--runtime", str(runtime)] if runtime else [])
        self.engine = str(engine)
        self.model = self.run([])[0]["model"]

    def run(self, paths, *options):
        done = subprocess.run(self.command + list(options) + [str(p) for p in paths], capture_output=True)
        if done.returncode:
            raise SystemExit("The fixture runner failed: " + done.stderr.decode("utf8", "replace").strip())
        return [json.loads(line) for line in done.stdout.decode("utf8").splitlines()]

    def results(self, paths, *options):
        """{clip id: result} for {clip id: path}."""
        return dict(zip(paths, self.run(paths.values(), *options)[1:]))

    def processed(self, texts):
        """What the typing engine would insert into an empty field for each transcript."""
        requests = [{"id": "check", "op": "create"}] + [
            {"id": "check", "op": "voice_text", "raw": text, "before": "", "after": "", "flags": DEFAULT_FLAGS, "language": "nepali"}
            for text in texts]
        done = subprocess.run([self.engine], input="".join(json.dumps(r) + "\n" for r in requests).encode(), capture_output=True, check=True)
        answers = [json.loads(line) for line in done.stdout.decode("utf8").splitlines()][1:]
        if len(answers) != len(texts) or not all(answer["ok"] for answer in answers):
            raise SystemExit("The typing engine did not process the transcripts")
        return [answer["result"]["output"].strip() if answer["result"] else "" for answer in answers]


def heard(voice, clips, paths, *options):
    """The clips with what the library heard (raw) and what would be inserted (output)."""
    results = voice.results({clip["id"]: paths[clip["id"]] for clip in clips}, *options)
    raw = [results[clip["id"]]["text"] for clip in clips]
    return [dict(clip, raw=a, output=b) for clip, a, b in zip(clips, raw, voice.processed(raw))]


def measure(voice, manifest, private, streaming):
    """All scores, and what was heard. private: {set: clips, or None when they are out of reach}."""
    fleurs = manifest["fleurs"]["clips"]
    paths = recordings.fetch_fleurs(manifest["fleurs"])
    ways = [()] + [("--rate", str(rate)) for rate in RATES] + ([("--streaming",)] if streaming else [])
    with ThreadPoolExecutor() as pool:
        plain, *others = pool.map(lambda way: scoring.total(heard(voice, fleurs, paths, *way)), ways)
    scores = {"fleurs": plain, "rates": {str(rate): other["wer"] for rate, other in zip(RATES, others)}}
    if streaming:
        scores["streaming_wer"] = others[-1]["wer"]
    texts = {}
    with tempfile.TemporaryDirectory() as folder:
        for name, clips in private.items():
            found = recordings.fetch_private(clips, folder) if clips else None
            if not found:
                scores[name] = None
                continue
            texts[name] = heard(voice, clips, found)
            final, clip_scores = scoring.total_english(texts[name])
            before, _ = scoring.total_english(texts[name], "raw")
            scores[name] = dict(final, speakers=len({clip["speaker"] for clip in clips}), wer=scoring.total(texts[name])["wer"],
                                before_engine={key: before[key] for key in ("latin", "devanagari", "wrong")},
                                latin_by_clip={clip: score["latin"] for clip, score in clip_scores.items()})
            if streaming and name == "read":
                # Whether the library may stream depends on this count too (openspec, voice-quality).
                scores[name]["streaming_latin"] = scoring.total_english(heard(voice, clips, found, "--streaming"))[0]["latin"]
    fixtures = voice.results(recordings.make_fixtures())
    return scores, texts, [name for name, result in fixtures.items() if result["text"] or result["status"] != "no_speech"]


def changed_clips(before, now):
    """Lines on the FLEURS clips whose number of wrong words changed."""
    return [f"  {clip}: {before[clip]} -> {errors} wrong words, {'better' if errors < before[clip] else 'worse'}"
            for clip, errors in now.items() if clip in before and errors != before[clip]]


def changed_english(name, before, now):
    """Lines on the clips of a mixed set whose number of English words in Latin letters changed.
    Of the held-out set only how many: which ones would say more than its totals."""
    if not before or not now:
        return []
    old, new = before.get("latin_by_clip"), now["latin_by_clip"]
    if old is None:
        return [f"  {SETS[name]}: the baseline does not say which clips it is about, so how many changed is not known"]
    changed = [clip for clip in new if clip in old and new[clip] != old[clip]]
    if name == "held_out":
        return [f"  {SETS[name]}: {len(changed)} clips changed"] if changed else []
    return [f"  {clip}: {old[clip]} -> {new[clip]} English words in Latin letters, {'better' if new[clip] > old[clip] else 'worse'}"
            for clip in changed]


def printable(scores):
    """The scores as they may be printed: of the held-out set only the totals."""
    held_out = scores["held_out"]
    return dict(scores, held_out=held_out and {key: value for key, value in held_out.items() if key != "latin_by_clip"})


def judge(baseline, scores, noisy, model, here):
    """(problems, notes) of the scores against the committed baseline."""
    notes, problems = [], [f"the fixture {name} gave text" for name in noisy]
    if baseline is None:
        return problems + ["there is no baseline; run with --update"], notes
    if baseline["model"] != model:
        return problems + [f"the baseline is for the model {baseline['model']}, this is {model}: a new baseline is needed"], notes
    name = here if here in baseline["platforms"] else REFERENCE
    before = baseline["platforms"][name]
    notes.append(f"Compared with the baseline of {name}" + ("." if name == here else f"; {here} has none of its own."))
    problems += scoring.compare(before, scores)
    notes += changed_clips(before["fleurs"]["errors"], scores["fleurs"]["errors"])
    for set_name in SETS:
        notes += changed_english(set_name, before.get(set_name), scores.get(set_name))
    for rate, wer in scores["rates"].items():
        if abs(wer - scores["fleurs"]["wer"]) > RATE_TOLERANCE:
            problems.append(f"at {rate} Hz the word error rate is {wer}%, more than {RATE_TOLERANCE} points from 16000 Hz")
    return problems, notes


def describe(scores, texts, private, show_held_out):
    fleurs = scores["fleurs"]
    lines = [f"Nepali read speech (FLEURS, {fleurs['clips']} clips, {fleurs['words']} words): word error rate {fleurs['wer']}%, "
             f"{fleurs['wer_without_numerals']}% without clips that have numerals.",
             "At other sample rates: " + ", ".join(f"{rate} Hz {wer}%" for rate, wer in scores["rates"].items()) + "."]
    if "streaming_wer" in scores:
        lines.append(f"Streamed in 1 s pieces: {scores['streaming_wer']}%. The library uses whole clips.")
    for name, title in SETS.items():
        score = scores[name]
        if not private[name]:
            lines.append(f"Mixed Nepali-English, {title}: PENDING, there are no recordings yet.")
        elif not score:
            lines.append(f"Mixed Nepali-English, {title}: NOT RUN, this run has no access to the recordings.")
        else:
            lines.append(f"Mixed Nepali-English, {title} ({score['speakers']} speakers): {score['latin']} of {score['words']} English words in Latin "
                         f"letters ({100 * score['latin'] / score['words']:.1f}%), {score['devanagari']} in Devanagari, {score['wrong']} wrong; before the engine "
                         f"step {score['before_engine']['latin']}. {score['false_english']} false English words. Word error rate {score['wer']}%.")
            if "streaming_latin" in score:
                lines.append(f"  Streamed in 1 s pieces: {score['streaming_latin']} of {score['words']} in Latin letters.")
            if name == "read" or show_held_out:
                for clip in texts[name]:
                    detail = scoring.english(clip["reference"], clip["output"], clip["accepted"])
                    if detail["misses"] or detail["false_english"]:
                        lines.append(f"  {clip['id']}: " + ", ".join(f"{a} -> {b or 'nothing'}" for a, b in detail["misses"])
                                     + (f"; false English: {', '.join(detail['false_english'])}" if detail["false_english"] else ""))
    return lines


def updated(baseline, model, here, scores, recorded=()):
    """The baseline with this platform's scores; another model starts a new one. A set of
    `recorded`, those with clips in the manifest, keeps its earlier score when it was not run."""
    platforms = dict(baseline["platforms"]) if baseline and baseline["model"] == model else {}
    earlier = platforms.get(here, {})
    platforms[here] = dict(scores, **{name: earlier.get(name) for name in recorded if not scores[name]})
    return {"model": model, "transcription": "whole clip", "flags": DEFAULT_FLAGS, "platforms": dict(sorted(platforms.items()))}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    suffix = ".exe" if sys.platform == "win32" else ""
    parser.add_argument("--runner", type=Path, default=ROOT / f"voice/target/release/neptype-voice-runner{suffix}")
    parser.add_argument("--engine", type=Path, default=ROOT / f"engine/target/release/neptype-conformance{suffix}")
    parser.add_argument("--model", type=Path, default=STAGE / "voice-model.bin")
    parser.add_argument("--runtime", type=Path, help="the shared runtime library, on targets that use one")
    parser.add_argument("--platform", default=this_platform())
    parser.add_argument("--update", action="store_true")
    parser.add_argument("--streaming", action="store_true", help="measure the streaming path too (slow; --update always does)")
    parser.add_argument("--show-held-out", action="store_true")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    manifest = json.loads((HERE / "manifest.json").read_text(encoding="utf8"))
    try:
        recordings.check_private_manifest(manifest)
        private = {name: recordings.private_clips(manifest, name) for name in SETS}
        voice = Voice(args.runner, args.model, args.runtime, args.engine)
        scores, texts, noisy = measure(voice, manifest, private, args.streaming or args.update)
    except recordings.Wrong as error:
        raise SystemExit(f"Voice accuracy check stopped: {error}")
    baseline = json.loads(BASELINE.read_text(encoding="utf8")) if BASELINE.is_file() else None
    lines = [f"Voice accuracy on {args.platform}, model {voice.model}", ""] + describe(scores, texts, private, args.show_held_out)
    lines.append("Silence and noise: " + (f"TEXT FROM {', '.join(noisy)}" if noisy else "no text from any fixture") + ".")
    if args.update:
        if noisy:
            raise SystemExit("\n".join(lines) + "\nNo baseline was written: a fixture gave text.")
        baseline = updated(baseline, voice.model, args.platform, scores, [name for name in SETS if private[name]])
        BASELINE.write_text(json.dumps(baseline, ensure_ascii=False, indent=1) + "\n", encoding="utf8")
        lines.append(f"Baseline of {args.platform} written.")
        lines += [f"The {SETS[name]} was not run, so its earlier score was kept." for name in SETS
                  if not scores[name] and baseline["platforms"][args.platform][name]]
    problems, notes = judge(baseline, scores, noisy, voice.model, args.platform)
    lines += notes
    if BASELINE.is_file() and not args.update and args.platform not in baseline["platforms"]:
        lines.append("Its scores, for a baseline: " + json.dumps({args.platform: scores if args.show_held_out else printable(scores)}))
    met, reasons = scoring.release_mark(scores, not noisy, not problems)
    lines.append(f"Release mark ({scoring.MARK_PERCENT}% in both mixed sets): " + (
        f"MET with {voice.model} on {args.platform}, runner {recordings.sha256(args.runner.read_bytes())[:12]}." if met
        else "NOT MET: " + "; ".join(reasons) + "."))
    lines += ["", "FAILED: " + "; ".join(problems) if problems else "PASSED"]
    text = "\n".join(lines) + "\n"
    print(text)
    if args.report:
        args.report.write_text("```text\n" + text + "```\n", encoding="utf8")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
