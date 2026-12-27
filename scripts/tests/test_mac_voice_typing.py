"""Voice typing in a built Mac app, with the real library and model.

Needs a build with voice typing: NEPTYPE_MAC_APP names it and NEPTYPE_VOICE is 1. The same
recordings go through the input method in the app and through the core's own runner."""
import json
import os
import plistlib
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = os.environ.get("NEPTYPE_MAC_APP")
BINARY = "Contents/Resources/Input Methods/NepType Input.app/Contents/MacOS/NepTypeInput"
STAGE = ROOT / "build/voice-runtime"
# Intel runs under Rosetta on Apple silicon; an Intel Mac runs its own slice only.
SLICES = {"arm64": "aarch64-apple-darwin", "x86_64": "x86_64-apple-darwin"}


def runs(arch):
    return subprocess.run(["arch", f"-{arch}", "/usr/bin/true"], capture_output=True).returncode == 0


def call(*command):
    return subprocess.run([str(part) for part in command], capture_output=True, text=True, timeout=300)


@unittest.skipUnless(os.environ.get("NEPTYPE_VOICE") == "1" and APP, "needs a build with voice typing")
class BuiltVoiceTyping(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.binary = Path(APP) / BINARY

        # A local build has this Mac's slice only, a release both.
        cls.slices = [arch for arch in call("lipo", "-archs", cls.binary).stdout.split() if runs(arch)]
        if not cls.slices:
            raise AssertionError("no slice of the app runs on this Mac")
        info = plistlib.loads((cls.binary.parents[1] / "Info.plist").read_bytes())
        cls.offered = [arch for arch in cls.slices if arch in info["NepTypeVoiceArchitectures"]]

    def test_every_check_of_the_input_method_passes(self):
        for arch in self.slices:
            with self.subTest(arch=arch):
                done = call("arch", f"-{arch}", self.binary, "--voice-check")
                self.assertEqual(done.returncode, 0, done.stdout[-3000:] + done.stderr[-500:])

    def test_the_bundled_model_loads_where_voice_typing_is_on(self):
        for arch in self.slices:
            with self.subTest(arch=arch):
                done = call("arch", f"-{arch}", self.binary, "--voice-check", "--require-model")
                self.assertEqual(done.returncode, 0 if arch in self.offered else 3, done.stdout + done.stderr[-500:])

    def test_the_app_hears_what_the_core_hears(self):
        sys.path.insert(0, str(ROOT / "evaluation/voice"))
        import clips
        pinned = json.loads((ROOT / "evaluation/voice/manifest.json").read_text(encoding="utf8"))["fleurs"]
        paths = list(clips.fetch_fleurs(pinned).values())[:3]
        for arch in self.offered:
            with self.subTest(arch=arch):
                target = SLICES[arch]
                built = call("cargo", "build", "--locked", "--release", "--manifest-path", ROOT / "voice/Cargo.toml", "--target", target, "--bin", "neptype-voice-runner")
                self.assertEqual(built.returncode, 0, built.stderr[-1500:])
                runtime = STAGE / target / "libcactus.dylib"
                runner = [ROOT / "voice/target" / target / "release/neptype-voice-runner", "--model", STAGE / "voice-model.bin", "--continuous",
                          *(["--runtime", runtime] if runtime.is_file() else [])]
                expected = call(*runner, *paths)
                self.assertEqual(expected.returncode, 0, expected.stderr)
                lines = expected.stdout.splitlines()[1:]
                self.assertEqual(len(lines), len(paths))
                for path, line in zip(paths, lines):
                    phrases = [phrase["text"] for phrase in json.loads(line)["phrases"]]
                    self.assertTrue(any(phrases), path.name)
                    done = call("arch", f"-{arch}", self.binary, "--voice-check", "--transcribe", path)
                    self.assertEqual(done.returncode, 0, done.stderr[-500:])
                    self.assertEqual(done.stdout.splitlines(), phrases, path.name)
                    # What was said is the answer of this check, and stands nowhere else.
                    self.assertNotIn(phrases[0], done.stderr)

    def test_what_was_said_is_in_no_log(self):
        # The phrase of the input method's own check that nothing is stored.
        said = "अनौठोपरीक्षणवाक्य"
        self.assertIn(said, (ROOT / "Sources/NepTypeInput/VoiceCheck.swift").read_text(encoding="utf8"))
        done = call(self.binary, "--voice-check")
        self.assertEqual(done.returncode, 0)
        log = call("log", "show", "--last", "2m", "--info", "--debug", "--style", "compact", "--predicate", 'process == "NepTypeInput"')
        self.assertEqual(log.returncode, 0, log.stderr[-500:])
        self.assertNotIn(said, log.stdout + done.stdout + done.stderr)


if __name__ == "__main__":
    unittest.main()
