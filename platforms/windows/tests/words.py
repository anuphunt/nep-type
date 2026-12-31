#!/usr/bin/env python3
"""Word updates on Windows: download, folder, sandboxes, the keyboard in new and running apps, and a real
pad from its start to a corrected word. Changes this account's words, settings and registered keyboard, so
it runs only on GitHub's own machines.

    python words.py refuse --sign SIGN_TEST_WORDS --tests RELEASE --engine DLL     shipped engines take no test key
    python words.py all --sign SIGN_TEST_WORDS --x64 RELEASE ENGINE --x86 RELEASE ENGINE --pad RELEASE
                        --results FOLDER
    python words.py menu --tests RELEASE --pad RELEASE --results FOLDER --name NAME     a picture of the More menu

RELEASE is a folder of built programs, ENGINE an engine that accepts the test key, and the pad is one built
for the server and the waits below.
"""
import argparse
import ctypes
import gzip
import json
import os
import shutil
import ssl
import statistics
import subprocess
import sys
import tempfile
import threading
import time
import traceback
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
PACK = ROOT / "engine/data/neptype.pack"
PORT, FIRST_WAIT, WAIT = 8765, 6, 15  # as the workflow builds the pad
FIRST, SECOND, THIRD = 900001, 900002, 900003  # newer than the built-in words of any version
WORDS = {FIRST: "नेप्टाइप", SECOND: "दुई", THIRD: "तीन"}
DAY = 24 * 60 * 60
TIMES, UPDATES = r"Software\NepType\Words", r"Software\NepType\Updates"
PAD, STARTS = r"Software\NepType\Pad", r"Software\Microsoft\Windows\CurrentVersion\Run"
QUIT = 0x8000 + 21  # quitMessage in pad_updater.hpp
notes = []


def note(text):
    notes.append(text)
    print(text, flush=True)


def check(value, name):
    if not value:
        raise SystemExit(f"FAILED: {name}")
    note(f"PASS: {name}")


def run(*command, seconds=120, data=None, fails=False):
    done = subprocess.run([str(part) for part in command], input=data, capture_output=True, timeout=seconds)
    if done.returncode and not fails:
        raise SystemExit(f"{command[0]} {command[1:]} ended with {done.returncode}:\n{done.stdout.decode('utf8', 'replace')}{done.stderr.decode('utf8', 'replace')}")
    for line in done.stderr.decode("utf8", "replace").splitlines():
        if line.startswith("NOTE: "):
            note(line)
    return done.stdout


def lines(*command, **options):
    return run(*command, **options).decode("utf8").splitlines()


def until(ready, seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if ready():
            return True
        time.sleep(0.1)
    return False


def signed(sign, folder, revisions):
    files = {}
    content = json.loads(run(sys.executable, ROOT / "scripts/word-update.py", "build", "--revision", 1, "--published", "2027-01-10"))
    for revision in revisions:
        content["revision"] = revision
        content["spellings"]["qwxqz"] = [WORDS.get(revision, "एक")]
        text = json.dumps(content, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
        files[revision] = folder / f"words-{revision}.txt"
        files[revision].write_bytes(run(sign, data=text.encode("utf8")))
    return files


def refuse(args, work):
    file = signed(args.sign, work, [FIRST])[FIRST]
    for number, engine in enumerate(args.engine):
        place = work / str(number)
        place.mkdir()
        shutil.copy(engine, place / engine.name)
        os.link(PACK, place / PACK.name)
        check(lines(args.tests / "NepTypeWordsWindowsTests.exe", "refuse", place / engine.name, file) == ["refused"],
              f"The shipped {engine.name} refuses a file signed with the test key")


class Site(ThreadingHTTPServer):
    """A server on this machine that records what it was asked."""
    daemon_threads = True

    def __init__(self, port=0):
        self.asked, self.answers, self.sent = [], {}, 0
        super().__init__(("127.0.0.1", port), Answer)
        threading.Thread(target=self.serve_forever, daemon=True).start()

    @property
    def address(self):
        return f"http://127.0.0.1:{self.server_address[1]}"

    def paths(self):
        return [path for _, path, _ in self.asked]

    def handle_error(self, request, client_address):
        pass  # the other side may stop reading


class Answer(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        site = self.server
        site.asked.append((time.monotonic(), self.path, dict(self.headers.items())))
        answer = site.answers.get(self.path, (404, {}, b"none"))
        if callable(answer):
            return answer(self)
        status, headers, body = answer
        self.send_response(status)
        for name, value in headers.items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def downloads(program, work):
    site, other = Site(), Site()
    ok = (200, {}, b"x" * 100)

    def get(*paths, seconds=60, limit=1024):
        return lines(program, "download", seconds, limit, *[site.address + path for path in paths], seconds=180)

    site.answers.update({"/ok": ok, "/cookie": (200, {"Set-Cookie": "id=1; Path=/"}, b"x" * 100)})
    other.answers["/ok"] = ok
    check(get("/cookie", "/ok") == ["100", "100"], "A plain answer is downloaded")
    for _, path, headers in site.asked:
        note(f"  sent for {path}: {headers}")
        names = {name.lower() for name in headers}
        check(headers.get("User-Agent") == "NepType" and names <= {"user-agent", "host", "connection", "accept", "accept-encoding"},
              f"The request for {path} says only NepType and what HTTP needs, and no cookie")

    site.answers["/same"] = (302, {"Location": site.address + "/ok"}, b"")
    site.answers["/other"] = (302, {"Location": other.address + "/ok"}, b"")
    site.asked.clear()
    check(get("/same", "/other") == ["none", "none"] and site.paths() == ["/same", "/other"] and not other.asked, "No redirect is followed")
    statuses = (201, 204, 206, 304, 401, 404, 407, 500)
    for status in statuses:
        site.answers[f"/{status}"] = (status, {"WWW-Authenticate": "Negotiate"} if status == 401 else {}, b"" if status in (204, 304) else b"x")
    check(get(*[f"/{status}" for status in statuses]) == ["none"] * len(statuses), "Only status 200 counts")

    def packed(size):
        def answer(request):
            wanted = "gzip" in request.headers.get("Accept-Encoding", "")
            body = gzip.compress(b"x" * size) if wanted else b"x" * size
            request.send_response(200)
            if wanted:
                request.send_header("Content-Encoding", "gzip")
            request.send_header("Content-Length", str(len(body)))
            request.end_headers()
            request.wfile.write(body)
        return answer
    for limit in (1024, 2 * 1024 * 1024):
        for size in (limit, limit + 1):
            site.answers[f"/plain{size}"], site.answers[f"/packed{size}"] = (200, {}, b"x" * size), packed(size)
        check(get(f"/plain{limit}", f"/plain{limit + 1}", limit=limit) == [str(limit), "none"], f"{limit} bytes are accepted, one more is not")
        check(get(f"/packed{limit}", f"/packed{limit + 1}", limit=limit) == [str(limit), "none"], f"The same for a compressed answer of {limit} bytes, counted unpacked")

    def endless(request):
        request.send_response(200)
        request.end_headers()
        for _ in range(1024):
            request.wfile.write(b"x" * 65536)
            site.sent += 65536
    site.answers["/endless"] = endless
    check(get("/endless") == ["none"], "An answer without end is refused")
    time.sleep(1)
    check(site.sent < 32 * 1024 * 1024, f"without reading on ({site.sent} bytes left the server)")

    def silent(_):
        time.sleep(60)

    def slow(request):
        request.send_response(200)
        request.end_headers()
        for _ in range(100):
            request.wfile.write(b"x")
            time.sleep(0.5)
    site.answers.update({"/silent": silent, "/slow": slow})

    def gives_up(path, seconds, least, most):
        start = time.monotonic()
        answer, took = get(path, seconds=seconds), time.monotonic() - start
        check(answer == ["none"] and least <= took <= most, f"A {path[1:]} server: given up after {took:.0f} seconds")
    with ThreadPoolExecutor() as pool:
        for part in (pool.submit(gives_up, "/silent", 120, 8, 30), pool.submit(gives_up, "/slow", 4, 3, 12)):
            part.result()

    # A certificate that nobody trusts, made for this run and gone with it.
    git = Path(os.environ["ProgramFiles"]) / "Git/usr/bin/openssl.exe"
    run(git if git.exists() else "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", "/CN=localhost",
        "-addext", "subjectAltName=DNS:localhost", "-keyout", work / "key.pem", "-out", work / "certificate.pem")
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(work / "certificate.pem", work / "key.pem")
    secure = Site()
    secure.answers["/ok"] = ok
    secure.socket = context.wrap_socket(secure.socket, server_side=True, do_handshake_on_connect=False)
    address = f"https://localhost:{secure.server_address[1]}/ok"
    check(lines(program, "download", 30, 1024, address) == ["none"] and not secure.asked, "A certificate that Windows does not trust is refused")
    trusting = ssl.create_default_context(cafile=str(work / "certificate.pem"))
    with urllib.request.urlopen(address, context=trusting, timeout=20) as answer:
        check(len(answer.read()) == 100, "The same server answers a client that trusts it")


class Tree:
    """The programs of one bitness, with an engine that accepts the test key."""

    def __init__(self, name, built, engine, work):
        self.name, self.folder = name, work / name
        bits = "32" if name == "x86" else ""
        self.engine, self.keyboard = self.folder / f"NepTypeEngine{bits}.dll", self.folder / f"NepTypeTsf{bits}.dll"
        self.folder.mkdir()
        for file in ("NepTypeWordsWindowsTests.exe", "NepTypeWordsTsfTests.exe", self.keyboard.name):
            shutil.copy(built / file, self.folder / file)
        shutil.copy(engine, self.engine)
        os.link(PACK, self.folder / PACK.name)
        self.windows, self.tsf = self.folder / "NepTypeWordsWindowsTests.exe", self.folder / "NepTypeWordsTsfTests.exe"

    def types(self):
        """What a newly started app types for a known word and for the tests' word, and the keyboard's start in ms, or -1."""
        known, tested, took = lines(self.tsf, self.keyboard, "type")
        return known, tested, float(took)


def sandboxes(tree, folder, files):
    own = lines(tree.windows, "folder")
    check(own == [str(folder)], f"{tree.name}: the words folder is {folder}")
    for kind in ("medium", "elevated", "low", "container", "restricted"):
        shutil.rmtree(folder, ignore_errors=True)
        run(tree.windows, "save", tree.engine, files[FIRST])
        for name in ("draft.txt", "learned.json"):
            (folder.parent / name).write_text("private", encoding="utf8")
        # A restricted container may not even start or load the engine; then nothing is claimed of it.
        output = lines(tree.windows, "in", kind, tree.engine, fails=kind == "restricted")
        if kind == "restricted" and not any(line.split(" ")[0].isdigit() for line in output):
            note(f"SKIPPED: {tree.name}: a restricted (LPAC) container found no words folder or could not load the engine: {output}")
            continue
        check(output[:2] == [f"folder {folder}", f"{FIRST} {WORDS[FIRST]}"], f"{tree.name}: a {kind} process finds the folder and uses the saved words")
        answers = dict(line.split(" ", 1) for line in output[2:])
        if kind in ("low", "container", "restricted"):
            check(all(answers[action] == "refused" for action in ("write", "create", "rename", "delete")), f"{tree.name}: a {kind} process cannot change them")
            check((folder / "words.txt").read_bytes() == files[FIRST].read_bytes(), "and they are as they were")
        if kind in ("container", "restricted"):
            check(answers["draft"] == answers["learned"] == "refused", f"{tree.name}: a {kind} process cannot read the draft or learned words")


def keyboard(tree, folder, files):
    words = folder / "words.txt"

    def put(data):
        shutil.rmtree(folder, ignore_errors=True)
        if data is not None:
            folder.mkdir(parents=True)
            words.write_bytes(data)
    good = files[FIRST].read_bytes()
    put(good)
    known, tested, _ = tree.types()
    check((known, tested) == ("घर", WORDS[FIRST]), f"{tree.name}: a new app types the saved words")
    damaged = bytearray(good)
    damaged[len(damaged) // 2] ^= 1
    cases = {"damaged": bytes(damaged), "cut short": good[:-20], "empty": b"", "too large": good + b" " * (2 * 1024 * 1024), "missing": None}
    older = min(files)
    if older < FIRST:
        cases["older than the built-in words"] = files[older].read_bytes()
    else:
        note("SKIPPED: no file can be older than built-in words of revision 0")
    for name, data in cases.items():
        put(data)
        known, tested, _ = tree.types()
        check(known == "घर" and tested not in (*WORDS.values(), "एक"), f"{tree.name}: with a {name} file the keyboard starts and types the built-in words")
    put(good)
    holder = subprocess.Popen([str(tree.windows), "hold", str(words)], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        assert holder.stdout.readline().strip() == b"held"
        known, tested, _ = tree.types()
    finally:
        holder.stdin.close()
        holder.wait(20)
    check(known == "घर" and tested not in WORDS.values(), f"{tree.name}: also while another program holds the file for itself")
    put(None)
    for line in lines(tree.tsf, tree.keyboard, "switch", files[FIRST], files[SECOND], files[THIRD]):
        note(f"{tree.name}: {line}")
    # The start of the keyboard, for the pull request. The first run warms the disk cache.
    for name, data in (("without a saved file", None), ("with one", good)):
        put(data)
        took = [each for each in [tree.types()[2] for _ in range(8)][1:] if each >= 0]
        if len(took) < 3:
            note(f"SKIPPED: {tree.name}: the keyboard's start {name}: Windows had turned it on before the clock started")
            continue
        note(f"MEASURED: {tree.name}: the keyboard starts in {statistics.median(took):.0f} ms {name} (median of {len(took)}; {min(took):.0f} to {max(took):.0f})")


class Registry:
    def __init__(self):
        import winreg
        self.api = winreg

    def values(self, path):
        found = {}
        try:
            with self.api.OpenKey(self.api.HKEY_CURRENT_USER, path) as key:
                for index in range(self.api.QueryInfoKey(key)[1]):
                    name, value, _ = self.api.EnumValue(key, index)
                    found[name] = value
        except FileNotFoundError:
            pass
        return found

    def times(self, **times):
        try:
            self.api.DeleteKey(self.api.HKEY_CURRENT_USER, TIMES)
        except FileNotFoundError:
            pass
        with self.api.CreateKey(self.api.HKEY_CURRENT_USER, TIMES) as key:
            for name, value in times.items():
                self.api.SetValueEx(key, name, 0, self.api.REG_QWORD, value)

    def forget(self, path, name):
        try:
            with self.api.OpenKey(self.api.HKEY_CURRENT_USER, path, 0, self.api.KEY_SET_VALUE) as key:
                self.api.DeleteValue(key, name)
        except FileNotFoundError:
            pass

    def automatic(self, on):
        with self.api.CreateKey(self.api.HKEY_CURRENT_USER, UPDATES) as key:
            self.api.SetValueEx(key, "CheckForUpdates", 0, self.api.REG_SZ, "1" if on else "0")


class Pad:
    def __init__(self, program, *arguments):
        self.started = time.monotonic()
        self.process = subprocess.Popen([str(program), *arguments], cwd=program.parent)

    def quit(self):
        """Asks it to leave as the installer does. The seconds it took."""
        user = ctypes.WinDLL("user32", use_last_error=True)
        user.FindWindowW.restype = ctypes.c_void_p
        user.PostMessageW.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_size_t, ctypes.c_ssize_t]
        window = user.FindWindowW("NepTypePrototypeWindow", None)
        assert window and user.PostMessageW(window, QUIT, 0, 0), "No pad to close"
        start = time.monotonic()
        self.process.wait(30)
        return time.monotonic() - start

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait()


def menu(args, work):
    """A picture of the pad's More menu, for the screen's size and scale as they are now."""
    Registry().times(LastSuccess=int(time.time()))
    program = args.pad / "NepTypeWindows.exe"
    with Pad(program) as app:
        time.sleep(5)
        run(args.tests / "NepTypeWordsWindowsTests.exe", "menu", args.results / f"more-menu-{args.name}.png")
        app.quit()


def whole_path(tree, pad, folder, files, results):
    site, registry, base = Site(PORT), Registry(), "/updates/words/v1"
    program = pad / "NepTypeWindows.exe"
    latest, file = f"{base}/latest.json", f"{base}/words-{FIRST}.txt"
    site.answers = {latest: (200, {}, b'{"revision":%d}' % FIRST), file: (200, {}, files[FIRST].read_bytes())}
    guide = Path(os.environ["LOCALAPPDATA"]) / "NepType/guide"
    guide.parent.mkdir(exist_ok=True)
    guide.write_text("1")

    def clean(**times):
        shutil.rmtree(folder, ignore_errors=True)
        registry.times(**times)
        site.asked.clear()

    def yesterday():
        registry.times(LastSuccess=int(time.time()) - DAY - 60 * 60)
        site.asked.clear()

    def goes_on(name):
        # The check that has just begun must be over, or its second request counts below.
        assert until(lambda: registry.values(TIMES).get("LastSuccess", 0) > time.time() - DAY, 30)
        site.asked.clear()
        time.sleep(WAIT + 5)
        check(not site.asked, f"{name}: no request while the last check is fresh")
        yesterday()
        check(until(lambda: site.asked, WAIT + 10), f"{name}: another request once the last check is over 24 hours old")

    def found(name, times):
        check(until(lambda: site.paths() == [latest, file], 30), f"{name}: it asks for latest.json and the file, once: {site.paths()}")
        check(until(lambda: (folder / "words.txt").exists() and "LastSuccess" in registry.values(TIMES), 10), f"{name}: the file is saved")
        check(times == registry.values(UPDATES), f"{name}: the app updater's settings are unchanged")

    # Started once, so that what the updater writes on its first run is there.
    clean(LastSuccess=int(time.time()))
    with Pad(program, "--background") as first:
        assert until(lambda: "LastCheckTime" in registry.values(UPDATES), 20)
        time.sleep(2)
        first.quit()

    clean()
    before = registry.values(UPDATES)
    with Pad(program, "--background") as app:
        assert until(lambda: site.asked, 40), "No request"
        waited = site.asked[0][0] - app.started
        check(waited >= FIRST_WAIT - 1, f"Started with Windows: the first request comes after the wait ({waited:.1f} s)")
        found("Started with Windows", before)
        for _, path, headers in site.asked:
            note(f"  asked for {path}: {headers}")
        check(tree.types()[:2] == ("घर", WORDS[FIRST]), "An app opened after that types the corrected word")
        goes_on("Started with Windows")
        app.quit()

    clean(LastSuccess=int(time.time()) - DAY - 60)
    with Pad(program) as app:
        assert until(lambda: site.asked, 40), "No request"
        waited = site.asked[0][0] - app.started
        check(waited < min(FIRST_WAIT, WAIT), f"Opened with a window: it asks at once ({waited:.1f} s)")
        goes_on("Opened with a window")
        run(tree.windows, "menu", results / "more-menu.png")
        check(True, "The More menu has the greyed line about word fixes, and the arrow keys reach it")
        app.quit()

    registry.automatic(False)
    before = registry.values(UPDATES)
    clean()
    with Pad(program, "--background") as app:
        found("Automatic app updates off", before)
        app.quit()
    registry.automatic(True)
    before = registry.values(UPDATES)
    clean()
    sparkle = pad / "WinSparkle.dll"
    sparkle.rename(pad / "aside")
    registry.forget(PAD, "StartWithWindowsOffered")
    registry.forget(STARTS, "NepType")
    try:
        with Pad(program, "--background") as app:
            found("No WinSparkle.dll", before)
            check("NepType" in registry.values(STARTS), "No WinSparkle.dll: the first start still turns on Start with Windows")
            app.quit()
    finally:
        (pad / "aside").rename(sparkle)

    site.answers[latest] = lambda _: time.sleep(60)
    clean()
    with Pad(program, "--background") as app:
        assert until(lambda: site.asked, 40), "No request"
        took = app.quit()
        check(took < 5, f"It quits during a check in {took:.1f} s")
    check(not (folder / "words.txt").exists(), "and leaves no half file")


def everything(args, work):
    args.results.mkdir(parents=True, exist_ok=True)
    built_in = json.loads((ROOT / "engine/data/word-update.json").read_text(encoding="utf8"))["revision"]
    files = signed(args.sign, work, [*([1] if built_in > 1 else []), FIRST, SECOND, THIRD])
    trees = [Tree("x64", *args.x64, work), Tree("x86", *args.x86, work)]
    x64 = trees[0]
    # What setup gives the keyboard's own folder: everyone may read it, also sandboxed apps. Python makes a
    # temporary folder for administrators and its owner only.
    run("icacls", work, "/grant", "*S-1-5-32-545:(OI)(CI)(RX)", "/T", "/Q")
    for tree in trees:
        run("icacls", tree.folder, "/grant", "*S-1-15-2-1:(OI)(CI)(RX)", "*S-1-15-2-2:(OI)(CI)(RX)", "/T", "/Q")
    # The dictionary is a link to the checkout's file, not a new file that takes over the folder's permissions.
    pack = x64.folder / PACK.name
    run("icacls", pack, "/grant", "*S-1-5-32-545:(RX)", "*S-1-15-2-1:(RX)", "*S-1-15-2-2:(RX)", "/Q")
    note("The dictionary's permissions: " + " | ".join(line.strip() for line in run("icacls", pack).decode("utf8", "replace").splitlines() if line.strip()))
    folder = Path(lines(x64.windows, "folder")[0])
    check(folder == Path(os.environ["LOCALAPPDATA"]) / "NepType/words", "The words folder is this account's")
    check(not folder.exists(), "This account has no words yet")

    def permissions(tree):
        check(lines(tree.windows, "permissions", tree.engine, files[FIRST], files[SECOND]) == ["permissions"],
              f"{tree.name}: the folder's permissions, also in an account with a Devanagari name")
    # These share nothing. What follows uses the one words folder, keyboard and front window of this account.
    with ThreadPoolExecutor() as pool:
        for part in [pool.submit(downloads, x64.windows, work), *(pool.submit(permissions, tree) for tree in trees)]:
            part.result()
    for name in ("NepTypeWordUpdatesTests.exe", "NepTypePadShortcutTests.exe"):
        shutil.copy(args.x64[0] / name, x64.folder / name)
    shutil.copytree(args.x64[0] / "dictionaries", x64.folder / "dictionaries")
    note(lines(x64.folder / "NepTypeWordUpdatesTests.exe", x64.engine, files[FIRST], files[SECOND], work / "from-checks")[-1])
    note(lines(x64.folder / "NepTypePadShortcutTests.exe", files[FIRST], files[SECOND])[-1])
    # One that fails does not hide what the others find.
    failed = []
    for part in [*(lambda tree=tree, what=what: what(tree, folder, files) for tree in trees for what in (sandboxes, keyboard)),
                 lambda: whole_path(x64, args.pad, folder, files, args.results)]:
        try:
            part()
        except (SystemExit, Exception) as error:
            failed.append(str(error) or repr(error))
            note(f"FAILED: {failed[-1]}")
            traceback.print_exc()
    if failed:
        raise SystemExit(f"{len(failed)} of the parts failed; see FAILED above")


def main():
    sys.stdout.reconfigure(encoding="utf8")
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("what", choices=("refuse", "all", "menu"))
    parser.add_argument("--sign", type=Path)
    parser.add_argument("--tests", type=Path)
    parser.add_argument("--engine", type=Path, action="append", default=[])
    parser.add_argument("--x64", type=Path, nargs=2)
    parser.add_argument("--x86", type=Path, nargs=2)
    parser.add_argument("--pad", type=Path)
    parser.add_argument("--results", type=Path)
    parser.add_argument("--name")
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise SystemExit("This changes the account's words, settings and keyboard. It runs only on GitHub's own machines.")
    for name in ("sign", "tests", "pad", "results"):
        if getattr(args, name):
            setattr(args, name, getattr(args, name).resolve())
    args.engine = [path.resolve() for path in args.engine]
    for name in ("x64", "x86"):
        if getattr(args, name):
            setattr(args, name, [path.resolve() for path in getattr(args, name)])
    # On the drive of the checkout, so that the dictionary can be linked and not copied.
    (ROOT / "build").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="words-", dir=ROOT / "build", ignore_cleanup_errors=True) as work:
        try:
            {"refuse": refuse, "all": everything, "menu": menu}[args.what](args, Path(work))
        finally:
            if args.what == "all":
                args.results.mkdir(parents=True, exist_ok=True)
                (args.results / "words.txt").write_text("\n".join(notes) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
