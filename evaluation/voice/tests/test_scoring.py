"""The scorer and the check's decisions, on stored text only: no library, no audio, no network."""
import copy
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import check  # noqa: E402
import clips  # noqa: E402
import scoring  # noqa: E402

MANIFEST = json.loads((HERE / "manifest.json").read_text(encoding="utf8"))


def score(reference, output, accepted=None):
    result = scoring.english(reference, output, accepted)
    return result["latin"], result["devanagari"], result["wrong"], result["false_english"]


class WordErrors(unittest.TestCase):
    def test_normalisation(self):
        self.assertEqual(scoring.words("घर, जान्छु।  “Office”\u200d!"), ["घर", "जान्छु", "office"])
        # The same letters composed and in parts.
        self.assertEqual(scoring.words("क\u093c"), scoring.words("\u0958"))

    def test_counts(self):
        for reference, output, errors in [("a b c", "a b c", 0), ("a b c", "a x c", 1), ("a b c", "a c", 1), ("a b", "a b c d", 2), ("a b", "", 2)]:
            self.assertEqual(scoring.word_errors(reference.split(), output.split()), errors, (reference, output))

    def test_with_and_without_numerals(self):
        total = scoring.total([{"id": "1", "reference": "म घर जान्छु अनि", "output": "म घर जान्छ अनि"},
                               {"id": "2", "reference": "राति ११:३५ बजे", "output": "राति एघार बजे"}])
        self.assertEqual((total["wer"], total["wer_without_numerals"]), (round(300 / 8, 2), 25.0))
        self.assertEqual(total["errors"], {"1": 1, "2": 2})


class EnglishWords(unittest.TestCase):
    def test_small_differences_in_writing(self):
        for output in ("तिमीले e mail पठायौ", "तिमीले e-mail पठायौ", "तिमीले Email पठायौ", "तिमीले EMAIL पठायौ"):
            self.assertEqual(score("तिमीले email पठायौ", output), (1, 0, 0, []), output)
        self.assertEqual(score("Wi-Fi को speed", "WiFi को speed"), (2, 0, 0, []))
        self.assertEqual(score("don't", "dont"), (1, 0, 0, []))

    def test_joined_ending(self):
        self.assertEqual(score("मेरो phone को battery", "मेरो phoneको battery"), (2, 0, 0, []))
        self.assertEqual(score("मेरो phoneको battery", "मेरो phone को battery"), (2, 0, 0, []))

    def test_wrong_devanagari_and_missing(self):
        self.assertEqual(score("आज meeting छ", "आज meting छ"), (0, 0, 1, []))
        self.assertEqual(score("आज meeting छ", "आज मिटिङ छ"), (0, 1, 0, []))
        self.assertEqual(score("आज meeting छ", "आज छ"), (0, 0, 1, []))
        self.assertEqual(score("आज meeting छ", ""), (0, 0, 1, []))

    def test_the_word_must_be_in_its_place(self):
        self.assertEqual(score("office म जान्छु घर", "म जान्छु घर office"), (0, 0, 1, ["office"]))

    def test_repeated_words_count_each_time(self):
        self.assertEqual(score("photo र photo", "photo र फोटो"), (1, 1, 0, []))

    def test_accepted_spellings(self):
        self.assertEqual(score("म ok छु", "म okay छु"), (0, 0, 1, []))
        self.assertEqual(score("म ok छु", "म okay छु", {"ok": ["okay"]}), (1, 0, 0, []))
        self.assertEqual(score("म OK छु", "म o kay छु", {"OK": ["O-kay"]}), (1, 0, 0, []))

    def test_false_english_does_not_change_the_score(self):
        self.assertEqual(score("मेरो घर काठमाडौँमा छ", "मेरो gar काठमाडौँमा छ"), (0, 0, 0, ["gar"]))
        self.assertEqual(score("म office जान्छु", "my office जान्छु"), (1, 0, 0, ["my"]))

    def test_before_and_after_the_engine(self):
        sentences = [{"id": "a", "reference": "मेरो phone", "raw": "मेरो फोन", "output": "मेरो phone"}]
        self.assertEqual(scoring.total_english(sentences, "raw")[0]["devanagari"], 1)
        self.assertEqual(scoring.total_english(sentences)[0]["latin"], 1)

    def test_the_read_sentences_hold_60_english_words(self):
        sentences = MANIFEST["read"]["sentences"]
        found = [scoring.english(s["reference"], s["reference"], s["accepted"]) for s in sentences]
        self.assertEqual((len(sentences), sum(f["words"] for f in found), sum(f["latin"] for f in found)), (35, 60, 60))
        self.assertEqual([i for i, f in enumerate(found, 1) if f["words"] == 0], [*range(15, 21), *range(31, 36)])


def scores(wer=40.0, read=None, held_out=None, **more):
    return {"fleurs": {"clips": 2, "words": 20, "wer": wer, "wer_without_numerals": wer, "errors": {"a": 1, "b": 3}},
            "rates": {"44100": wer, "48000": wer}, "read": read, "held_out": held_out, **more}


def mixed(speakers, words, latin, **by_clip):
    return {"speakers": speakers, "words": words, "latin": latin, "devanagari": words - latin, "wrong": 0, "false_english": 0, "wer": 20.0,
            "before_engine": {"latin": latin - 1, "devanagari": words - latin + 1, "wrong": 0}, "latin_by_clip": by_clip}


NOTHING = {"read": [], "held_out": []}


class Decisions(unittest.TestCase):
    def judge(self, before, now, noisy=(), model="m@1", here="linux-x86_64", baseline_model="m@1"):
        baseline = check.updated(None, baseline_model, "linux-x86_64", before)
        return check.judge(baseline, now, list(noisy), model, here)

    def test_word_error_rate(self):
        self.assertEqual(self.judge(scores(40.0), scores(41.0))[0], [])
        self.assertEqual(len(self.judge(scores(40.0), scores(41.01))[0]), 1)
        now = scores(39.0)
        now["fleurs"]["errors"] = {"a": 0, "b": 4}
        problems, notes = self.judge(scores(40.0), now)
        self.assertEqual(problems, [])
        self.assertIn("  a: 1 -> 0 wrong words, better", notes)
        self.assertIn("  b: 3 -> 4 wrong words, worse", notes)

    def test_fewer_english_words(self):
        for name in ("read", "held_out"):
            before, now = scores(**{name: mixed(5, 100, 80)}), scores(**{name: mixed(5, 100, 79)})
            self.assertEqual(len(self.judge(before, now)[0]), 1)
            self.assertEqual(self.judge(now, before)[0], [])
            # Not recorded yet, or no access to the audio.
            self.assertEqual(self.judge(scores(), now)[0], [])
            self.assertEqual(self.judge(before, scores())[0], [])

    def test_clips_whose_english_changed(self):
        before = scores(read=mixed(5, 9, 6, r1=2, r2=2, r3=2), held_out=mixed(5, 9, 6, h1=2, h2=2, h3=2))
        now = scores(read=mixed(5, 9, 5, r1=1, r2=2, r3=2), held_out=mixed(5, 9, 5, h1=0, h2=3, h3=2))
        problems, notes = self.judge(before, now)
        self.assertEqual(len(problems), 2)
        self.assertIn("  r1: 2 -> 1 English words in Latin letters, worse", notes)
        self.assertIn("  held-out set: 2 clips changed", notes)
        # Nothing else is said about a held-out clip, nor in the scores printed for a baseline.
        for text in ("\n".join(problems + notes), json.dumps(check.printable(now))):
            self.assertNotRegex(text, "h[123]")
        self.assertEqual(check.printable(now)["held_out"]["latin"], 5)
        self.assertEqual(self.judge(now, before)[0], [])
        self.assertIn("  r1: 1 -> 2 English words in Latin letters, better", self.judge(now, before)[1])
        # A baseline copied from a printed one.
        self.assertIn("not known", self.judge(check.printable(before), now)[1][-1])

    def test_an_update_without_the_recordings_keeps_their_scores(self):
        first = check.updated(None, "m@1", "a", scores(40.0, read=mixed(5, 100, 80), held_out=mixed(5, 50, 40)))
        after = check.updated(first, "m@1", "a", scores(39.0), ["read"])["platforms"]["a"]
        self.assertEqual((after["fleurs"]["wer"], after["read"]["latin"]), (39.0, 80))
        # No longer in the manifest, a new score, and another model.
        self.assertIsNone(after["held_out"])
        again = check.updated(first, "m@1", "a", scores(read=mixed(5, 100, 70)), ["read"])
        self.assertEqual(again["platforms"]["a"]["read"]["latin"], 70)
        self.assertIsNone(check.updated(first, "n@2", "a", scores(), ["read"])["platforms"]["a"]["read"])

    def test_text_from_silence_and_other_rates(self):
        self.assertEqual(len(self.judge(scores(), scores(), noisy=["click"])[0]), 1)
        now = scores()
        now["rates"]["48000"] = 42.01
        self.assertEqual(len(self.judge(scores(), now)[0]), 1)

    def test_another_model_needs_a_new_baseline(self):
        problems, _ = self.judge(scores(), scores(), model="n@2")
        self.assertIn("a new baseline is needed", problems[0])
        self.assertEqual(list(check.updated(check.updated(None, "m@1", "a", scores()), "n@2", "b", scores())["platforms"]), ["b"])
        self.assertEqual(list(check.updated(check.updated(None, "m@1", "b", scores()), "m@1", "a", scores())["platforms"]), ["a", "b"])
        self.assertIn("no baseline", check.judge(None, scores(), [], "m@1", "a")[0][0])

    def test_a_platform_without_scores_uses_the_macs(self):
        baseline = check.updated(None, "m@1", "macos-arm64", scores(40.0))
        problems, notes = check.judge(baseline, scores(41.5), [], "m@1", "windows-arm64")
        self.assertEqual(len(problems), 1)
        self.assertIn("windows-arm64 has none of its own", notes[0])

    def test_the_committed_baseline_is_complete(self):
        baseline = json.loads((HERE / "baseline.json").read_text(encoding="utf8"))
        self.assertEqual(baseline["transcription"], "whole clip")
        for name, platform in baseline["platforms"].items():
            self.assertEqual(platform["fleurs"]["clips"], 40, name)
            self.assertGreater(platform["streaming_wer"], 0)

    def test_release_mark(self):
        def mark(read, held_out, fixtures=True, baseline=True):
            return scoring.release_mark({"read": read, "held_out": held_out}, fixtures, baseline)
        self.assertEqual(mark(mixed(5, 100, 70), mixed(5, 50, 35)), (True, []))
        met, reasons = mark(mixed(5, 100, 82), mixed(5, 1000, 696))
        self.assertFalse(met)
        self.assertEqual(len(reasons), 1)
        self.assertIn("held-out", reasons[0])
        self.assertFalse(mark(mixed(5, 1000, 699), mixed(5, 50, 50))[0])
        met, reasons = mark(mixed(1, 29, 29), None)
        self.assertFalse(met)
        self.assertIn("1 of at least 5 speakers", reasons[0])
        self.assertIn("not measured", reasons[1])
        self.assertFalse(mark(mixed(5, 100, 70), mixed(5, 50, 35), fixtures=False)[0])
        self.assertFalse(mark(mixed(5, 100, 70), mixed(5, 50, 35), baseline=False)[0])


class Report(unittest.TestCase):
    CLIP = {"id": "r1", "speaker": 1, "reference": "आज meeting छ", "accepted": {}, "output": "आज मिटिङ छ", "raw": "आज मिटिङ छ"}

    def test_pending_and_not_run(self):
        text = "\n".join(check.describe(scores(), {}, NOTHING, False))
        self.assertEqual(text.count("PENDING"), 2)
        text = "\n".join(check.describe(scores(), {}, {"read": [self.CLIP], "held_out": [self.CLIP]}, False))
        self.assertEqual(text.count("NOT RUN"), 2)
        self.assertNotIn("PENDING", text)

    def test_held_out_words_only_when_asked_for(self):
        held = dict(self.CLIP, id="h1", output="आज मिटिङ secretword", raw="")
        now = scores(read=mixed(1, 1, 0), held_out=mixed(1, 1, 0))
        private = {"read": [self.CLIP], "held_out": [held]}
        texts = {"read": [self.CLIP], "held_out": [held]}
        text = "\n".join(check.describe(now, texts, private, False))
        self.assertIn("meeting -> मिटिङ", text)
        self.assertNotIn("h1", text)
        self.assertNotIn("secretword", text)
        self.assertIn("secretword", "\n".join(check.describe(now, texts, private, True)))
        self.assertIn("read set (1 speakers)", text)
        self.assertIn("held-out set (1 speakers)", text)


class Manifest(unittest.TestCase):
    def test_it_names_nobody(self):
        clips.check_private_manifest(MANIFEST)
        for field in ("accent", "name", "phone_model", "place", "contact"):
            bad = copy.deepcopy(MANIFEST)
            bad["read"]["clips"] = [{"id": "r1", "speaker": 1, "sentence": 1, "noise": False, "sha256": "0", field: "x"}]
            with self.assertRaises(clips.Wrong):
                clips.check_private_manifest(bad)
        bad["read"]["clips"] = [{"id": "r1", "speaker": "someone", "sentence": 1, "sha256": "0"}]
        with self.assertRaises(clips.Wrong):
            clips.check_private_manifest(bad)

    def test_third_party_audio_has_terms_and_a_pin(self):
        fleurs = MANIFEST["fleurs"]
        self.assertEqual(fleurs["licence"], "CC-BY-4.0")
        self.assertRegex(fleurs["revision"], r"^[0-9a-f]{40}$")
        self.assertEqual(len(fleurs["clips"]), 40)
        self.assertTrue(all(len(clip["sha256"]) == 64 and clip["reference"] for clip in fleurs["clips"]))


if __name__ == "__main__":
    unittest.main()
