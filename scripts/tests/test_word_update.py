"""scripts/word-update.py: the file it makes, when it refuses, what it compares and what it leaves
behind. A stand-in signs, checks and tests here, so no key and no engine is needed."""
import contextlib
import copy
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import textwrap
import unittest
from unittest import mock
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("word_update", ROOT / "scripts/word-update.py")
update = importlib.util.module_from_spec(spec)
spec.loader.exec_module(update)

KEYS = ["A" * 43 + "=", "B" * 43 + "="]
SPELLING_FILE = {"schema": 1, "spellings": {"haina": ["हैन"], "pani": ["पनि", "पानी"]}, "forms": {"khutama": ["खुट्टामा"]}}
MANIFEST = {"id": "pack-1", "sha256": "0", "sources": {update.SPELLINGS: "1", "data/sources/cmudict.dict": "2"}}


def fake_sign(root, account, data):
    return f"NEPTYPE-WORDS {account:<88}\n".encode() + data


def fake_inspect(root, files):
    """Reads what fake_sign wrote: the account is the key."""
    found = []
    for file in files:
        first, data = file.read_bytes().split(b"\n", 1)
        account = first.decode().split()[1]
        if account not in ("main", "backup"):
            found.append({"refused": "not signed with an accepted key"})
        else:
            found.append({"revision": json.loads(data)["revision"], "key": ["main", "backup"].index(account)})
    return found


class Repository(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.data = self.root / "engine/data"
        self.data.mkdir(parents=True)
        self.write("common-spelling-preferences.json", json.dumps(SPELLING_FILE, ensure_ascii=False))
        self.write("english-everyday-words.txt", "# Words\nnetflix\nwifi\n")
        self.write("english-or-nepali-words.txt", "din\nman\n")
        self.write("non-nepali-words.txt", "अपन\n")
        self.write("nepali-keep-words.txt", "binod\nsita\n")
        self.write("trusted-words.tsv", "घर\t5\n")
        self.write("manifest.json", json.dumps(MANIFEST))
        self.write("word-update.json", '{"compatibility":1,"revision":0}\n')
        self.write("word-update-keys.txt", "# Keys\n" + "\n".join(KEYS) + "\n")
        self.write("word-update-roman.tsv", "# Roman\nअपने\tapane\n")
        self.git("init", "-q")
        self.commit()
        self.tested = []

    def write(self, name, text):
        (self.data / name).write_text(text, encoding="utf8")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.root), "-c", "user.name=Test", "-c", "user.email=test@example.com",
                               "-c", "commit.gpgsign=false", *args], check=True, capture_output=True, text=True).stdout

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "Change", "--allow-empty")

    def publish(self, account="main", problems=()):
        def test(root, work, file, revision, newest, changed, roman):
            self.tested.append((revision, changed))
            return list(problems)
        printed = io.StringIO()
        with contextlib.redirect_stdout(printed):
            update.publish(self.root, account, signing_key=lambda root, account: ["main", "backup"].index(account),
                           sign=fake_sign, inspect=fake_inspect, build=lambda root: None, test=test)
        return printed.getvalue()

    def refused(self, text, **options):
        before = self.git("status", "--porcelain")
        with self.assertRaises(update.Stop) as stop:
            self.publish(**options)
        self.assertIn(text, str(stop.exception))
        self.assertEqual(self.git("status", "--porcelain"), before, "nothing is left behind")

    def fix(self, name="common-spelling-preferences.json", text=None):
        self.fixes = getattr(self, "fixes", 0) + 1
        if text is None:
            lists = copy.deepcopy(SPELLING_FILE)
            lists["spellings"]["haina"] = ["होइन", "हैन"][: 1 + self.fixes % 2] + ["छ"] * (self.fixes // 2)
            text = json.dumps(lists, ensure_ascii=False)
            manifest = copy.deepcopy(MANIFEST)
            manifest["sources"][update.SPELLINGS] = f"digest {self.fixes}"
            self.write("manifest.json", json.dumps(manifest))
        self.write(name, text)
        self.commit()

    def published(self):
        folder = self.root / "data/word-updates/v1"
        return [update.number(f) for f in update.word_files(folder)], json.loads((folder / "latest.json").read_text())["revision"]

    def test_the_same_lists_give_the_same_bytes(self):
        lists = update.read_lists(self.root)
        shuffled = {name: dict(reversed(lists[name].items())) if isinstance(lists[name], dict) else lists[name] for name in reversed(lists)}
        first = update.content(lists, 1, 3, "2027-01-10")
        self.assertEqual(first, update.content(shuffled, 1, 3, "2027-01-10"))
        self.assertNotIn(b"\n", first)
        self.assertEqual(json.loads(first)["english_everyday"], ["netflix", "wifi"])

    def test_a_publication(self):
        self.publish()
        self.assertEqual(self.published(), ([1], 1))
        self.assertEqual(self.tested, [(1, [])])
        now = update.built_in(self.root)
        self.assertEqual((now["revision"], now["compatibility"]), (1, 1))
        self.assertIn("1 word files are valid", update.check(self.root, fake_inspect))
        self.commit()
        self.fix()
        self.publish()
        self.assertEqual(self.published(), ([1, 2], 2))
        self.assertEqual(self.tested[-1], (2, [("spellings", "haina")]))

    def test_uncommitted_lists_are_refused(self):
        self.write("nepali-keep-words.txt", "binod\n")
        self.refused("uncommitted changes")
        self.commit()
        baseline = self.root / "evaluation/verify/baseline"
        baseline.mkdir(parents=True)
        (baseline / "realtext.tsv").write_text("case\t0\t0\n")
        self.refused("uncommitted changes")
        self.assertEqual(self.tested, [])

    def test_unchanged_lists_are_refused_unless_the_other_key_takes_over(self):
        self.publish()
        self.commit()
        self.refused("nothing to publish")
        self.publish(account="backup")
        self.assertEqual(self.published(), ([1, 2], 2))
        self.assertEqual(len(self.tested), 2, "the same lists are still tested")

    def test_a_failed_test_leaves_nothing(self):
        self.refused("Android 1.0: haina", problems=["Android 1.0: haina"])
        self.assertFalse((self.root / "data/word-updates").exists())

    def test_a_file_the_engine_refuses_leaves_nothing(self):
        def broken(root, account, data):
            return fake_sign(root, "someone", data)
        with self.assertRaises(update.Stop), contextlib.redirect_stdout(io.StringIO()):
            update.publish(self.root, "main", signing_key=lambda *_: 0, sign=broken, inspect=fake_inspect,
                           build=lambda root: None, test=lambda *_: self.fail("not reached"))
        self.assertFalse((self.root / "data/word-updates").exists())

    def test_a_write_that_fails_is_undone(self):
        self.publish()
        self.commit()
        folder = self.root / "data/word-updates/v1"
        with self.assertRaises(OSError):
            update.write_all(self.root, {folder / "words-2.txt": b"new", folder / "latest.json": b"new", folder: b"a folder cannot be written"})
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_the_eleventh_file_goes(self):
        for _ in range(11):
            self.fix()
            self.publish()
            self.commit()
        self.assertEqual(self.published(), (list(range(2, 12)), 11))

    def test_a_revision_is_never_used_again(self):
        other = self.root / "data/word-updates/v2"
        other.mkdir(parents=True)
        (other / "words-7.txt").write_text("a later format")
        self.commit()
        self.publish()
        self.assertEqual(self.published(), ([8], 8))

    def test_a_word_without_a_roman_spelling_is_refused(self):
        self.publish()
        self.commit()
        self.fix("non-nepali-words.txt", "अछि\nअपन\nअपने\n")
        self.refused("word-update-roman.tsv for: अछि")
        self.fix("non-nepali-words.txt", "अपन\nअपने\n")
        self.publish()

    def warning(self, name=None, text=None):
        self.publish()
        self.commit()
        self.fix()
        if name:
            self.fix(name, text)
        return self.publish()

    def test_a_spelling_fix_does_not_warn(self):
        self.assertNotIn("Warning", self.warning())

    def test_a_new_everyday_word_warns(self):
        printed = self.warning("english-everyday-words.txt", "netflix\nspotify\nwifi\n")
        self.assertIn("only after a release: spotify", printed)

    def test_other_engine_data_warns(self):
        self.assertIn("engine/data/trusted-words.tsv", self.warning("trusted-words.tsv", "घर\t6\n"))

    def test_a_changed_pack_warns(self):
        self.assertIn("engine/data/manifest.json", self.warning("manifest.json", json.dumps({**MANIFEST, "id": "pack-2"})))

    # check, as CI runs it

    def check_fails(self, text):
        with self.assertRaises(update.Stop) as stop:
            update.check(self.root, fake_inspect)
        self.assertIn(text, str(stop.exception))

    def test_nothing_published_yet_passes(self):
        self.assertEqual(update.check(self.root, fake_inspect), "No word update is published yet.")
        self.write("word-update.json", '{"compatibility":1,"revision":1}')
        self.check_fails("has no word file")

    def test_revision_0_before_the_first_word_file(self):
        folder = self.root / "data/word-updates/v1"
        folder.mkdir(parents=True)
        (folder / "latest.json").write_text('{"revision": 1}')
        self.check_fails("has no word file")
        (folder / "latest.json").write_text('{"revision": 0}')
        self.assertEqual(update.check(self.root, fake_inspect), "No word update is published yet.")
        self.commit()
        self.publish()
        self.assertEqual(self.published(), ([1], 1))

    def test_a_refused_file_fails(self):
        self.publish()
        file = self.root / "data/word-updates/v1/words-1.txt"
        file.write_bytes(file.read_bytes().replace(b"main  ", b"other ", 1))
        self.check_fails("words-1.txt is refused")

    def test_a_forgotten_revision_fails(self):
        self.publish()
        self.write("word-update.json", '{"compatibility":1,"revision":0}')
        self.check_fails("says revision 0")

    def test_a_wrong_name_or_latest_fails(self):
        self.publish()
        folder = self.root / "data/word-updates/v1"
        (folder / "latest.json").write_text('{"revision":2}')
        self.check_fails("latest.json")
        (folder / "words-1.txt").rename(folder / "words-2.txt")
        self.check_fails("holds revision 1")

    # Sparkle's tools

    def tools(self, key="", signature="", leave=0):
        folder = self.root / "sparkle"
        folder.mkdir(exist_ok=True)
        (folder / "generate_keys").write_text(f'#!/bin/bash\n[ "$1 $2 $3" = "--account words -p" ] || exit 9\necho "{key}"\nexit {leave}\n')
        (folder / "sign_update").write_text(f'#!/bin/bash\n[ "$1 $2 $3" = "--account words -p" ] || exit 9\necho "{signature}"\n')
        for tool in folder.iterdir():
            tool.chmod(0o755)
        os.environ["SPARKLE_BIN"] = str(folder)
        self.addCleanup(os.environ.pop, "SPARKLE_BIN", None)

    @unittest.skipIf(os.name == "nt", "publishing runs on the maintainer's Mac")
    def test_the_keychain_key_must_be_a_committed_one(self):
        for key, index in zip(KEYS, (0, 1)):
            self.tools(key)
            self.assertEqual(update.signing_key(self.root, "words"), index)
        self.tools("C" * 43 + "=")
        with self.assertRaisesRegex(update.Stop, "not one of the keys"):
            update.signing_key(self.root, "words")
        self.tools("", leave=1)
        with self.assertRaisesRegex(update.Stop, "signing key is missing"):
            update.signing_key(self.root, "words")
        os.environ["SPARKLE_BIN"] = str(self.root / "nowhere")
        with self.assertRaisesRegex(update.Stop, "tools are missing"):
            update.signing_key(self.root, "words")

    @unittest.skipIf(os.name == "nt", "publishing runs on the maintainer's Mac")
    def test_a_signature_becomes_the_first_line(self):
        self.tools(signature="C" * 86 + "==")
        self.assertEqual(update.sign(self.root, "words", b"{}"), b"NEPTYPE-WORDS " + b"C" * 86 + b"==\n{}")
        self.tools(signature="an error")
        with self.assertRaisesRegex(update.Stop, "Signing failed"):
            update.sign(self.root, "words", b"{}")

    # Private dictionary files

    def test_a_private_file_with_the_wrong_fingerprint_is_not_used(self):
        source, cache = self.root / "source", self.root / "cache"
        (source / "engine/data").mkdir(parents=True)
        (self.root / "data/compiled").mkdir(parents=True)
        right, wrong, absent = update.PRIVATE
        for name in (right, wrong):
            (self.root / name).write_text(name)
        sources = {right: update.digest(self.root / right), wrong: "0" * 64, absent: "1" * 64}
        (source / update.MANIFEST).write_text(json.dumps({"sources": sources}))
        update.link_private(self.root, source, cache)
        self.assertEqual([(source / name).exists() for name in update.PRIVATE], [True, False, False])
        # The checkout moves on to a newer file; the release keeps its own.
        (self.root / right).write_text("newer")
        update.link_private(self.root, source, cache)
        self.assertEqual((source / right).read_text(), right)


class Comparison(unittest.TestCase):
    """The rules, with recorded results."""
    ROMAN = {"अपन": ["apan"]}

    def results(self, **cases):
        return {"results": {"realtext|mixed": {key: [code, f"{key}-{code}"] for key, code in cases.items()}}}

    def worse(self, before, after, baseline=None):
        accepted = {"realtext|mixed": {"case": baseline}} if baseline else {}
        return [row[1] for row in update.worse(self.results(case=before), self.results(case=after), accepted)]

    def test_a_case_that_got_worse_fails(self):
        for before, after in (("1", "2"), ("1", "0"), ("3", "0"), ("t", "0")):
            self.assertEqual(self.worse(before, after), ["case"], (before, after))
            self.assertEqual(self.worse(before, after, baseline="1"), ["case"])
        for before, after in (("1", "1"), ("2", "4"), ("0", "1"), ("0", "0"), ("2", "1")):
            self.assertEqual(self.worse(before, after), [], (before, after))

    def test_a_case_the_current_baseline_accepts_passes(self):
        self.assertEqual(self.worse("1", "2", baseline="3"), [])
        self.assertEqual(self.worse("1", "2", baseline="0"), [])
        self.assertEqual(self.worse("1", "0", baseline="2"), ["case"])

    def test_a_case_that_is_gone_counts_as_missing(self):
        self.assertEqual(len(update.worse(self.results(case="1"), self.results(), {})), 1)

    def test_autocorrect_has_no_exception(self):
        def check(right, correction, benchmark=()):
            return {"results": [{"case": "sita|1", "right": right, "correction": correction}], "benchmark": list(benchmark)}
        self.assertEqual(update.worse_corrections(check(True, None), check(False, "site")), [("sita|1", None, "site")])
        self.assertEqual(update.worse_corrections(check(False, "site"), check(False, "site")), [])
        self.assertEqual(update.worse_corrections(check(True, None), check(True, None, [["mero", "metro"]])), [("mero", None, "metro")])

    def compare(self, name, entry, change):
        """The differences when a release answers one question about `entry` in another way."""
        changed = [(name, entry)]
        current = {("offered", text): [["क", "ख"], ["क", "ख"]] for text in (entry, "apan")}
        current |= {("sentence", s.format(entry)): "same" for s in update.SENTENCES} | {("correction", entry): [None, None]}
        self.assertEqual(update.differences(changed, self.ROMAN, current, dict(current)), [])
        return len(update.differences(changed, self.ROMAN, current, {**current, **change}))

    def test_each_list_is_compared_on_what_it_decides(self):
        other_first = [["ख", "क"], ["क", "ख"]]
        for name in ("spellings", "forms", "english_everyday", "english_or_nepali"):
            self.assertEqual(self.compare(name, "haina", {("offered", "haina"): other_first}), 1, name)
            self.assertEqual(self.compare(name, "haina", {("offered", "haina"): [["क"], ["क", "ग"]]}), 0, "later choices may differ")
        for name in ("english_everyday", "english_or_nepali"):
            self.assertEqual(self.compare(name, "din", {("sentence", update.SENTENCES[1].format("din")): "other"}), 1, name)
        self.assertEqual(self.compare("nepali_keep", "sita", {("correction", "sita"): [None, "site"]}), 1)
        self.assertEqual(self.compare("non_nepali", "अपन", {("offered", "apan"): other_first}), 1)
        self.assertEqual(self.compare("non_nepali", "अपन", {("offered", "apan"): [["क", "ख", "अपन"], ["क", "ख"]]}), 1, "offered at all")

    def test_a_spelling_no_longer_offered_is_listed(self):
        before = {("offered", "haina"): [["हैन", "होइन"], ["हैन"]], ("sentence", "x"): "y"}
        after = {("offered", "haina"): [["हैन"], ["हैन", "छैन"]], ("sentence", "x"): "z"}
        self.assertEqual(update.no_longer_offered(before, after), [("haina", "होइन")])

    def test_changes_cover_added_changed_and_removed_entries(self):
        old = {"spellings": {"a": ["क"], "b": ["ख"]}, "forms": {}, "english_everyday": ["wifi"], "english_or_nepali": [], "non_nepali": [], "nepali_keep": ["sita"]}
        new = {**old, "spellings": {"a": ["ग"], "c": ["घ"]}, "english_everyday": ["netflix", "wifi"], "nepali_keep": []}
        self.assertEqual(update.changes(old, new), [("spellings", "a"), ("spellings", "b"), ("spellings", "c"), ("english_everyday", "netflix"), ("nepali_keep", "sita")])

    def test_a_skipped_set_stops_the_release(self):
        with tempfile.TemporaryDirectory() as folder:
            script = Path(folder) / "check.py"
            script.write_text("import sys, pathlib; pathlib.Path(sys.argv[2]).write_text('{\"skipped\": [\"typos\"]}')")
            with self.assertRaisesRegex(update.Stop, "skipped typos"):
                update.evaluate(script, "library", Path(folder) / "results.json")
            script.write_text("raise SystemExit('refused')")
            with self.assertRaisesRegex(update.Stop, "did not finish.*refused"):
                update.evaluate(script, "library", Path(folder) / "results.json")


class Releases(unittest.TestCase):
    """The step that runs the current engine and the listed releases, with stand-ins for engines."""
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.add("engine/data/word-update.json", '{"compatibility":1,"revision":5}')
        self.add("engine/data/word-update-releases.json", json.dumps([
            {"name": name, "commit": name.lower(), "compatibility": compatibility} for name, compatibility in (("Mac", 1), ("Linux", 1), ("Old", 0))]))
        self.add("evaluation/verify/baseline/realtext.tsv", "case\t1\t1\n")
        for name in ("verify.py", "cases.tsv"):
            self.add("evaluation/english-autocorrect/" + name, "")
        self.has = {"mac": 5, "linux": 3}   # the revision built into each release
        self.refuses, self.answers, self.revisions = set(), {}, {}
        self.label = "realtext|mixed"

    def add(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def run_step(self):
        saved, printed = {}, io.StringIO()

        def build_release(root, release, cache):
            source = self.root / release["commit"]
            self.add(f"{release['commit']}/engine/data/word-update.json", json.dumps({"compatibility": 1, "revision": self.has[release["commit"]]}))
            return source, source / "library"

        def keep_file(library, folder, file):
            name = library.parent.name
            if name in self.refuses:
                raise update.Stop(f"{library} refuses the word file.")
            if update.number(file) <= self.has.get(name, 5):
                raise update.Stop(f"{library} says the word file is not newer than its own words.")
            saved[folder] = update.number(file)

        def ask(library, folder, questions, revision):
            name = library.parent.name
            used = self.revisions.get(name) or saved.get(folder) or self.has[name]
            if used != revision:
                raise update.Stop(f"{library} uses word revision {used}, not {revision}.")
            first = self.answers.get(name, "छैन") if used == 6 else "हैन"
            return {tuple(question): [[first], [first]] for question in questions}

        def evaluate(script, library, results, words=None, extra=()):
            value = {"results": [], "benchmark": []} if "autocorrect" in str(script) else {"results": {self.label: {"case": ["1", "छैन"]}}}
            results.write_text(json.dumps(value))
            return value, subprocess.CompletedProcess([], 0, "", "")

        work = Path(tempfile.mkdtemp(dir=self.root))
        with mock.patch.multiple(update, build_release=build_release, keep_file=keep_file, ask=ask, evaluate=evaluate,
                                 same_engine=lambda root, release: release["commit"]), contextlib.redirect_stdout(printed):
            problems = update.test_everything(self.root, work, Path("words-6.txt"), 6, Path("words-5.txt"),
                                              [("spellings", "haina")], {}, self.root / "cache")
        return problems, printed.getvalue()

    def test_a_release_with_the_last_update_built_in_is_tested_too(self):
        problems, printed = self.run_step()
        self.assertEqual(problems, [])
        for name in ("Mac", "Linux"):
            self.assertIn(f"{name} no longer offers हैन for haina", printed)
        self.assertNotIn("Old", printed, "another compatibility number")

    def test_a_release_that_refuses_the_file_fails(self):
        self.refuses = {"linux"}
        problems, _ = self.run_step()
        self.assertEqual(len(problems), 1)
        self.assertRegex(problems[0], "^Linux: .* refuses the word file")

    def test_a_release_on_other_words_fails(self):
        self.revisions = {"mac": 4}
        problems, _ = self.run_step()
        self.assertEqual(len(problems), 1)
        self.assertRegex(problems[0], "^Mac: .* uses word revision 4, not 6")

    def test_a_difference_fails_unless_it_was_reviewed(self):
        self.answers = {"linux": "होइन"}
        problems, _ = self.run_step()
        self.assertEqual(len(problems), 1)
        self.assertIn("Linux: haina (spellings: haina)", problems[0])
        self.add("engine/data/word-update-differences.tsv", "Linux\tspellings\thaina\tReviewed\n")
        self.assertEqual(self.run_step()[0], [])

    def test_a_set_without_a_baseline_stops_everything(self):
        self.label = "typos|mixed"
        with self.assertRaisesRegex(update.Stop, "no baseline for typos"):
            self.run_step()


ENGINE = '''
    import os
    from pathlib import Path
    class Engine:
        dictionary_id = "0" * 64
        def __init__(self, words=None):
            self.words, folder = words, Path(__file__).parent
            # The process that starts the check always agrees; one worker may not.
            self.revision = 5
            if {wrong!r} == "all":
                self.revision = 0
            elif {wrong!r} == "one worker" and __import__("multiprocessing").parent_process():
                try:
                    os.close(os.open(folder / "taken", os.O_CREAT | os.O_EXCL)); self.revision = 0
                except FileExistsError: pass
        def words_revision(self): return self.revision
        def candidates(self, roman, mode): return [roman]
        def document(self, source, mode): return {{"output": source}}
        def close(self): pass
'''


class CheckProcesses(unittest.TestCase):
    """verify.py --words stops, without results, when any process uses other words."""
    def run_check(self, wrong):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in ("evaluation/verify/data/nepalipi-v1.1.0", "evaluation/realtext", "shared/python", "engine/data", "words"):
                (root / name).mkdir(parents=True)
            (root / "evaluation/verify/verify.py").write_bytes((ROOT / "evaluation/verify/verify.py").read_bytes())
            for name in ("sentence-cases.json", "word-cases.json"):
                (root / "evaluation/verify/data/nepalipi-v1.1.0" / name).write_text('{"cases": []}')
            words = ["".join(chr(97 + n // 26 ** i % 26) for i in range(3)) for n in range(4000)]
            (root / "engine/data/english-common-words.txt").write_text("\n".join(words))
            (root / "engine/data/english-nepali.tsv").write_text("")
            (root / "words/words.txt").write_text('NEPTYPE-WORDS x\n{"revision":5}')
            (root / "shared/python/neptype_engine.py").write_text(textwrap.dedent(ENGINE.format(wrong=wrong)))
            results = root / "results.json"
            done = subprocess.run([os.sys.executable, str(root / "evaluation/verify/verify.py"), "--words", str(root / "words"),
                                   "--results", str(results), "--workers", "2"], capture_output=True, text=True, timeout=60)
            return done, json.loads(results.read_text()) if results.exists() else None

    def test_every_process_on_the_right_words(self):
        done, results = self.run_check("none")
        self.assertIsNotNone(results, done.stderr)
        self.assertEqual((results["revision"], results["skipped"]), (5, ["reviewed", "variants", "typos"]))

    def test_a_refused_file(self):
        done, results = self.run_check("all")
        self.assertEqual((done.returncode, results), (1, None))
        self.assertIn("uses word revision 0, not 5", done.stderr)

    def test_one_worker_on_the_built_in_words(self):
        done, results = self.run_check("one worker")
        self.assertEqual((done.returncode, results), (1, None))
        self.assertIn("uses word revision 0, not 5", done.stderr)


if __name__ == "__main__":
    unittest.main()
