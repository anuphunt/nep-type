"""Voice typing in the Mac builds: which form is built, what stops a release, what a bundle holds.

The release script runs in a throwaway folder with stand-in tools: nothing is signed or sent.
A built app is checked when NEPTYPE_MAC_APP names it and NEPTYPE_VOICE says its form.
"""
import json
import os
import platform
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHECK = ROOT / "scripts/check-mac-bundle.py"
MODEL = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))["model"]
MAC = platform.system() == "Darwin"
INPUT = "Contents/Resources/Input Methods/NepType Input.app"
APP = os.environ.get("NEPTYPE_MAC_APP")


def write(path, text, executable=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf8")
    if executable:
        path.chmod(0o755)


class OneSourceOfTheModel(unittest.TestCase):
    def test_model_name_size_and_hash_are_only_in_the_manifest(self):
        values = [MODEL["id"], MODEL["revision"], str(MODEL["file"]["size"]), MODEL["file"]["sha256"]]
        folders = [ROOT / "Sources", ROOT / "scripts", ROOT / "platforms/mac"]
        files = [ROOT / "Package.swift", *(path for folder in folders for path in folder.rglob("*") if path.is_file() and "__pycache__" not in path.parts)]
        for path in files:
            data = path.read_bytes()
            for value in values:
                self.assertNotIn(value.encode(), data, path.relative_to(ROOT))


@unittest.skipUnless(MAC, "needs macOS")
class Scripts(unittest.TestCase):
    """A copy of the scripts, in a folder where every tool they call is a stand-in."""

    def setUp(self):
        holder = tempfile.TemporaryDirectory()
        self.addCleanup(holder.cleanup)
        self.root = Path(holder.name).resolve()
        for name in ("mac-voice.sh", "build.sh", "build-input-source.sh", "package-mac.sh", "check-mac-bundle.py"):
            (self.root / "scripts").mkdir(exist_ok=True)
            shutil.copy(ROOT / "scripts" / name, self.root / "scripts" / name)
        for name in ("voice/vendor/manifest.json", "platforms/mac/NepTypeInput.entitlements", "platforms/mac/sparkle-public-key.txt"):
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, self.root / name)
        self.log = self.root / "log.txt"
        self.log.touch()
        self.tool("swift", "exit 9")
        self.tool("codesign")
        self.tool("spctl")
        self.tool("git", "echo 0000")
        self.tool("hdiutil", 'for last; do :; done; [ "$1" != create ] || echo image > "$last"')
        self.tool("xcrun", '''case "$*" in
  "lipo -create"*) for last; do :; done; cat "$3" > "$last";;
  "lipo -archs"*) echo "arm64 x86_64";;
  vtool*) echo "  minos 13.0";;
  "notarytool submit"*) echo '{"status":"Accepted","id":"stand-in"}';;
esac''')
        for name in ("build-apple-engine.sh", "build-apple-voice.sh"):
            self.script(name)

    def tool(self, name, body=""):
        write(self.root / "bin" / name, f'#!/bin/bash\necho "{name} $*" >> "{self.log}"\n{body}\n', executable=True)

    def script(self, name, body=""):
        write(self.root / "scripts" / name, f'#!/bin/bash\necho "{name} NEPTYPE_VOICE=$NEPTYPE_VOICE" >> "{self.log}"\n{body}\n', executable=True)

    def run_script(self, name, voice=None, **more):
        environment = {key: value for key, value in os.environ.items() if not key.startswith("NEPTYPE_")}
        environment |= {"PATH": f"{self.root}/bin:{environment['PATH']}", "TMPDIR": str(self.root / "tmp"), "HOME": str(self.root)}
        environment |= {} if voice is None else {"NEPTYPE_VOICE": voice}
        (self.root / "tmp").mkdir(exist_ok=True)
        done = subprocess.run(["bash", self.root / "scripts" / name], env=environment | more, capture_output=True, text=True)
        return done.returncode, done.stdout + done.stderr

    def release(self, voice=None, model="", keys="", host="arm64"):
        """package-mac.sh with a build.sh that writes a small app. keys: extra Info.plist entries."""
        (self.root / "scripts/build.sh").unlink()
        copy_model = f'printf %s "{model}" > "$input/Contents/Resources/voice-model.bin"' if model else ":"
        self.script("build.sh", f'''mkdir -p build; rm -rf build/*.app
app=build/NepType.app; input="$app/{INPUT}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks/Sparkle.framework" "$input/Contents/MacOS" "$input/Contents/Resources"
printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>a</string><key>CFBundleShortVersionString</key><string>1</string><key>CFBundleVersion</key><string>1</string><key>SUFeedURL</key><string/><key>SUPublicEDKey</key><string/><key>SUEnableAutomaticChecks</key><true/><key>SUScheduledCheckInterval</key><integer>1</integer></dict></plist>' > "$app/Contents/Info.plist"
printf '<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>1</string><key>CFBundleVersion</key><string>1</string><key>NepTypeAppIdentifier</key><string>a</string>{keys}</dict></plist>' > "$input/Contents/Info.plist"
[ "$NEPTYPE_VOICE" = 1 ] || plutil -remove NepTypeAppIdentifier "$input/Contents/Info.plist"
echo app > "$app/Contents/MacOS/NepType"; echo input > "$input/Contents/MacOS/NepTypeInput"
{copy_model}
ditto "$input" "build/NepType Input.app"
sparkle="$NEPTYPE_BUILD_SCRATCH_PATH/artifacts/sparkle/Sparkle/bin"; mkdir -p "$sparkle"
printf '#!/bin/bash\\ntr -d "[:space:]" < "{self.root}/platforms/mac/sparkle-public-key.txt"\\n' > "$sparkle/generate_keys"
printf '#!/bin/bash\\necho signature\\n' > "$sparkle/sign_update"; chmod +x "$sparkle"/*''')
        with (self.root / "scripts/mac-voice.sh").open("a", encoding="utf8") as stream:
            stream.write(f"neptype_voice_host_architecture() {{ echo {host.split('-')[0]}; }}\n"
                         f"neptype_voice_runs_intel() {{ {'false' if host == 'arm64-alone' else 'true'}; }}\n")
        code, text = self.run_script("package-mac.sh", voice, NEPTYPE_MAC_SIGNING_IDENTITY="nobody", NEPTYPE_MAC_NOTARY_PROFILE="nobody")
        found = list(self.root.glob("build/releases/*/release.json"))
        return code, text, json.loads(found[0].read_text()) if found else None

    def fake_check(self, body):
        """Stands in for check-mac-bundle.py, whose own checks run on a built app below."""
        write(self.root / "scripts/check-mac-bundle.py", f"import sys\nprint(sys.argv[1:], file=open({str(self.log)!r}, 'a'))\n{body}\n")
        write(self.root / "scripts/check-voice-library.py", "")
        self.tool("swift", f'case "$*" in *--show-bin-path*) echo "{self.root}/plain";; esac')
        write(self.root / "plain/NepTypeInput", "input")

    def test_a_release_without_voice_typing(self):
        code, text, manifest = self.release("0")
        self.assertEqual(code, 0, text)
        self.assertIn("left out of this build", text)
        self.assertIs(manifest["voiceTyping"], False)
        self.assertNotIn("voiceModel", manifest)
        self.assertEqual(self.log.read_text().count("build.sh NEPTYPE_VOICE=0"), 2)
        self.assertNotIn("--entitlements platforms", self.log.read_text())

    def test_a_release_has_voice_typing_unless_turned_off(self):
        for voice in (None, "", "1"):
            with self.subTest(voice):
                self.setUp()
                self.release_with_voice_typing(voice)

    def release_with_voice_typing(self, voice):
        self.fake_check("if '--release' in sys.argv: print('model@revision')")
        code, text, manifest = self.release(voice)
        self.assertEqual(code, 0, text)
        self.assertIs(manifest["voiceTyping"], True)
        self.assertEqual(manifest["voiceModel"], "model@revision")
        log = self.log.read_text()
        self.assertEqual(log.count("build.sh NEPTYPE_VOICE=1"), 2)
        self.assertEqual(log.count("--entitlements platforms/mac/NepTypeInput.entitlements"), 1)
        self.assertLess(log.index("'--release'"), log.index("notarytool"))

    def test_a_release_without_voice_typing_stops_on_anything_left_of_it(self):
        for name, options in {"voice-model.bin": {"model": "x"}, "NSMicrophoneUsageDescription": {"keys": "<key>NSMicrophoneUsageDescription</key><string>x</string>"}}.items():
            with self.subTest(name):
                self.setUp()
                code, text, manifest = self.release("0", **options)
                self.assertNotEqual(code, 0)
                self.assertIn(name, text)
                self.assertIsNone(manifest)
                self.assertNotIn("notarytool", self.log.read_text())

    def test_a_failed_bundle_check_stops_before_notarization(self):
        self.fake_check("if '--release' in sys.argv: sys.exit('0 copies of voice-model.bin')")
        code, text, _ = self.release("1")
        self.assertNotEqual(code, 0)
        self.assertIn("0 copies of voice-model.bin", text)
        self.assertNotIn("notarytool", self.log.read_text())

    def test_a_release_with_voice_typing_needs_a_mac_that_runs_both_slices(self):
        for host in ("x86_64", "arm64-alone"):
            with self.subTest(host):
                self.setUp()
                code, text, _ = self.release("1", host=host)
                self.assertNotEqual(code, 0)
                self.assertIn("Apple silicon Mac with Rosetta", text)
                self.assertEqual(self.log.read_text(), "")
        self.setUp()
        self.assertEqual(self.release("0", host="x86_64")[0], 0, "a release without it needs neither")

    def test_other_values_stop_every_script(self):
        for name in ("build.sh", "build-input-source.sh", "package-mac.sh"):
            for value in ("2", "yes", "true"):
                code, text = self.run_script(name, value)
                self.assertNotEqual(code, 0)
                self.assertIn("NEPTYPE_VOICE", text)
        self.assertEqual(self.log.read_text(), "")

    def test_development_builds_include_voice_typing(self):
        for voice, says in {None: "in this build", "": "in this build", "1": "in this build", "0": "left out"}.items():
            _, text = self.run_script("build.sh", voice)  # the stand-in swift stops it
            self.assertIn(says, text)
            self.assertEqual("build-apple-voice.sh" in self.log.read_text(), voice != "0")
            self.log.write_text("")

    def test_a_file_that_is_not_the_pinned_one_stops_the_build(self):
        write(self.root / "scripts/fetch-voice-runtime.py", "import sys; sys.exit('voice-model.bin: not the pinned file')")
        code, text = self.run_script("build-input-source.sh")
        self.assertNotEqual(code, 0)
        self.assertIn("not the pinned file", text)
        self.assertNotIn("swift", self.log.read_text())
        self.assertFalse((self.root / "build").exists())

    def test_a_runtime_library_for_a_newer_macos_stops_the_build(self):
        write(self.root / "scripts/fetch-voice-runtime.py", "")
        self.tool("xcrun", 'case "$*" in "lipo -archs"*) echo x86_64;; vtool*) echo "    minos 14.0";; esac')
        code, text = self.run_script("build-input-source.sh")
        self.assertNotEqual(code, 0)
        self.assertRegex(text, r"libcactus\.dylib needs macOS 14\.0, but voice typing is offered from macOS 13\.0")
        self.assertNotIn("swift", self.log.read_text())

    def test_each_slice_of_a_release_is_run(self):
        self.tool("codesign", """printf 'TeamIdentifier=A\\nflags=0x10000(runtime)\\n' >&2""")
        for names, arm, intel, passes in ((["arm64"], "echo m", "exit 3", True), (["arm64"], "echo m", "echo m", False), (["arm64"], "echo m", "exit 1", False),
                                          (["arm64"], "exit 1", "exit 3", False), (["arm64", "x86_64"], "echo m", "echo m", True),
                                          (["arm64", "x86_64"], "echo m", "echo n", False), (["arm64", "x86_64"], "echo m", "exit 3", False)):
            with self.subTest(names=names, arm=arm, intel=intel):
                self.tool("arch", f'case "$1" in -arm64) {arm};; -x86_64) {intel};; esac')
                done = subprocess.run([sys.executable, "-c", f"import sys; sys.path.insert(0, {str(CHECK.parent)!r}); import importlib, pathlib; "
                                       f"importlib.import_module('check-mac-bundle').released(pathlib.Path('NepType Input.app'), [], {names!r})"],
                                      capture_output=True, text=True, env=os.environ | {"PATH": f"{self.root}/bin:{os.environ['PATH']}"})
                self.assertEqual((done.returncode == 0, done.stdout), (passes, "m\n" if passes else ""), done.stderr)

    def test_size_budget(self):
        for size, passes in ((5_999_000, True), (6_100_000, False)):
            for name, length in (("without", 1000), ("with", 1000 + size - 500_000), ("runtime", 500_000)):
                (self.root / name).write_bytes(bytes(length))
            done = subprocess.run([sys.executable, CHECK, "size", "--arch", "x86_64", "--with", self.root / "with", "--without", self.root / "without",
                                   "--runtime", self.root / "runtime"], capture_output=True, text=True, env=os.environ | {"PATH": f"{self.root}/bin:{os.environ['PATH']}"})
            self.assertEqual(done.returncode == 0, passes, done.stderr)


@unittest.skipUnless(MAC and APP, "needs a built app: NEPTYPE_MAC_APP and NEPTYPE_VOICE")
class BuiltApp(unittest.TestCase):
    def check(self, app, voice):
        done = subprocess.run([sys.executable, CHECK, "bundle", app, "--voice", voice], capture_output=True, text=True)
        return done.returncode == 0, done.stderr

    def test_the_app_is_what_its_form_says(self):
        voice = os.environ["NEPTYPE_VOICE"]
        passed, why = self.check(APP, voice)
        self.assertTrue(passed, why)
        self.assertFalse(self.check(APP, "0" if voice == "1" else "1")[0], "and not the other form")
        if voice == "1":  # until a real Intel Mac has been tested
            info = plistlib.loads((Path(APP) / INPUT / "Contents/Info.plist").read_bytes())
            self.assertEqual(info["NepTypeVoiceArchitectures"], ["arm64"])

    @unittest.skipUnless(os.environ.get("NEPTYPE_VOICE") == "1", "changes a build with voice typing")
    def test_each_missing_or_doubled_part_is_found(self):
        inside = f"{INPUT}/Contents"

        def edit(command, key, *value, app=False):
            return lambda copy: subprocess.run(["plutil", command, key, *value, copy / ("Contents/Info.plist" if app else f"{inside}/Info.plist")], check=True)

        def architectures(*names):
            return edit("-replace", "NepTypeVoiceArchitectures", "-json", json.dumps(names))

        def add_runtime(copy, folder):
            (copy / folder).mkdir(exist_ok=True)
            shutil.copy(ROOT / "build/voice-runtime/x86_64-apple-darwin/libcactus.dylib", copy / folder)

        changes = {
            "0 copies of voice-model.bin": lambda copy: (copy / inside / "Resources/voice-model.bin").unlink(),
            "2 copies of voice-model.bin": lambda copy: shutil.copy(copy / inside / "Resources/voice-model.bin", copy / "Contents/Resources"),
            "not the pinned model": lambda copy: (copy / inside / "Resources/voice-model.bin").write_bytes(b"other"),
            "not turned on for Apple silicon": architectures("x86_64"),
            "turns voice typing off on Intel": lambda copy: add_runtime(copy, "Contents/Frameworks"),
            # A build with voice typing on Intel.
            "0 copies of libcactus.dylib": architectures("arm64", "x86_64"),
            "2 copies of libcactus.dylib": lambda copy: (architectures("arm64", "x86_64")(copy), add_runtime(copy, "Contents/Frameworks"), add_runtime(copy, f"{inside}/Frameworks")),
            **{f"licence file {name}": lambda copy, name=name: (copy / inside / "Resources/Licenses" / name).unlink()
               for name in ("RUNTIME-LICENSE", "MODEL-LICENSE", "MODEL-NOTICE")},
            "no microphone usage description": edit("-remove", "NSMicrophoneUsageDescription"),
            "names another app": edit("-replace", "NepTypeAppIdentifier", "-string", "org.example.other"),
            "the app itself asks for the microphone": edit("-insert", "NSMicrophoneUsageDescription", "-string", "x", app=True),
        }
        for says, change in changes.items():
            with self.subTest(says), tempfile.TemporaryDirectory() as folder:
                copy = Path(folder) / "NepType.app"
                subprocess.run(["cp", "-Rc", APP, copy], check=True)  # a clone: no second copy on disk
                change(copy)
                passed, why = self.check(copy, "1")
                self.assertFalse(passed)
                self.assertIn(says, why)


if __name__ == "__main__":
    unittest.main()
