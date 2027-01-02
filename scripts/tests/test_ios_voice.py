"""scripts/check-ios-voice.py: the iPhone sources pass, and each planted fault is found."""
import importlib.util
import shutil
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("ios_voice", ROOT / "scripts/check-ios-voice.py")
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)


class Sources(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.ios = Path(folder.name) / "ios"
        shutil.copytree(ROOT / "platforms/ios", self.ios, ignore=shutil.ignore_patterns("voice-trial", "Resources", "*.gif", "Assets.xcassets", "last-results.json"))

    def plant(self, path, before, after):
        file = self.ios / path
        text = file.read_text(encoding="utf8")
        self.assertIn(before, text)
        file.write_text(text.replace(before, after, 1), encoding="utf8")

    def fails(self, saying):
        with self.assertRaises(SystemExit) as failure:
            check.check_source(self.ios)
        self.assertIn(saying, str(failure.exception))

    def test_the_sources_pass(self):
        check.check_source(self.ios)

    def test_a_network_call_in_the_keyboard(self):
        self.plant("NepTypeKeyboard/VoiceLink.swift", "import UIKit\n", "import UIKit\nfunc planted(_ url: URL) { URLSession.shared.dataTask(with: url).resume() }\n")
        self.fails("network or analytics code in the keyboard")

    def test_analytics_in_the_keyboard(self):
        self.plant("NepTypeKeyboard/VoiceKeyboard.swift", "import UIKit\n", "import UIKit\nfunc planted() { AppAnalytics.shared.flush() }\n")
        self.fails("network or analytics code in the keyboard")

    def test_word_updates_in_the_keyboard(self):
        for line in ("import BackgroundTasks", "func planted() { WordUpdates.shared.opened() }", "func planted() { BGTaskScheduler.shared.cancelAllTaskRequests() }"):
            with self.subTest(line):
                file = self.ios / "NepTypeKeyboard/VoiceLink.swift"
                before = file.read_text(encoding="utf8")
                file.write_text(line + "\n" + before, encoding="utf8")
                self.fails("network or analytics code in the keyboard")
                file.write_text(before, encoding="utf8")

    def test_word_updates_compiled_into_the_keyboard(self):
        self.plant("NepTypeMobile.xcodeproj/project.pbxproj", "D00000000000000000000002 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (",
                   "D00000000000000000000002 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A8000000000000000000D001, ")
        self.fails("WordUpdates.swift belongs to the app")

    def test_background_modes(self):
        for part, before, after, saying in (
                ("NepTypeMobile", "<string>fetch</string>", "", "the app's background modes"),
                ("NepTypeMobile", "<string>fetch</string>", "<string>fetch</string><string>location</string>", "the app's background modes"),
                ("NepTypeMobile", "IDENTIFIER).words</string>", "IDENTIFIER).words</string><string>other</string>", "only background task"),
                ("NepTypeKeyboard", "<dict>", "<dict><key>UIBackgroundModes</key><array><string>fetch</string></array>", "the keyboard has a background")):
            with self.subTest(after):
                file = self.ios / part / "Info.plist"
                text = file.read_text(encoding="utf8")
                self.plant(f"{part}/Info.plist", before, after)
                self.fails(saying)
                file.write_text(text, encoding="utf8")

    def test_text_that_is_logged_or_stored(self):
        for line in ("print(text)", 'NSLog("%@", text)', "try? text.write(to: url, atomically: true, encoding: .utf8)"):
            with self.subTest(line):
                file = self.ios / "NepTypeMobile/VoiceSessionModel.swift"
                before = file.read_text(encoding="utf8")
                file.write_text(before + f"\nfunc planted(_ text: String, _ url: URL) {{ {line} }}\n", encoding="utf8")
                self.fails("voice code logs or stores something")
                file.write_text(before, encoding="utf8")

    def test_a_copy_of_the_shared_code(self):
        shutil.copy(ROOT / "Sources/VoiceDictation/VoiceAudio.swift", self.ios / "NepTypeMobile/VoiceAudio.swift")
        self.fails("copies of the shared voice code")

    def test_different_defaults(self):
        self.plant("NepTypeMobile.xcodeproj/project.pbxproj", "NEPTYPE_VOICE_DEFAULT = 1;", "NEPTYPE_VOICE_DEFAULT = 0;")
        self.fails("NEPTYPE_VOICE_DEFAULT")

    def test_the_engine_for_tests(self):
        self.plant("NepTypeMobile.xcodeproj/project.pbxproj", "build/rust-apple/", "build/rust-apple-test-key/")
        self.fails("accepts the test key")

    def test_the_models_name(self):
        self.plant("NepTypeMobile/AppVoice.swift", "import", f"// {check.MODEL['id']}\nimport")
        self.fails("names the speech model")

    def test_another_analytics_value(self):
        self.plant("NepTypeMobile/Analytics.swift", '"over 60%"', '"over 61%"')
        self.fails("other values than the schema")

    def test_sound_in_the_privacy_file(self):
        self.plant("NepTypeMobile/PrivacyInfo.xcprivacy", "NSPrivacyCollectedDataTypeDeviceID", "NSPrivacyCollectedDataTypeAudioData")
        self.fails("says it collects sound")

    def test_background_tasks_in_a_program(self):
        self.assertTrue(check.NETWORK_LIBRARY.search("\t/System/Library/Frameworks/BackgroundTasks.framework/BackgroundTasks (compatibility"))
        self.assertFalse(check.NETWORK_LIBRARY.search("\t/System/Library/Frameworks/UIKit.framework/UIKit (compatibility"))

    def test_network_names_in_a_program(self):
        for name in ("_OBJC_CLASS_$_NSURLSession", "_connect", "_nw_connection_create", "_getaddrinfo", "_OBJC_CLASS_$_BGTaskScheduler", "_OBJC_CLASS_$_BGAppRefreshTaskRequest"):
            self.assertTrue(check.NETWORK_SYMBOL.fullmatch(name), name)
        for name in ("_OBJC_CLASS_$_NSURL", "_CFMessagePortSendRequest", "_objc_msgSend"):
            self.assertFalse(check.NETWORK_SYMBOL.fullmatch(name), name)


if __name__ == "__main__":
    unittest.main()
