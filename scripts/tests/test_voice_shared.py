"""shared/voice: the analytics schema and the practice screen's texts, with their checks."""
import importlib.util
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("voice_shared", ROOT / "shared/voice/check.py")
shared = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shared)
MODEL = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))["model"]

EVENT = {
    "platform": "android", "app_version": "0.1.42", "model_id": f"{MODEL['id']}@{MODEL['revision']}", "ended_by": "person",
    "error_code": "none", "mode": "nepali_en", "phrases": "2-5", "speech_seconds": "5-15", "words": "11-30", "wait": "under 0.5 s",
    "first_use_load": "not a first use", "outcome": "edited", "edited_share": "31-60%", "transcript_restored": "no", "rules_enabled": "both",
}


class Event(unittest.TestCase):
    def problems(self, **changes):
        return shared.event_problems("voice_dictation", {**EVENT, **changes})

    def test_a_complete_event_passes(self):
        self.assertEqual(self.problems(), [])
        self.assertEqual(self.problems(app_version="unknown"), [])
        self.assertEqual(self.problems(phrases="0", outcome="none", edited_share="none"), [])

    def test_every_listed_value_is_a_text_and_fields_have_one_rule(self):
        self.assertEqual(set(shared.SCHEMA["fields"]), set(EVENT))
        for field, rule in shared.SCHEMA["fields"].items():
            self.assertEqual(len(rule), 1, field)
            self.assertTrue(all(isinstance(value, str) for value in rule.get("values", [])))

    def test_words_in_the_patterned_fields(self):
        for value in ("जान्छु", "office", "1.2 office", "1.2\n", "1", "1.2.3.4.5", "v1.2", "१.२", "", "123456.1"):
            self.assertTrue(self.problems(app_version=value), repr(value))
        for value in ("office", "office@office", f"म@{MODEL['revision']}", f"{EVENT['model_id']} office", f"{EVENT['model_id']}\n", f"{'a' * 41}@{MODEL['revision']}"):
            self.assertTrue(self.problems(model_id=value), repr(value))

    def test_anything_outside_the_lists(self):
        self.assertTrue(self.problems(words="12"))
        self.assertTrue(self.problems(words=12))
        self.assertTrue(self.problems(ended_by=None))
        self.assertTrue(shared.event_problems("another_event", EVENT))
        self.assertTrue(shared.event_problems("voice_dictation", {k: v for k, v in EVENT.items() if k != "wait"}))
        # The report never repeats a value or a field that is not known: it could be what was said.
        said = "\n".join(self.problems(transcript="म secret जान्छु", mode="secret", secret="x"))
        self.assertIn("2 fields are not in the schema", said)
        self.assertNotIn("secret", said)

    def test_nothing_inserted(self):
        self.assertTrue(self.problems(phrases="0"))
        self.assertTrue(self.problems(outcome="none"))
        self.assertTrue(self.problems(edited_share="none"))


class Texts(unittest.TestCase):
    VALUES = {"device": "Mac", "press": "Click", "trigger": "Press ⌃⌥V", "settings": "System Settings", "mic_app": "NepType Nepali",
              "mic_path": "System Settings", "keyboard": "NepType Nepali"}

    def texts(self, platform="mac"):
        only = shared.STRINGS["only"]
        return {key: re.sub(r"\{(\w+)\}", lambda m: self.VALUES[m[1]], text) for key, text in shared.STRINGS["texts"]["en"].items()
                if platform in only.get(key, [platform])}

    def test_the_same_texts(self):
        for platform in ("ios", "android", "mac", "windows", "linux"):
            self.assertEqual(shared.text_problems(platform, self.texts(platform), self.VALUES), [], platform)
        nepali = {"beta": "बिटा", "settings_loanwords": "अङ्ग्रेजी शब्द अङ्ग्रेजीमै", "settings_digits": "सङ्ख्या अङ्कमा"}
        self.assertEqual(shared.text_problems("mac", nepali, {}, language="ne"), [])
        self.assertEqual(self.texts()["listening"], "Listening. Click to stop.")

    def test_differences(self):
        texts = self.texts()
        cases = [
            ({**texts, "title": "Try voice typing!"}, self.VALUES, "title differs"),
            ({**texts, "start": "{press} to speak"}, self.VALUES, "start differs"),
            ({**texts, "title2": "x"}, self.VALUES, "title2 is not a shared text"),
            ({k: v for k, v in texts.items() if k != "privacy"}, self.VALUES, "privacy is missing"),
            ({**texts, "mic_off_text_windows": "x"}, self.VALUES, "mic_off_text_windows is for windows"),
            (texts, {k: v for k, v in self.VALUES.items() if k != "device"}, "privacy needs a value for device"),
        ]
        for changed, values, expected in cases:
            self.assertTrue(any(expected in problem for problem in shared.text_problems("mac", changed, values)), expected)
        without = {k: v for k, v in texts.items() if k != "low_memory_title"}
        self.assertEqual(shared.text_problems("mac", without, self.VALUES, unused=["low_memory_title"]), [])

    def test_placeholders_and_variants_are_known(self):
        texts = shared.STRINGS["texts"]["en"]
        self.assertEqual(set(re.findall(r"\{(\w+)\}", " ".join(texts.values()))), set(shared.STRINGS["placeholders"]))
        self.assertLessEqual(set(shared.STRINGS["only"]), set(texts))
        self.assertEqual((texts["beta"], shared.STRINGS["texts"]["ne"]["beta"]), ("Beta", "बिटा"))
        self.assertEqual(texts["sentence"], "म आज office जान्छु")


if __name__ == "__main__":
    unittest.main()
