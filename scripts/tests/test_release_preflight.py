"""What the release preflight says about word updates, with a stand-in website."""
import contextlib
import importlib.util
import io
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("preflight", ROOT / ".claude/skills/build-release/scripts/preflight.py")
preflight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preflight)

TEXT = "The Android app checks neptype.com about once a day for corrected words"
PRIVACY, LATEST = "https://neptype.com/privacy/", "https://neptype.com/updates/words/v1/latest.json"


class WordUpdates(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.online = {PRIVACY: f"<p>{TEXT} and downloads them.</p>", LATEST: '{"revision": 0}'}
        self.write("engine/data/word-update.json", '{"compatibility":1,"revision":0}')
        self.write("engine/data/word-update-keys.txt", "# Public keys\nmain\nbackup\n")
        self.switch("true")
        old = preflight.read, preflight.found
        self.addCleanup(lambda: (setattr(preflight, "read", old[0]), setattr(preflight, "found", old[1])))
        preflight.read = self.online.get

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf8")

    def switch(self, value):
        self.write("landing-page/legal-pages.mjs", f'export const androidWordUpdatesPublished = {value};\n'
                   f'const androidWordUpdates = {{\n  en: {{ section: ["Word fixes", "{TEXT} and downloads them."] }}\n}};\n')

    def blocked(self, area="android"):
        preflight.found = {"BLOCKED": [], "UNSIGNED": []}
        with contextlib.redirect_stdout(io.StringIO()) as printed:
            preflight.word_updates(self.root, area)
        self.printed = printed.getvalue()
        return preflight.found["BLOCKED"]

    def one(self, text):
        found = self.blocked()
        self.assertEqual(len(found), 1, found)
        self.assertIn(text, found[0])

    def test_everything_is_ready(self):
        self.assertEqual(self.blocked(), [])
        self.assertIn("revision 0 is online", self.printed)

    def test_an_app_without_word_updates_is_not_mentioned(self):
        self.write("engine/data/word-update-keys.txt", "# Public keys\n")
        self.assertEqual((self.blocked("linux"), self.printed), ([], ""))

    def test_missing_keys(self):
        for keys, count in (("", 0), ("main\n", 1)):
            self.write("engine/data/word-update-keys.txt", "# Public keys\n" + keys)
            self.one(f"has {count} public keys")

    def test_privacy_text_off_or_not_online(self):
        self.switch("false")
        self.one("Turn on androidWordUpdatesPublished")
        self.switch("true")
        self.online[PRIVACY] = "<p>An older policy</p>"
        self.one("was not found")
        self.online.pop(PRIVACY)
        self.one("was not found")

    def test_latest_json_not_online(self):
        for answer in (None, "<html>", "null", "[]", '{"revision":"1"}', '{"revision":-1}'):
            self.online[LATEST] = answer
            self.one("cannot be read")

    def test_the_real_privacy_texts_are_found(self):
        text = (ROOT / "landing-page/legal-pages.mjs").read_text(encoding="utf8")
        for area in preflight.PLATFORMS:
            if f"export const {area}WordUpdatesPublished" in text:
                own = text.split(f"const {area}WordUpdates = {{", 1)[1]
                self.assertIn("about once a day for corrected words", own.split("\n};", 1)[0], area)


if __name__ == "__main__":
    unittest.main()
