"""Voice typing stays out of the Windows keyboard people download, and out of its source the model stays unnamed."""
import json
import subprocess
import tempfile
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

    def test_the_signing_script_refuses_the_installer_for_testers(self):
        """Before it looks for a file or a key, so it cannot enter the update feed."""
        with tempfile.TemporaryDirectory() as folder:
            for name in ("NepType-1.0.0-preview.1-windows-x64-voice-test-setup.exe", "missing-voice-test-setup.exe"):
                path = Path(folder) / name
                if name.startswith("NepType"):
                    path.write_bytes(b"x")
                done = subprocess.run(["bash", str(ROOT / "scripts/sign-windows-update.sh"), str(path)], capture_output=True, text=True, env={"PATH": "/usr/bin:/bin", "SPARKLE_BIN": folder})
                self.assertEqual(done.returncode, 1)
                self.assertIn("not public", done.stderr)

    def test_the_text_for_everyone_does_not_mention_voice_typing(self):
        self.assertNotIn("voice", (WINDOWS / "installer/preview.txt").read_text(encoding="utf8").lower())
        self.assertIn("Beta", (WINDOWS / "installer/preview-voice.txt").read_text(encoding="utf8"))


if __name__ == "__main__":
    unittest.main()
