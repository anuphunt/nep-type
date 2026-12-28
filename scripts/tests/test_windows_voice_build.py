"""Voice typing in the Windows installer: which kind is built, and that no Windows file names the model."""
import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WINDOWS = ROOT / "platforms/windows"


class WindowsVoiceBuild(unittest.TestCase):
    def test_no_windows_file_names_the_model(self):
        """The model can then be replaced without a Windows change."""
        model = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))["model"]
        told = {str(value) for value in (model["id"], model["revision"], *model["file"].values())}
        files = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "-z", "platforms/windows"], cwd=ROOT, check=True, capture_output=True, text=True).stdout
        for name in filter(None, files.split("\0")):
            data = (ROOT / name).read_bytes()
            for value in told:
                self.assertNotIn(value.encode(), data, name)

    @unittest.skipUnless(shutil.which("pwsh"), "PowerShell is not on this machine")
    def test_an_unknown_choice_stops_the_build(self):
        """A misspelt value must not quietly choose one kind."""
        for value in ("yes", "2", "true"):
            done = subprocess.run(["pwsh", "-NoProfile", "-File", str(WINDOWS / "installer/package.ps1")], capture_output=True, text=True, env={**os.environ, "NEPTYPE_VOICE": value})
            self.assertNotEqual(done.returncode, 0)
            self.assertIn("NEPTYPE_VOICE is 1", done.stdout + done.stderr)

    def test_only_the_text_for_voice_typing_mentions_it(self):
        """package.ps1 adds the second text to the first in a build with voice typing."""
        self.assertNotIn("voice", (WINDOWS / "installer/preview.txt").read_text(encoding="utf8").lower())
        self.assertIn("Beta", (WINDOWS / "installer/preview-voice.txt").read_text(encoding="utf8"))


if __name__ == "__main__":
    unittest.main()
