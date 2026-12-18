import importlib.util
import unittest
from pathlib import Path

PATH = Path(__file__).resolve().parents[1] / "check-spec.py"
SPEC = importlib.util.spec_from_file_location("check_spec", PATH)
check_spec = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(check_spec)


class CheckSpecTests(unittest.TestCase):
    def test_counts_only_app_code(self):
        numstat = "\0".join([
            "120\t3\tengine/src/core.rs",
            "30\t0\tplatforms/ios/Keyboard View.swift",
            "500\t0\tplatforms/windows/tests/probe.py",
            "900\t0\tlanding-page/content/articles/a.json",
            "400\t0\tengine/data/words.rs",
            "-\t-\tlanding-page/assets/icon.png",
        ]) + "\0"
        self.assertEqual(check_spec.added_code_lines(numstat), 150)

    def test_finds_active_and_archived_changes(self):
        active = ["openspec/changes/add-digits/proposal.md", "openspec/changes/add-digits/tasks.md"]
        archived = ["openspec/changes/archive/2026-12-18-add-digits/proposal.md"]
        self.assertEqual(check_spec.touched_changes(active), (["add-digits"], True))
        self.assertEqual(check_spec.touched_changes(archived), ([], True))
        self.assertEqual(check_spec.touched_changes(["openspec/changes/archive/.gitkeep"]), ([], False))


if __name__ == "__main__":
    unittest.main()
