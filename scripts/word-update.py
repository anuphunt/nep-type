#!/usr/bin/env python3
"""Make, test and check word updates: signed word lists that apps download between releases.

    python3 scripts/word-update.py publish   # on the Mac with the signing key: sign the committed lists,
                                             # test them with every released engine, and write the files
    python3 scripts/word-update.py check     # what CI runs on the files in data/word-updates
    python3 scripts/word-update.py build     # only print what would be signed

publish never commits, pushes or deploys. When it stops, nothing is left to publish.
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEEP = 10
ACCOUNT = "neptype-words"
SPELLINGS = "engine/data/common-spelling-preferences.json"
PLAIN = {"english_everyday": "english-everyday-words.txt", "english_or_nepali": "english-or-nepali-words.txt",
         "non_nepali": "non-nepali-words.txt", "nepali_keep": "nepali-keep-words.txt"}
LISTS = ("spellings", "forms", *PLAIN)
LIST_FILES = {SPELLINGS, *(f"engine/data/{name}" for name in PLAIN.values())}
BUILT_IN = "engine/data/word-update.json"
MANIFEST = "engine/data/manifest.json"
PRIVATE = ("data/compiled/roman-nepali-intentional.tsv.gz", "data/compiled/roman-nepali-reviewed.json",
           "data/compiled/roman-nepali-typos.tsv.gz")
# One fixed sentence of each language around a word that the sentence can decide.
SENTENCES = ("please send the {} today", "malai yo {} man paryo")


class Stop(Exception):
    """Why nothing was published."""


def digest(path):
    value = hashlib.sha256()
    with open(path, "rb") as stream:
        for part in iter(lambda: stream.read(1 << 20), b""):
            value.update(part)
    return value.hexdigest()


def rows(path):
    lines = path.read_text(encoding="utf8").splitlines() if path.exists() else []
    return [line.split("\t") for line in lines if line.strip() and not line.startswith("#")]


# ---------------------------------------------------------------- the content of a word file

def read_lists(root):
    data = json.loads((root / SPELLINGS).read_text(encoding="utf8"))
    lists = {"spellings": data["spellings"], "forms": data["forms"]}
    for name, file in PLAIN.items():
        lines = (root / "engine/data" / file).read_text(encoding="utf8").splitlines()
        lists[name] = [line for line in lines if line and not line.startswith("#")]
    return lists


def content(lists, compatibility, revision, published):
    """The signed part of a word file: one line with sorted keys, so the same lists give the same bytes."""
    value = {"compatibility": compatibility, "revision": revision, "published": published, "license": "MIT", **lists}
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf8")


def lists_in(file):
    value = json.loads(file.read_bytes().split(b"\n", 1)[1])
    return {name: value[name] for name in LISTS}


def built_in(root):
    return json.loads((root / BUILT_IN).read_text(encoding="utf8"))


def folder_for(root, compatibility):
    return root / "data/word-updates" / f"v{compatibility}"


def number(file):
    return int(file.stem.removeprefix("words-"))


def word_files(folder):
    return sorted((f for f in folder.glob("words-*.txt") if re.fullmatch(r"words-[1-9]\d*", f.stem)), key=number)


def next_revision(root):
    """Revisions count up in one sequence across all compatibility numbers and are never used again."""
    published = [number(f) for folder in (root / "data/word-updates").glob("v*") for f in word_files(folder)]
    return max([built_in(root)["revision"], *published]) + 1


# ---------------------------------------------------------------- outside programs

def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], check=True, capture_output=True, text=True).stdout


def sparkle(root):
    return Path(os.environ.get("SPARKLE_BIN") or root / ".build/artifacts/sparkle/Sparkle/bin")


def public_keys(root):
    lines = (root / "engine/data/word-update-keys.txt").read_text(encoding="utf8").splitlines()
    return [line.strip() for line in lines if line.strip() and not line.startswith("#")]


def signing_key(root, account):
    """Which committed key the Keychain holds under `account`: 0 for the main one, 1 for the backup."""
    tool = sparkle(root) / "generate_keys"
    if not tool.exists():
        raise Stop(f"Sparkle's tools are missing at {tool.parent}. Run swift build once, or set SPARKLE_BIN.")
    # -p only looks a key up. Without it the tool would make a new one.
    found = subprocess.run([str(tool), "--account", account, "-p"], capture_output=True, text=True)
    key = found.stdout.strip()
    if found.returncode or not key:
        raise Stop(f"The signing key is missing: this Keychain has none under the account {account}.")
    if key not in public_keys(root):
        raise Stop(f"The key under the account {account} is not one of the keys in engine/data/word-update-keys.txt.")
    return public_keys(root).index(key)


def sign(root, account, data):
    with tempfile.TemporaryDirectory() as folder:
        # Not .txt: sign_update may add a warning to files that look like release notes.
        file = Path(folder) / "content.bin"
        file.write_bytes(data)
        done = subprocess.run([str(sparkle(root) / "sign_update"), "--account", account, "-p", str(file)], capture_output=True, text=True)
        signature = done.stdout.strip()
        if done.returncode or not re.fullmatch(r"[A-Za-z0-9+/]{86}==", signature) or file.read_bytes() != data:
            raise Stop("Signing failed. " + done.stderr.strip())
    return b"NEPTYPE-WORDS " + signature.encode("ascii") + b"\n" + data


def inspect(root, files):
    """What the engine, built the way apps ship it, says about each file."""
    if not files:
        return []
    tool = root / "engine/target/release" / ("neptype-word-check.exe" if os.name == "nt" else "neptype-word-check")
    if not tool.exists():
        raise Stop("Build the engine first: cargo build --locked --release --manifest-path engine/Cargo.toml")
    done = subprocess.run([str(tool), *map(str, files)], capture_output=True, text=True, encoding="utf8")
    return [json.loads(line) for line in done.stdout.splitlines()]


# ---------------------------------------------------------------- check, for CI

def check(root, inspect=inspect):
    now = built_in(root)
    folder = folder_for(root, now["compatibility"])
    files, latest = word_files(folder), folder / "latest.json"
    if not files:
        # Before the first word file, revision 0 tells apps that there is nothing new.
        if now["revision"] or latest.exists() and json.loads(latest.read_text()) != {"revision": 0}:
            raise Stop(f"{folder.relative_to(root)} has no word file, but latest.json or the built-in revision names one.")
        return "No word update is published yet."
    answers = inspect(root, files)
    if len(answers) != len(files):
        raise Stop("The engine did not check every word file.")
    for file, found in zip(files, answers):
        if "refused" in found:
            raise Stop(f"{file.name} is refused: {found['refused']}")
        if found["revision"] != number(file):
            raise Stop(f"{file.name} holds revision {found['revision']}.")
    newest = number(files[-1])
    if not latest.exists() or json.loads(latest.read_text()) != {"revision": newest}:
        raise Stop(f"latest.json does not name revision {newest}, the newest file.")
    if now["revision"] != newest:
        raise Stop(f"{BUILT_IN} says revision {now['revision']}, but the newest word file is {newest}.")
    return f"{len(files)} word files are valid; revision {newest} is the newest."


# ---------------------------------------------------------------- what changed since the last publication

def changes(old, new):
    """[(list, entry)] for every entry added, changed or removed."""
    found = []
    for name in LISTS:
        if isinstance(new[name], dict):
            entries = {key for key in old[name].keys() | new[name].keys() if old[name].get(key) != new[name].get(key)}
        else:
            entries = set(old[name]) ^ set(new[name])
        found += [(name, entry) for entry in sorted(entries)]
    return found


def warnings(root, changed):
    """Changes since the last publication that reach people only with a release."""
    notes = []
    everyday = [entry for name, entry in changed if name == "english_everyday"]
    if everyday:
        notes.append("English mode suggests new everyday words, and drops removed ones, only after a release: " + ", ".join(everyday))
    since = built_in(root).get("commit")
    if not since:
        return notes
    try:
        files = git(root, "diff", "--name-only", since, "HEAD", "--", "engine/data").split()
        before = json.loads(git(root, "show", f"{since}:{MANIFEST}"))
    except subprocess.CalledProcessError:
        return [*notes, f"Commit {since} of the last word update is not here, so changes to other engine data are unknown."]

    def without_spellings(manifest):
        return {**manifest, "sources": {k: v for k, v in manifest["sources"].items() if k != SPELLINGS}}
    # Every spelling fix changes the manifest's digest of the spelling file, which means nothing here.
    if without_spellings(before) == without_spellings(json.loads((root / MANIFEST).read_text())):
        files = [file for file in files if file != MANIFEST]
    files = [file for file in files if file not in LIST_FILES and not Path(file).name.startswith("word-update")]
    if files:
        notes.append("Only a release brings these changes to people: " + ", ".join(files))
    return notes


# ---------------------------------------------------------------- asking one engine

def probe(library, words, questions):
    """Answers questions with `library` and the words saved in the folder `words`."""
    sys.path.insert(0, str(ROOT / "shared/python"))
    from neptype_engine import Engine
    engine = Engine(library=library, dictionaries=ROOT / "engine/data", words=words)

    def ask(question):
        kind, text = question
        if kind == "offered":
            return [engine.candidates(text, 0), engine.candidates(text, 2)]
        if kind == "sentence":
            return engine.document(text, 0)["output"]
        return [suggest(engine, text, mode) for mode in (0, 1)]
    return {"revision": engine.words_revision(), "answers": [ask(question) for question in questions]}


def suggest(engine, text, mode):
    import ctypes
    lib = engine._lib
    lib.neptype_engine_query.argtypes, lib.neptype_engine_query.restype = [ctypes.c_char_p], ctypes.c_void_p
    lib.neptype_string_destroy.argtypes = [ctypes.c_void_p]
    request = {"op": "englishSuggestions", "before": text, "after": "", "mode": mode}
    reply = lib.neptype_engine_query(json.dumps(request).encode("utf8"))
    if not reply:
        raise RuntimeError("The engine rejected a request")
    try:
        value = json.loads(ctypes.string_at(reply))
    finally:
        lib.neptype_string_destroy(reply)
    return value.get("correction") if isinstance(value, dict) else None


def ask(library, words, questions, revision):
    """`probe` in a process of its own, as the words are settled once for each process."""
    request = json.dumps({"library": str(library), "words": str(words), "questions": questions})
    done = subprocess.run([sys.executable, __file__, "probe"], input=request, capture_output=True, text=True, encoding="utf8")
    if done.returncode:
        raise Stop(f"{library} could not be asked. {done.stderr.strip()}")
    reply = json.loads(done.stdout)
    if reply["revision"] != revision:
        raise Stop(f"{library} uses word revision {reply['revision']}, not {revision}.")
    if len(reply["answers"]) != len(questions):
        raise Stop(f"{library} did not answer every question.")
    return {tuple(question): answer for question, answer in zip(questions, reply["answers"])}


def keep_file(library, folder, file):
    """Saves a word file with the engine itself, exactly as an app does."""
    script = "import sys; sys.path.insert(0, sys.argv[1]); from neptype_engine import Words; " \
             "sys.exit(Words(sys.argv[2]).save(sys.argv[3], open(sys.argv[4], 'rb').read()))"
    done = subprocess.run([sys.executable, "-c", script, str(ROOT / "shared/python"), str(library), str(folder), str(file)],
                          capture_output=True, text=True)
    if done.returncode:
        why = {1: "refuses the word file", 2: "says the word file is not newer than its own words", 3: "could not save the word file"}
        raise Stop(f"{library} {why.get(done.returncode, 'failed')}. {done.stderr.strip()}")


# ---------------------------------------------------------------- comparing the changed entries

def questions_for(name, entry, roman):
    if name in ("spellings", "forms"):
        return [["offered", entry]]
    if name == "nepali_keep":
        return [["correction", entry]]
    if name == "non_nepali":
        return [["offered", spelling] for spelling in roman[entry]]
    return [["offered", entry], *(["sentence", sentence.format(entry)] for sentence in SENTENCES)]


def all_questions(changed, roman):
    unique = {tuple(question) for name, entry in changed for question in questions_for(name, entry, roman)}
    return [list(question) for question in sorted(unique)]


def decided(name, entry, question, answer):
    """What a list decides, from the engine's answer to one question about its entry."""
    if question[0] != "offered":
        return answer
    first = [offered[0] if offered else None for offered in answer]
    return [first, [entry in offered for offered in answer]] if name == "non_nepali" else first


def differences(changed, roman, current, release):
    """[(list, entry, question, current, release)] where a released engine decides otherwise."""
    found = []
    for name, entry in changed:
        for question in map(tuple, questions_for(name, entry, roman)):
            now, then = (decided(name, entry, question, answers[question]) for answers in (current, release))
            if now != then:
                found.append((name, entry, question[1], now, then))
    return found


def no_longer_offered(before, after):
    """[(typed, spelling)] that an engine offered with the last word update and not with this one."""
    return sorted({(question[1], word) for question, answer in before.items() if question[0] == "offered"
                   for old, new in zip(answer, after[question]) for word in old if word not in new})


# ---------------------------------------------------------------- comparing the accuracy checks

RANK = {"1": 0, "0": 2}


def rank(code):
    """Right first, right but lower in the top five, or missing: the steps verify.py fails on."""
    return RANK.get(code, 1)


def worse(without, words, baseline):
    """[(set, typed, before, after)] that got worse and that the current baseline does not accept."""
    found = []
    for label, cases in without["results"].items():
        now = words["results"].get(label, {})
        for key, (code, got) in cases.items():
            after, wrote = now.get(key, ["0", ""])
            accepted = baseline.get(label, {}).get(key)
            if rank(after) > rank(code) and (accepted is None or rank(accepted) < rank(after)):
                found.append((label, key, f"{got} ({code})", f"{wrote} ({after})"))
    return found


def worse_corrections(without, words):
    before = {row["case"]: row for row in without["results"]}
    found = [(row["case"], before[row["case"]]["correction"], row["correction"])
             for row in words["results"] if not row["right"] and before.get(row["case"], {}).get("right")]
    known = {roman for roman, _ in without["benchmark"]}
    return found + [(roman, None, actual) for roman, actual in words["benchmark"] if roman not in known]


def current_baseline(root):
    out = {}
    for folder in ("baseline", "private-baseline"):
        for path in sorted((root / "evaluation/verify" / folder).glob("*.tsv")):
            for key, *codes in rows(path):
                for mode, code in zip(("mixed", "all-nepali"), codes):
                    if code != "-":
                        out.setdefault(f"{path.stem}|{mode}", {})[key] = code
    return out


# ---------------------------------------------------------------- building and running released engines

def cache_folder():
    base = Path.home() / "Library/Caches" if sys.platform == "darwin" else Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    return base / "neptype-word-update"


def link_private(root, source, cache):
    """Puts the private dictionary files the release was built from beside its accuracy check. Each
    version is kept by fingerprint, as the ones in the checkout may be newer by then."""
    wanted = json.loads((source / MANIFEST).read_text())["sources"]
    for name in PRIVATE:
        kept = cache / "private" / wanted[name]
        if not kept.exists() and (root / name).exists() and digest(root / name) == wanted[name]:
            kept.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / name, kept.with_suffix(".part"))
            kept.with_suffix(".part").rename(kept)
        target = source / name
        target.unlink(missing_ok=True)
        if kept.exists() and digest(kept) == wanted[name]:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.symlink_to(kept)


def build_release(root, release, cache):
    """The source and engine library of a released app, built once and kept."""
    folder = cache / "releases" / release["commit"]
    source, ready = folder / "source", folder / "ready"
    if not ready.exists():
        shutil.rmtree(folder, ignore_errors=True)
        source.mkdir(parents=True)
        archive = subprocess.Popen(["git", "-C", str(root), "archive", release["commit"]], stdout=subprocess.PIPE)
        subprocess.run(["tar", "-x", "-C", str(source)], stdin=archive.stdout, check=True)
        if archive.wait():
            raise Stop(f"{release['name']}: commit {release['commit']} is not here. Run git fetch.")
        pack, wanted = "engine/data/neptype.pack", json.loads((source / MANIFEST).read_text())["sha256"]
        if (root / pack).exists() and digest(root / pack) == wanted:
            shutil.copyfile(root / pack, source / pack)
        else:
            subprocess.run([sys.executable, str(source / "scripts/engine-data.py"), "check"], check=True, env={**os.environ, "NEPTYPE_PACK_ONLY": "1"})
        subprocess.run(["cargo", "build", "--locked", "--release", "--lib", "--manifest-path", str(source / "engine/Cargo.toml")],
                       check=True, cwd=source, env={**os.environ, "CARGO_TARGET_DIR": str(cache / "target")})
        shutil.copyfile(cache / "target/release" / library_name(), folder / library_name())
        (source / pack).unlink()  # built into the library
        ready.touch()
    link_private(root, source, cache)
    return source, folder / library_name()


def library_name():
    return {"darwin": "libneptype_engine.dylib", "win32": "neptype_engine.dll"}.get(sys.platform, "libneptype_engine.so")


def evaluate(script, library, results, words=None, extra=()):
    """Runs one check and returns its results and whether it passed by itself."""
    results.unlink(missing_ok=True)
    command = [sys.executable, str(script), "--results", str(results), *extra, *(["--words", str(words)] if words else [])]
    environment = {**os.environ, "NEPTYPE_ENGINE_LIBRARY": str(library), "NEPTYPE_DICTIONARY_DIR": str(ROOT / "engine/data")}
    done = subprocess.run(command, capture_output=True, text=True, encoding="utf8", env=environment)
    if not results.exists():
        raise Stop(f"{script} did not finish. {done.stdout[-2000:]}{done.stderr[-2000:]}")
    value = json.loads(results.read_text(encoding="utf8"))
    if value["skipped"]:
        results.unlink()
        raise Stop(f"{script} skipped {', '.join(value['skipped'])}. Every set must run; are the private dictionary files here?")
    return value, done


def cached(file, make):
    if not file.exists():
        value = make(file.with_suffix(".part"))
        file.with_suffix(".part").replace(file)
        return value
    return json.loads(file.read_text(encoding="utf8"))


def same_engine(root, release):
    return tuple(git(root, "rev-parse", f"{release['commit']}:{path}").strip() for path in ("engine", "shared/python", "evaluation"))


def build_current(root):
    """The current engine and the file checker, as apps ship them."""
    subprocess.run(["bash", str(root / "scripts/build-shared-engine.sh")], check=True, stdout=subprocess.DEVNULL)


def test_everything(root, work, file, revision, newest, changed, roman, cache=None):
    """Runs the signed file with the current engine and every listed release. Returns the problems."""
    cache = cache or cache_folder()
    problems, baseline = [], current_baseline(root)
    accuracy, corrections = root / "evaluation/verify/verify.py", root / "evaluation/english-autocorrect/verify.py"
    library = root / "build/shared-engine" / ("libNepTypeEngine.dylib" if sys.platform == "darwin" else "libNepTypeEngine.so")
    folder = work / "current"
    keep_file(library, folder, file)
    print("Testing the current engine")
    for script in (accuracy, corrections):
        value, done = evaluate(script, library, work / "current.json", folder)
        if script == accuracy:
            # The private baseline is not in Git, and verify.py passes a set that has none.
            unknown = sorted(label for label, cases in value["results"].items() if cases and label not in baseline)
            if unknown:
                raise Stop(f"evaluation/verify has no baseline for {', '.join(unknown)}. Copy private-baseline here first.")
        if done.returncode:
            problems.append(f"The current engine fails {script.relative_to(root)}:\n{done.stdout}")
    questions = all_questions(changed, roman)
    current = ask(library, folder, questions, revision)

    listed = json.loads((root / "engine/data/word-update-releases.json").read_text(encoding="utf8"))
    reviewed = {tuple(row[:3]) for row in rows(root / "engine/data/word-update-differences.tsv")}
    # The cases of the autocorrect check are the current ones, so its earlier results depend on them.
    cases = hashlib.sha256(corrections.read_bytes() + corrections.with_name("cases.tsv").read_bytes()).hexdigest()[:16]
    groups = {}
    for release in listed:
        if release["compatibility"] == built_in(root)["compatibility"]:
            groups.setdefault(same_engine(root, release), []).append(release)
    for releases in groups.values():
        names = ", ".join(release["name"] for release in releases)
        print(f"Testing {names}")
        source, library = build_release(root, releases[0], cache)
        folder = work / releases[0]["commit"]
        try:
            keep_file(library, folder, file)
            plain = library.parent
            without = cached(plain / "accuracy.json", lambda out: evaluate(source / "evaluation/verify/verify.py", library, out)[0])
            words = evaluate(source / "evaluation/verify/verify.py", library, work / "release.json", folder)[0]
            problems += [f"{names}: {typed} ({label}) was {old}, now {new}" for label, typed, old, new in worse(without, words, baseline)]
            extra = ("--library", str(library))
            without = cached(plain / f"corrections-{cases}.json", lambda out: evaluate(corrections, library, out, extra=extra)[0])
            words = evaluate(corrections, library, work / "release.json", folder, extra)[0]
            problems += [f"{names}: English autocorrect of {case} was {old}, now {new}" for case, old, new in worse_corrections(without, words)]
            answers = ask(library, folder, questions, revision)
            for name, entry, typed, now, then in differences(changed, roman, current, answers):
                if not all((release["name"], name, entry) in reviewed for release in releases):
                    problems.append(f"{names}: {typed} ({name}: {entry}) gives {then}, the current engine {now}")
            if newest and questions:
                earlier = work / f"{releases[0]['commit']}-earlier"
                # A release made after the last word update has it built in, and refuses to save it.
                has = built_in(source)["revision"]
                if has < number(newest):
                    keep_file(library, earlier, newest)
                before = ask(library, earlier, questions, max(has, number(newest)))
                for typed, word in no_longer_offered(before, answers):
                    print(f"{names} no longer offers {word} for {typed}")
        except Stop as stop:
            problems.append(f"{names}: {stop}")
    return problems


# ---------------------------------------------------------------- publish

def write_all(root, files):
    """Writes {path: bytes, or None to remove}, or puts everything back."""
    before = {path: path.read_bytes() if path.exists() else None for path in files}

    def put(values):
        for path, data in values.items():
            if data is None:
                path.unlink(missing_ok=True)
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
    try:
        put(files)
    except BaseException:
        put(before)
        raise


def publish(root, account=ACCOUNT, today=None, signing_key=signing_key, sign=sign, inspect=inspect,
            build=build_current, test=test_everything):
    now = built_in(root)
    compatibility, revision = now["compatibility"], next_revision(root)
    if git(root, "status", "--porcelain", "--", "engine", "evaluation", "data/word-updates"):
        raise Stop("engine, evaluation or data/word-updates has uncommitted changes. Commit or remove them first.")
    key = signing_key(root, account)
    build(root)
    print(check(root, inspect))
    folder, lists = folder_for(root, compatibility), read_lists(root)
    files = word_files(folder)
    newest = files[-1] if files else None
    changed = changes(lists_in(newest), lists) if newest else []
    if newest and not changed and inspect(root, [newest])[0]["key"] == key:
        raise Stop(f"The word lists are the same as in revision {number(newest)}, so there is nothing to publish.")
    roman = {word: spellings for word, *spellings in rows(root / "engine/data/word-update-roman.tsv")}
    unknown = [entry for name, entry in changed if name == "non_nepali" and not roman.get(entry)]
    if unknown:
        raise Stop("Add a Roman spelling to engine/data/word-update-roman.tsv for: " + ", ".join(unknown))
    for note in warnings(root, changed):
        print("Warning: " + note)
    data = sign(root, account, content(lists, compatibility, revision, (today or datetime.date.today()).isoformat()))
    with tempfile.TemporaryDirectory(prefix="neptype-word-update-") as work:
        file = Path(work) / f"words-{revision}.txt"
        file.write_bytes(data)
        found = inspect(root, [file])[0]
        if found.get("revision") != revision or found.get("key") != key:
            raise Stop(f"The engine does not accept the signed file: {found.get('refused', found)}")
        problems = test(root, Path(work), file, revision, newest, changed, roman)
    if problems:
        raise Stop("\n".join(["Nothing was published.", *problems]))
    commit = git(root, "rev-parse", "HEAD").strip()
    write_all(root, {
        folder / f"words-{revision}.txt": data,
        folder / "latest.json": json.dumps({"revision": revision}).encode("utf8") + b"\n",
        root / BUILT_IN: json.dumps({"compatibility": compatibility, "revision": revision, "commit": commit}, separators=(",", ":")).encode("utf8") + b"\n",
        **{old: None for old in files[:len(files) + 1 - KEEP] if len(files) >= KEEP},
    })
    print(f"Revision {revision} is ready with {len(changed)} changed entries. Open a pull request with the changed files.")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("publish").add_argument("--account", default=ACCOUNT, help="Keychain account of the signing key")
    commands.add_parser("check")
    build = commands.add_parser("build")
    build.add_argument("--revision", type=int)
    build.add_argument("--published", default=datetime.date.today().isoformat())
    commands.add_parser("probe")
    args = parser.parse_args()
    try:
        if args.command == "publish":
            publish(ROOT, args.account)
        elif args.command == "check":
            print(check(ROOT))
        elif args.command == "build":
            revision = args.revision or next_revision(ROOT)
            sys.stdout.buffer.write(content(read_lists(ROOT), built_in(ROOT)["compatibility"], revision, args.published))
        else:
            request = json.loads(sys.stdin.buffer.read())
            sys.stdout.buffer.write(json.dumps(probe(request["library"], request["words"], request["questions"])).encode("utf8"))
    except Stop as stop:
        raise SystemExit(str(stop))


if __name__ == "__main__":
    main()
