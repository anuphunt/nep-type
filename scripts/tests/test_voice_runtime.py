"""The voice runtime's pins, fetch script, header and import check, without network or a built library."""
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


fetcher = load("fetch_voice_runtime", "scripts/fetch-voice-runtime.py")
checks = load("check_voice_library", "scripts/check-voice-library.py")
MANIFEST = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))
HEADER = (ROOT / "shared/include/neptype_voice.h").read_text(encoding="utf8")


def pin(data, path="file"):
    return {"path": path, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()}


class SameAudio(unittest.TestCase):
    def compare(self, first, second):
        with tempfile.TemporaryDirectory() as folder:
            paths = [Path(folder) / name for name in ("first", "second")]
            for path, recordings in zip(paths, (first, second)):
                path.write_bytes(b"".join(struct.pack(f"<I{len(samples)}f", len(samples), *samples) for samples in recordings))
            with contextlib.redirect_stdout(io.StringIO()) as printed:
                checks.same_audio(*paths)
            return printed.getvalue()

    def test_up_to_one_step_is_the_same(self):
        step = 1 / 32768
        self.assertIn("2 recordings; largest difference 1.0000", self.compare([[0.0, 0.5], [0.25]], [[step, 0.5], [0.25]]))

    def test_more_than_one_step_or_another_length_is_not(self):
        audio = [[0.0, 0.5], [0.25]]
        for other in ([[0.0, 0.5], [0.25 + 1.5 / 32768]], [[0.0, float("nan")], [0.25]], [[0.0, 0.5]], [[0.0], [0.5, 0.25]]):
            with self.assertRaises(checks.Bad):
                self.compare(audio, other)
        with self.assertRaises(checks.Bad):
            self.compare([], [])


class Manifest(unittest.TestCase):
    def pins(self, value):
        if isinstance(value, dict):
            if "sha256" in value:
                yield value
            for inner in value.values():
                yield from self.pins(inner)

    def test_every_file_and_source_is_pinned(self):
        for source in (MANIFEST["runtime"], MANIFEST["model"]):
            self.assertRegex(source["revision"], r"^[0-9a-f]{40}$")
            self.assertTrue(source["base_urls"])
            for url in source["base_urls"]:
                self.assertTrue(url.startswith("https://") and "{revision}" in url, url)
        pins = list(self.pins(MANIFEST))
        self.assertGreater(len(pins), 20)
        for one in pins:
            self.assertRegex(one["sha256"], r"^[0-9a-f]{64}$")
            self.assertGreater(one["size"], 0)

    def test_the_targets_are_those_of_the_spec(self):
        static = {t for t, e in MANIFEST["runtime"]["targets"].items() if e["link"] == "static"}
        shared = {t for t, e in MANIFEST["runtime"]["targets"].items() if e["link"] == "shared"}
        self.assertEqual(static, {"aarch64-apple-darwin", "aarch64-apple-ios", "aarch64-apple-ios-sim", "aarch64-linux-android", "armv7-linux-androideabi"})
        self.assertEqual(shared, {"x86_64-apple-darwin", "x86_64-pc-windows-msvc", "aarch64-pc-windows-msvc", "x86_64-unknown-linux-gnu",
                                  "aarch64-unknown-linux-gnu", "x86_64-unknown-linux-musl", "aarch64-unknown-linux-musl"})


class Fetch(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.data = b"runtime" * 100
        self.pin = pin(self.data)
        self.source = {"base_urls": ["https://first.test/{revision}/", "https://second.test/{revision}/"], "revision": "a" * 40}

    def answers(self, *answers):
        """Each address in turn gives bytes or an error."""
        def opened(request, timeout):
            self.asked.append(request.full_url)
            answer = answers[len(self.asked) - 1]
            if isinstance(answer, Exception):
                raise answer
            return contextlib.closing(io.BytesIO(answer))
        self.asked = []
        return mock.patch.object(fetcher.urllib.request, "urlopen", opened)

    def test_a_verified_copy_needs_no_network(self):
        file = self.folder / "file"
        with self.answers(self.data):
            fetcher.fetch(self.source, self.pin, file)
        self.assertEqual(self.asked, [f"https://first.test/{'a' * 40}/file"])
        with self.answers():
            fetcher.fetch(self.source, self.pin, file)
        self.assertEqual(self.asked, [])
        self.assertEqual(file.read_bytes(), self.data)

    def test_the_next_address_is_tried(self):
        for first in (OSError("down"), b"another file", self.data[:-1], self.data + b"x"):
            file = self.folder / "file"
            file.unlink(missing_ok=True)
            with self.answers(first, self.data):
                fetcher.fetch(self.source, self.pin, file)
            self.assertEqual(len(self.asked), 2)
            self.assertEqual(file.read_bytes(), self.data)

    def test_a_wrong_or_cut_off_file_is_never_staged(self):
        for wrong in (b"x" * len(self.data), self.data[:50]):
            file = self.folder / "file"
            file.write_bytes(b"an old copy that does not verify")
            with self.answers(wrong, wrong), self.assertRaises(fetcher.Mismatch):
                fetcher.fetch(self.source, self.pin, file)
            self.assertEqual(list(self.folder.iterdir()), [])
        with self.assertRaises(fetcher.Mismatch):
            fetcher.install(b"wrong", self.pin, self.folder / "file")
        self.assertEqual(list(self.folder.iterdir()), [])

    def test_only_the_pinned_library_comes_out_of_a_wheel(self):
        wheel = io.BytesIO()
        with zipfile.ZipFile(wheel, "w") as archive:
            archive.writestr("package/library.so", self.data)
            archive.writestr("package/telemetry.py", "x")
        entry = {"wheel": pin(wheel.getvalue(), "releases/some.whl"), "library": {**self.pin, "member": "package/library.so", "file": "library.so"}}
        with self.answers(wheel.getvalue()):
            fetcher.fetch_library(self.source, entry, self.folder / "target/library.so")
        self.assertEqual([p.name for p in (self.folder / "target").iterdir()], ["library.so"])
        entry["library"]["sha256"] = "0" * 64
        with self.answers(wheel.getvalue()), self.assertRaises(fetcher.Mismatch):
            fetcher.fetch_library(self.source, entry, self.folder / "target/library.so")
        self.assertEqual(list((self.folder / "target").iterdir()), [])

    def test_the_staged_layout(self):
        def names(targets, **more):
            return {path.relative_to(self.folder).as_posix() for path, _, _ in fetcher.staged(MANIFEST, targets, self.folder, **more)}
        notices = {"licenses/RUNTIME-LICENSE", "licenses/MODEL-LICENSE", "licenses/MODEL-NOTICE"}
        self.assertEqual(names(["aarch64-linux-android"]), notices | {"voice-model.bin", "aarch64-linux-android/libcactus.a", "aarch64-linux-android/cactus.h"})
        self.assertEqual(names(["x86_64-pc-windows-msvc"], model=False), notices | {"x86_64-pc-windows-msvc/libcactus.dll"})
        # A stub alone needs nothing.
        self.assertEqual(names(["i686-pc-windows-msvc"], model=False), set())


def tracked():
    listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"], capture_output=True, check=True).stdout
    return [name for name in listed.decode("utf8").split("\0") if name and (ROOT / name).is_file()]


class Repository(unittest.TestCase):
    def test_nothing_else_names_the_model_file(self):
        file = MANIFEST["model"]["file"]
        words = [Path(file["path"]).name.encode(), file["sha256"].encode(), str(file["size"]).encode()]
        allowed = ("voice/vendor/manifest.json", "THIRD_PARTY_NOTICES.md", "openspec/")
        found = [name for name in tracked() if not name.startswith(allowed) and (ROOT / name).stat().st_size < 5_000_000
                 and any(word in (ROOT / name).read_bytes() for word in words)]
        self.assertEqual(found, [])

    def test_what_is_fetched_is_ignored_and_what_is_measured_is_not(self):
        def ignored(path):
            return subprocess.run(["git", "-C", str(ROOT), "check-ignore", "-q", "--no-index", path]).returncode == 0
        for path in ("build/voice-runtime/voice-model.bin", "voice/target/x", "platforms/ios/App/voice-model.bin", "platforms/windows/libcactus.dll",
                     "platforms/linux/libcactus.so", "Sources/libcactus.dylib", "some/model.cact", "evaluation/voice/audio/fleurs/1.wav"):
            self.assertTrue(ignored(path), path)
        for path in ("evaluation/voice/baseline.json", "evaluation/voice/manifest.json", "evaluation/voice/tests/test_clips.py", "voice/vendor/manifest.json"):
            self.assertFalse(ignored(path), path)

    def test_no_recording_model_or_library_is_committed(self):
        suffixes = (".cact", ".wav", ".a", ".so", ".dll", ".dylib")
        listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "voice", "evaluation/voice", "shared/voice"], capture_output=True, text=True, check=True).stdout.split()
        self.assertEqual([name for name in listed if name.endswith(suffixes)], [])


class Header(unittest.TestCase):
    def test_it_names_neither_the_model_nor_the_runtime_nor_a_language(self):
        for word in (MANIFEST["model"]["id"], MANIFEST["model"]["id"].split("-")[0], MANIFEST["runtime"]["name"], "language", "wake", "output_path"):
            self.assertNotIn(word, HEADER.lower())

    def test_it_declares_what_the_library_defines(self):
        declared = set(re.findall(r"^[^/ ].*[ *](neptype_voice_\w+)\(", HEADER, re.M))
        defined = set(re.findall(r'extern "C" fn (neptype_voice_\w+)', (ROOT / "voice/src/ffi.rs").read_text(encoding="utf8")))
        self.assertEqual(declared, defined)
        self.assertEqual(len(declared), 18)

    def test_it_compiles_as_c_and_cpp(self):
        compiler = shutil.which("cc") or shutil.which("clang") or shutil.which("gcc")
        if not compiler:
            self.skipTest("no C compiler")
        for language, standard in (("c", "c99"), ("c++", "c++11")):
            done = subprocess.run([compiler, "-x", language, f"-std={standard}", "-Wall", "-Wextra", "-Werror", "-fsyntax-only", "-I", str(ROOT / "shared/include"), "-"],
                                  input='#include "neptype_voice.h"\n#include "neptype_engine.h"\nint used = NEPTYPE_VOICE_LIMIT_REACHED + NEPTYPE_VOICE_RUNTIME_LIBRARY + (int)NEPTYPE_VOICE_NEPALI_DIGITS;\n',
                                  capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stderr)


class Source(unittest.TestCase):
    CODE = {path.name: re.sub(r"//.*", "", path.read_text(encoding="utf8")) for path in (ROOT / "voice/src").glob("*.rs") if path.name != "tests.rs"}

    def test_one_place_opens_a_library_and_only_at_the_configured_path(self):
        calls = [(name, line.strip()) for name, code in self.CODE.items() for line in code.splitlines()
                 if re.search(r"\b(dlopen|LoadLibrary\w*|dlmopen)\(", line) and not re.search(r"\bfn ", line)]
        # One for Unix and one for Windows, both inside the same function of the same file.
        self.assertEqual(len(calls), 2, calls)
        self.assertTrue(all(name == "runtime.rs" and "path.as_ptr()" in line for name, line in calls), calls)
        used = [line.strip() for code in self.CODE.values() for line in code.splitlines() if "open_library(" in line and " fn " not in line]
        self.assertEqual(len(used), 1)
        self.assertIn("system::open_library(path)", used[0])
        self.assertIn("filter(|path| path.is_absolute())", self.CODE["ffi.rs"])

    def test_the_library_never_writes_or_prints(self):
        for name, code in self.CODE.items():
            for forbidden in ("println!", "print!", "dbg!", "File::create", "fs::write", "OpenOptions", "create_dir", "std::net", "std::process", "remove_file"):
                self.assertNotIn(forbidden, code, name)

    def test_only_reviewed_crates_are_used(self):
        """A new crate is looked at before it is added here: none may use the network."""
        locked = set(re.findall(r'^name = "([^"]+)"', (ROOT / "voice/Cargo.lock").read_text(encoding="utf8"), re.M))
        self.assertEqual(locked, {
            "neptype-voice", "serde_json", "serde", "serde_core", "serde_derive", "itoa", "memchr", "zmij", "sha2", "digest", "block-buffer", "crypto-common",
            "generic-array", "typenum", "version_check", "cfg-if", "cpufeatures", "libc", "proc-macro2", "quote", "syn", "unicode-ident"})

    def test_the_declarations_match_the_pinned_header(self):
        headers = sorted((ROOT / "build/voice-runtime").glob("*/cactus.h"))
        if not headers:
            self.skipTest("no header is staged; the voice job fetches one")
        kinds = {"const unsigned char*": "*const c_uchar", "unsigned long long": "c_ulonglong", "const float*": "*const f32", "int": "c_int",
                 "const char*": "*const c_char", "char*": "*mut c_char", "void": ""}
        ours = dict(re.findall(r"^        fn (cactus_\w+)\((.*?)\)(?: -> .*)?;", self.CODE["runtime.rs"], re.M))
        results = dict(re.findall(r"^        fn (cactus_\w+)\(.*?\)(?: -> (.*))?;", self.CODE["runtime.rs"], re.M))
        self.assertEqual(len(ours), 7)
        for header in headers:
            text = re.sub(r"/\*.*?\*/|//[^\n]*", "", header.read_text(encoding="utf8"), flags=re.S)
            for name, arguments in ours.items():
                found = re.search(rf"([\w ]+?[ *]+){name}\s*\(([^)]*)\)", text)
                self.assertIsNotNone(found, name)
                clean = lambda kind: re.sub(r"\s*\*\s*", "*", re.sub(r"\s+", " ", kind).strip())
                theirs = [kinds[clean(re.sub(r"\w+\s*$", "", part) if not part.strip() == "void" else part)] for part in found[2].split(",") if part.strip()]
                self.assertEqual([part.split(": ")[1] for part in arguments.split(", ") if part], [kind for kind in theirs if kind], name)
                self.assertEqual(results[name], kinds[clean(re.sub(r"\b(extern|CACTUS\w*|\"C\")\b", "", found[1]))], name)


class Licences(unittest.TestCase):
    def test_the_staged_notices_are_the_pinned_files(self):
        folder = ROOT / "build/voice-runtime/licenses"
        if not folder.is_dir():
            self.skipTest("nothing is staged; the voice job fetches it")
        for name, one in (("RUNTIME-LICENSE", MANIFEST["runtime"]["licence"]), ("MODEL-LICENSE", MANIFEST["model"]["licence"]), ("MODEL-NOTICE", MANIFEST["model"]["notice"])):
            self.assertTrue(fetcher.verifies(folder / name, one), name)


class Imports(unittest.TestCase):
    def check(self, *names, libraries=(), allowed=lambda name: None):
        with mock.patch.object(checks, "imports", return_value=({"_fopen", *names}, set(libraries))):
            return checks.check_imports("file", "fopen", allowed)

    def test_ordinary_imports_pass(self):
        self.check("_memcpy", "__tls_get_addr", "_ZNSt3__16localeC1Ev", "fwrite", "__sendfoo", "pthread_create", "_Unwind_Resume", libraries=["KERNEL32.dll", "/usr/lib/libSystem.B.dylib"])

    def test_denied_imports_fail(self):
        for name in ("_socket", "connect", "getaddrinfo", "_OBJC_CLASS_$_NSURLSession", "curl_easy_init", "SSL_connect", "nw_connection_create", "fork", "_execve",
                     "posix_spawnp", "system", "_popen", "CreateProcessW", "dlopen", "LoadLibraryExW", "LdrLoadDll", "WSAStartup", "WinHttpOpen", "CFReadStreamCreateForHTTPRequest", "tls_connect"):
            with self.assertRaises(checks.Bad, msg=name):
                self.check(name)
        for name in ("WS2_32.dll", "winhttp.dll"):
            with self.assertRaises(checks.Bad):
                self.check(libraries=[name])

    def test_named_exceptions_belong_to_one_file(self):
        for (digest, name), reason in checks.RUNTIME_REASONS.items():
            self.assertGreater(len(reason), 20)
            self.assertIn(digest, [entry["library"]["sha256"] for entry in MANIFEST["runtime"]["targets"].values() if "library" in entry])
            self.assertEqual(self.check(name, allowed=lambda n: checks.RUNTIME_REASONS.get((digest, n)))[1], {name: reason})
            with self.assertRaises(checks.Bad):
                self.check(name, allowed=lambda n: checks.RUNTIME_REASONS.get(("0" * 64, n)))

    def test_a_file_the_tool_cannot_read_fails(self):
        with mock.patch.object(checks, "imports", return_value=(set(), set())), self.assertRaises(checks.Bad):
            checks.check_imports("file", "fopen", lambda name: None)
        try:
            checks.tool("llvm-nm")
        except checks.Bad:
            self.skipTest("no LLVM tools here")
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "broken.so"
            file.write_bytes(b"not a library")
            with self.assertRaises(checks.Bad):
                checks.check_imports(file, "fopen", lambda name: None)

    def test_a_trace_shows_writes_and_connections(self):
        harmless = 'openat(AT_FDCWD, "/lib/libc.so.6", O_RDONLY|O_CLOEXEC) = 3\nopenat(AT_FDCWD, "/dev/null", O_RDWR) = 4\n+++ exited with 0 +++'
        self.assertEqual(checks.suspicious(harmless), [])
        for line in ('openat(AT_FDCWD, "x", O_WRONLY|O_CREAT, 0666) = 3', 'unlink("x") = -1 ENOENT', 'socket(AF_INET, SOCK_STREAM, 0) = 3', '12 mkdir("a", 0777) = 0'):
            self.assertEqual(checks.suspicious(harmless + "\n" + line), [line])


if __name__ == "__main__":
    unittest.main()
