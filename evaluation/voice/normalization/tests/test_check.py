"""When the check of dictated text fails, on a stand-in for the engine."""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import check  # noqa: E402


def stand_in(rewritten):
    """An engine that changes whole words, and offers the transcript back when it did."""
    def process(requests):
        results = []
        for raw, _, _ in requests:
            text = " ".join(rewritten.get(word, word) for word in raw.split())
            results.append((text, raw if text != raw else None))
        return results
    return process


class Check(unittest.TestCase):
    def run_check(self, rewritten, baseline="", update=False):
        with tempfile.TemporaryDirectory() as folder:
            here = Path(folder) / "voice/normalization"
            here.mkdir(parents=True)
            (here.parent / "manifest.json").write_text('{"fleurs": {"clips": [{"id": "7", "reference": "मेरो फोन, हरायो।"}]}}', encoding="utf8")
            (here / "cases.tsv").write_text("# note\nपाँच बजे\tmixed\t3\t5 बजे\n", encoding="utf8")
            (here / "ordinary.tsv").write_text("एक दिन म गएँ\n", encoding="utf8")
            (here / "baseline.tsv").write_text(baseline, encoding="utf8")
            out = io.StringIO()
            with mock.patch.object(check, "HERE", here), mock.patch.object(check, "engine", lambda tool: stand_in(rewritten)), \
                    mock.patch.object(sys, "argv", ["check.py"] + ["--update"] * update), contextlib.redirect_stdout(out), \
                    self.assertRaises(SystemExit) as done:
                check.main()
            return done.exception.code, out.getvalue(), (here / "baseline.tsv").read_text(encoding="utf8")

    def test_passes(self):
        code, out, _ = self.run_check({"पाँच": "5"})
        self.assertEqual(code, 0, out)

    def test_a_case_fails(self):
        code, out, _ = self.run_check({"पाँच": "6"})
        self.assertEqual(code, 1)
        for text in ("पाँच बजे (mixed, flags 3)", "expected 5 बजे", "got      6 बजे"):
            self.assertIn(text, out)

    def test_the_transcript_must_be_offered_back(self):
        process = lambda requests: [("5 बजे", None)]  # noqa: E731
        self.assertIn("not offered back", check.case_problems([["पाँच बजे", "mixed", "3", "5 बजे"]], process)[0])

    def test_an_ordinary_sentence_is_changed(self):
        code, out, _ = self.run_check({"पाँच": "5", "एक": "1"})
        self.assertEqual(code, 1)
        self.assertIn("एक दिन म गएँ\n    एक -> 1", out)

    def test_reference_text_is_changed(self):
        changed = {"पाँच": "5", "फोन": "phone"}
        code, out, _ = self.run_check(changed)
        self.assertEqual(code, 1)
        self.assertIn("फोन -> phone\n    in 7: मेरो फोन, हरायो।", out)
        code, _, baseline = self.run_check(changed, update=True)
        self.assertEqual(code, 0)
        self.assertIn("7\tफोन\tphone\n", baseline)
        self.assertEqual(self.run_check(changed, baseline)[0], 0)
        # A change that no longer happens is only mentioned.
        code, out, _ = self.run_check({"पाँच": "5"}, baseline)
        self.assertEqual(code, 0)
        self.assertIn("no longer changed: फोन -> phone in 7", out)


if __name__ == "__main__":
    unittest.main()
