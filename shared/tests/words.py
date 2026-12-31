#!/usr/bin/env python3
"""Every adapter uses a saved word update, and a normal release library refuses the test key.

    python3 shared/tests/words.py RELEASE_LIBRARY [--java-home DIR]

The updates here are signed with the key that only test builds of the engine accept, so this
builds one. Each adapter runs in a process of its own, as the words are settled once for each.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TARGET = ROOT / "engine/target/test-key"
WORD = "नेप्टाइप"
SUFFIX = "dylib" if sys.platform == "darwin" else "so"
CXX = ["clang++", "-std=c++17", "-Wall", "-Wextra", "-Werror", "-pthread"]
DL = [] if sys.platform == "darwin" else ["-ldl"]
PYTHON = """
import sys
sys.path.insert(0, sys.argv[1])
from neptype_engine import Engine, Words
library, folder, file = sys.argv[2:5]
words, data = Words(library), open(file, "rb").read()
latest = b'{"revision":1}'
print(words.compatibility(), words.wanted(folder, latest), words.save(folder, b""), words.save(folder, data),
      words.wanted(folder, latest), -1 if words.wanted(folder, b"") is None else 0)
engine = Engine(library=library, dictionaries=sys.argv[5], words=folder)
print(engine.words_revision(), engine.candidates("qwxqz", 0)[0])
"""


def run(*command, **options):
    done = subprocess.run([str(part) for part in command], capture_output=True, **options)
    if done.returncode:
        raise SystemExit(f"{command[0]} failed:\n{done.stdout.decode()}{done.stderr.decode()}")
    return done.stdout


def expect(name, output, *lines):
    got = output.decode("utf8").splitlines()
    assert got == list(lines), f"{name}: expected {lines}, got {got}"
    print("PASS:", name)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("library", type=Path)
    parser.add_argument("--java-home", type=Path)
    parser.add_argument("--checker", type=Path, default=ROOT / "engine/target/release/neptype-word-check", help="the release build CI checks published files with")
    args = parser.parse_args()
    data = ROOT / "engine/data"
    # The ci-test profile skips link-time optimization, which these checks do not need.
    run("cargo", "build", "--locked", "--profile", "ci-test", "--lib", "--example", "sign_test_words", "--features", "checkout-pack",
        "--manifest-path", ROOT / "engine/Cargo.toml", "--target-dir", TARGET)
    built = TARGET / "ci-test"
    library = built / f"libneptype_engine.{SUFFIX}"
    with tempfile.TemporaryDirectory(prefix="neptype-words-") as temporary:
        work = Path(temporary)
        content = json.loads(run(sys.executable, ROOT / "scripts/word-update.py", "build", "--revision", "1", "--published", "2027-01-10"))
        content["spellings"]["qwxqz"] = [WORD]
        file, saved = work / "words-1.txt", work / "saved"
        text = json.dumps(content, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
        file.write_bytes(run(built / "examples/sign_test_words", input=text.encode("utf8")))
        saved.mkdir()
        (saved / "words.txt").write_bytes(file.read_bytes())
        # compatibility, wanted, an empty file refused, saved, nothing more wanted, unreadable latest.json
        calls, uses = "1 1 1 0 0 -1", f"1 {WORD}"

        def python(library, folder):
            return run(sys.executable, "-c", PYTHON, ROOT / "shared/python", library, folder, file, data)

        def cpp():
            run(*CXX, ROOT / "shared/tests/probe.cpp", *DL, "-o", work / "probe")
            return run(work / "probe", library, "", "--words", saved)

        def digits():
            windows = ROOT / "platforms/windows"
            run(*CXX, "-I", windows / "include", windows / "composition.cpp", windows / "candidate_adapter.cpp",
                windows / "tests/nepali_digits_test.cpp", *DL, "-o", work / "digits")
            return run(work / "digits", library, saved)

        def checks():
            # Large numbers, so that they are newer than the built-in words of any version.
            files = []
            for revision in (900001, 900002):
                content["revision"] = revision
                files.append(work / f"words-{revision}.txt")
                text = json.dumps(content, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
                files[-1].write_bytes(run(built / "examples/sign_test_words", input=text.encode("utf8")))
            windows = ROOT / "platforms/windows"
            run(*CXX, "-I", windows / "include", windows / "tests/word_updates_test.cpp", *DL, "-o", work / "checks")
            return run(work / "checks", library, *files, work / "from-checks")

        def swift():
            source = work / "swift/main.swift"
            source.parent.mkdir()
            source.write_text((ROOT / "shared/tests/words.swift").read_text(encoding="utf8").replace("import NepaliCore\n", ""), encoding="utf8")
            run("swiftc", "-I", ROOT / "shared/include", *sorted((ROOT / "Sources/NepaliCore").glob("*.swift")), source,
                built / "libneptype_engine.a", "-o", work / "swift/words")
            return run(work / "swift/words", work / "from-swift", file, env={**os.environ, "NEPTYPE_DATA_DIR": str(data)})

        def java():
            home, classes = args.java_home, work / "classes"
            classes.mkdir()
            link = work / f"libNepTypeEngine.{SUFFIX}"
            link.write_bytes(library.read_bytes())
            if sys.platform == "darwin":
                run("install_name_tool", "-id", "@rpath/" + link.name, link)
                run("codesign", "--force", "--sign", "-", link)
            run(*CXX, "-fPIC", "-dynamiclib" if sys.platform == "darwin" else "-shared", ROOT / "shared/cpp/neptype_jni.cpp",
                *(f"-I{home}/include{part}" for part in ("", "/darwin", "/linux")), f"-L{work}", "-lNepTypeEngine", f"-Wl,-rpath,{work}",
                "-o", work / f"libneptype_jni.{SUFFIX}")
            android = ROOT / "platforms/android"
            run(home / "bin/javac", "--release", "8", "-d", classes,
                android / "app/src/main/java/app/neptype/keyboard/core/SharedEngine.java", android / "tests/SharedEngineProbe.java")
            return run(home / "bin/java", f"-Djava.library.path={work}", "-cp", classes, "SharedEngineProbe", data, "--words", work / "from-java", file)

        with ThreadPoolExecutor() as pool:
            jobs = [
                ("Python uses a saved word update", pool.submit(python, library, work / "from-python"), (calls, uses)),
                ("C++ uses a saved word update", pool.submit(cpp), (uses,)),
                ("C++ uses it after the Nepali digits default", pool.submit(digits), (uses,)),
                ("The Windows pad's check saves it and the pad uses it", pool.submit(checks), ("word updates: all checks passed, with the engine",)),
            ]
            if sys.platform == "darwin":
                jobs.append(("Swift uses a saved word update", pool.submit(swift), (calls, uses)))
            if args.java_home:
                jobs.append(("Java uses a saved word update", pool.submit(java), (calls, f"1 {WORD.encode('utf8').hex()}")))
            for name, job, lines in jobs:
                expect(name, job.result(), *lines)
        # The same file is nothing to a release: not when an app saves it, nor when it is already there.
        refused = run(sys.executable, "-c", PYTHON, ROOT / "shared/python", args.library, saved, file, data).decode("utf8").splitlines()
        assert refused[0] == "1 1 1 1 1 -1" and refused[1].startswith("0 ") and WORD not in refused[1], refused
        checked = subprocess.run([str(args.checker), str(file)], capture_output=True)
        assert checked.returncode == 1 and json.loads(checked.stdout)["refused"] == "not signed with an accepted key", checked
        print("PASS: a release library and the check for CI refuse the test key")


if __name__ == "__main__":
    main()
