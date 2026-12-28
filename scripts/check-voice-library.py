#!/usr/bin/env python3
"""Checks that the voice library works offline, stores nothing and opens only its own runtime.

    python3 scripts/check-voice-library.py runtime               # imports of every pinned runtime file that is staged
    python3 scripts/check-voice-library.py library --target T FILE   # imports of the built, linked voice library
    python3 scripts/check-voice-library.py run [--runtime LIBRARY]   # a transcription with no network and no file writes
    python3 scripts/check-voice-library.py measure [--runtime LIBRARY] [--library FILE]   # time and memory

    python3 scripts/check-voice-library.py dictate [--runtime LIBRARY]   # two phrases in one dictation, and ten minutes of noise
    python3 scripts/check-voice-library.py audio [--runtime LIBRARY] --save FILE   # the audio the model is given for the clips
    python3 scripts/check-voice-library.py same-audio FILE FILE   # two builds gave the model the same audio
    python3 scripts/check-voice-library.py apple macosx           # what build-apple-voice.sh made; or iphoneos, iphonesimulator
    python3 scripts/check-voice-library.py android --ndk FOLDER   # builds and checks both phone architectures and the stub
    python3 scripts/check-voice-library.py swap                   # a build with another model in the manifest
    python3 scripts/check-voice-library.py stub                   # a build for a system without a runtime, with its tests
    python3 scripts/check-voice-library.py bundle FOLDER          # a signed app with the Intel runner and runtime library in it
    python3 scripts/check-voice-library.py allocator --runtime LIBRARY   # Linux: a C++ program keeps its memory functions
    python3 scripts/check-voice-library.py engine FILE            # the typing engine has nothing of the runtime

"run" is for macOS and Linux (where it needs strace, and root or sudo for an empty network)."""
import argparse
import ctypes
import hashlib
import importlib.util
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


fetcher = module("fetch_voice_runtime", ROOT / "scripts/fetch-voice-runtime.py")
MANIFEST = json.loads(fetcher.MANIFEST.read_text(encoding="utf8"))
TARGETS = MANIFEST["runtime"]["targets"]
RUNNER = ROOT / f"voice/target/release/neptype-voice-runner{'.exe' if sys.platform == 'win32' else ''}"

OPENS_LIBRARIES = r"dlopen|dlmopen|LoadLibrary\w*|LoadPackagedLibrary|LdrLoadDll|NSAddImage|NSLinkModule"
DENIED = re.compile(
    # Sockets and names.
    r"socket(pair)?|connect(x)?|bind|listen|accept4?|send(to|msg|mmsg|file)?|recv(from|msg|mmsg)?|shutdown|getpeername|getsockname|[gs]etsockopt|"
    r"getaddrinfo|freeaddrinfo|getnameinfo|gethostby\w+|getservby\w+|res_\w+|WSA\w+|GetAddrInfo\w*|inet_\w+|if_nametoindex|"
    # HTTP, TLS and the platforms' own loading.
    r"curl_\w+|SSL_\w+|TLS_\w+|BIO_\w+|mbedtls_\w+|gnutls_\w+|SSL[A-Z]\w+|tls_(init|client|server|config|connect|handshake|read|write|close)\w*|nw_\w+|CFSocket\w*|CFStream\w*|CFReadStream\w*|CFWriteStream\w*|"
    r"CFURLConnection\w*|CFHTTP\w*|CFHost\w*|CFNetwork\w*|SCNetwork\w*|OBJC_CLASS_\$_(NSURL\w*|NSStream|NSTask|WK\w+)|WinHttp\w*|Internet\w+|Http\w+|URLDownload\w*|"
    # Other programs.
    r"v?fork|exec[vl]\w*|fexecve|posix_spawn\w*|system|popen|_?w?system|_?w?popen|_?w?(exec|spawn)[vl]\w*|CreateProcess\w*|ShellExecute\w*|WinExec|"
    + OPENS_LIBRARIES)
DENIED_DLLS = re.compile(r"(ws2_32|wsock32|winhttp|wininet|urlmon|secur32|schannel|iphlpapi|dnsapi|mswsock)\.dll", re.I)

# Imports that look like more than they are, tied to the exact file that was looked at.
_DLSYM = ("called once, on what is already loaded, for __cxa_thread_atexit_impl of the C++ runtime",)
RUNTIME_REASONS = {
    ("239f2e5d2b7b58c82a6b2a6b2d226847db05b526394b5abe2fa732f798f7f1c9", "dlsym"): _DLSYM[0],
    ("ab80d4be971aaded776330ce9a5541c57c99406199ee5c68d48dd7e42e8d2b12", "dlsym"): _DLSYM[0],
}
_SYSCALL = {"x86_64": "called only for arch_prctl (a processor feature) and gettid", "aarch64": "called only for gettid and rt_sigprocmask"}
for _target, _entry in TARGETS.items():
    if "linux-gnu" in _target or "linux-musl" in _target:
        RUNTIME_REASONS[(_entry["library"]["sha256"], "syscall")] = _SYSCALL[_target.split("-")[0]]
# The same for the voice library: what the Rust standard library uses, by target.
LIBRARY_REASONS = {
    "dlsym": (r"apple|linux|android", "the Rust standard library asks for newer system functions with it, in what is already loaded"),
    "syscall": (r"linux|android", "the Rust standard library waits for locks (futex) and gets random hash seeds with it"),
}


class Bad(Exception):
    pass


def tool(name):
    """An LLVM tool. The nm of macOS prints nothing for files of other systems, so only LLVM's will do."""
    root = subprocess.run(["rustc", "--print", "sysroot"], capture_output=True, text=True).stdout.strip() if shutil.which("rustc") else ""
    places = sorted(Path(root).glob(f"lib/rustlib/*/bin/{name}*")) if root else []
    for path in [*map(str, places), shutil.which(name)]:
        if path:
            return path
    if sys.platform == "darwin":
        found = subprocess.run(["xcrun", "-f", name], capture_output=True, text=True).stdout.strip()
        if found:
            return found
    raise Bad(f"{name} is missing: rustup component add llvm-tools")


def output(*command):
    done = subprocess.run([str(part) for part in command], capture_output=True)
    if done.returncode:
        raise Bad(f"{Path(str(command[0])).name} cannot read {command[-1]}")
    return done.stdout.decode("utf8", "replace")


def imports(path):
    """Names a binary takes from elsewhere, without leading underscores and versions."""
    path = Path(path)
    if path.suffix in (".dll", ".exe"):
        text = output(tool("llvm-objdump"), "-p", path).split("The Import Tables:")[-1].split("Export Table:")[0]
        libraries = set(re.findall(r"DLL Name: (\S+)", text))
        return set(re.findall(r"^\s+[0-9a-f]+\s+([A-Za-z_?@$][\w?@$]*)\s*$", text, re.M | re.I)), libraries
    kind = path.read_bytes()[:4]
    options = ["-D"] if kind == b"\x7fELF" else []
    if kind != b"\x7fELF" and path.suffix != ".a":
        libraries = set(re.findall(r"^\s+(/\S+|@\S+) \(compat", output(tool("llvm-objdump"), "--macho", "--dylibs-used", path), re.M))
    elif kind == b"\x7fELF":
        libraries = set(re.findall(r"NEEDED\s+(\S+)", output(tool("llvm-objdump"), "-p", path)))
    else:
        libraries = set()
    text = output(tool("llvm-nm"), "--undefined-only", "--format=just-symbols", *options, path)
    # An archive's members use each other: what one of them defines is not an import.
    defined = set(output(tool("llvm-nm"), "--defined-only", "--format=just-symbols", path).split()) if path.suffix == ".a" else set()
    return {name.split("@")[0] for name in text.split() if name not in defined and not name.endswith(":")}, libraries


def plain(name):
    return name.lstrip("_")


def check_imports(path, known, allowed):
    """Raises unless `known` is imported and nothing denied is, except names for which
    `allowed(name)` gives a reason. Returns the reasons used."""
    names, libraries = imports(path)
    if known not in {plain(name) for name in names}:
        raise Bad(f"{path}: {known} is not listed, so the tool did not read this file properly")
    reasons, bad = {}, sorted(library for library in libraries if DENIED_DLLS.fullmatch(library))
    for name in sorted(names):
        if DENIED.fullmatch(plain(name)) or plain(name) in ("dlsym", "syscall"):
            reason = allowed(plain(name))
            if reason:
                reasons[plain(name)] = reason
            else:
                bad.append(name)
    if bad:
        raise Bad(f"{path} imports what the voice library must not use: {', '.join(bad)}")
    return names, reasons


def runtime():
    done = 0
    for target, entry in TARGETS.items():
        path = fetcher.STAGE / target / (entry["library"]["file"] if "library" in entry else "libcactus.a")
        if not path.is_file():
            continue
        pin = entry.get("library") or entry["archive"]
        if not fetcher.verifies(path, pin):
            raise Bad(f"{path} is not the pinned file")
        names, reasons = check_imports(path, "fopen", lambda name: RUNTIME_REASONS.get((pin["sha256"], name)))
        done += 1
        print(f"{target}: {len(names)} imports, none denied" + "".join(f"; {name}: {why}" for name, why in reasons.items()))
    if not done:
        raise Bad("no runtime file is staged: run scripts/fetch-voice-runtime.py")


def library(path, target):
    shared = TARGETS.get(target, {}).get("link") == "shared"

    def allowed(name):
        if re.fullmatch(OPENS_LIBRARIES, name) and shared:
            return "opens the pinned runtime library at the configured path"
        where, reason = LIBRARY_REASONS.get(name, ("(?!)", ""))
        return reason if re.search(where, target) else None
    names, reasons = check_imports(path, "GetLastError" if "windows" in target else "memcpy" if "apple" not in target else "malloc", allowed)
    if "linux-gnu" in target:
        versions = {tuple(map(int, version.split("."))) for version in re.findall(r"GLIBC_([\d.]+)", output(tool("llvm-objdump"), "-p", path))}
        print("newest glibc needed:", ".".join(map(str, max(versions))))
        if os.environ.get("NEPTYPE_OLDEST_GLIBC") and max(versions) > tuple(map(int, os.environ["NEPTYPE_OLDEST_GLIBC"].split("."))):
            raise Bad(f"{path} needs a newer glibc than {os.environ['NEPTYPE_OLDEST_GLIBC']}")
    print(f"{target}: {len(names)} imports, none denied" + "".join(f"; {name}: {why}" for name, why in reasons.items()))


# macOS itself opens the one device that is allowed when any program starts.
MAC_RULES = ('(version 1)(allow default)(deny network* (with send-signal SIGKILL))(deny file-write* (with send-signal SIGKILL))'
             '(allow file-write* (literal "/dev/dtracehelper"))')
# What a program that opens a connection or writes a file would do. If it is not caught, or if a
# program that does neither is, the check proves nothing.
CONTROLS = {
    "harmless": "print('nothing')",
    "network": "import socket; socket.create_connection(('127.0.0.1', 9), 1)",
    "file": "open('left-behind', 'w').write('x')",
}
TRACED = "openat,open,creat,mkdir,mkdirat,unlink,unlinkat,rename,renameat,renameat2,link,linkat,symlink,symlinkat,truncate,ftruncate,mknod,mknodat,chmod,fchmod,fchmodat,utimensat,socket,connect,sendto"


def suspicious(trace):
    """Lines of a trace that write, create or remove a file or use the network."""
    return [line for line in trace.splitlines() if re.search(r"\b\w+\(", line)
            and (not re.search(r"\bopen(at)?\(", line) or re.search(r"O_(WRONLY|RDWR|CREAT|TRUNC|APPEND)", line))
            and not re.search(r'"/dev/(null|tty)"', line) and "+++" not in line and "---" not in line and "resumed" not in line]


def confined(command, folder):
    """Runs a command with no network and no file writes, in empty folders. Returns its result
    and what it tried."""
    home, temporary, work = (folder / name for name in ("home", "tmp", "work"))
    for place in (home, temporary, work):
        place.mkdir()
    environment = {"HOME": str(home), "TMPDIR": str(temporary), "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"}
    trace = folder / "trace"
    if sys.platform == "darwin":
        wrapped = ["/usr/bin/sandbox-exec", "-p", MAC_RULES, *command]
    else:
        me = [] if os.getuid() == 0 else ["sudo", "-n", "-u", f"#{os.getuid()}"]
        wrapped = [*me[:2], "unshare", "-n", *me, "env", *(f"{k}={v}" for k, v in environment.items()),
                   shutil.which("strace") or "strace", "-f", "-qq", "-o", str(trace), "-e", "trace=" + TRACED, *command]
    done = subprocess.run(wrapped, cwd=work, env=environment, capture_output=True)
    tried = suspicious(trace.read_text(errors="replace")) if trace.is_file() else ["killed"] if done.returncode < 0 else []
    left = [str(path.relative_to(folder)) for place in (home, temporary, work) for path in place.rglob("*")]
    return done, tried + left


def runner_command(library_path):
    return [str(Path(os.environ.get("NEPTYPE_VOICE_RUNNER", RUNNER)).resolve()), "--model", str(fetcher.STAGE / "voice-model.bin")] + (["--runtime", str(Path(library_path).resolve())] if library_path else [])


def clip_paths(count):
    clips = module("voice_clips", ROOT / "evaluation/voice/clips.py")
    entry = json.loads((ROOT / "evaluation/voice/manifest.json").read_text(encoding="utf8"))["fleurs"]
    return [str(path) for path in list(clips.fetch_fleurs(entry).values())[:count]]


def run(library_path):
    if sys.platform not in ("darwin", "linux"):
        raise Bad("this check runs on macOS and Linux; Windows is covered by the import check")
    for name, code in CONTROLS.items():
        with tempfile.TemporaryDirectory() as folder:
            _, tried = confined([sys.executable, "-B", "-c", code], Path(folder).resolve())
        if bool(tried) == (name == "harmless"):
            raise Bad(f"the {name} control gave {tried[:3]}, so this check would prove nothing")
    recordings = clip_paths(3)
    command = runner_command(library_path)
    free = subprocess.run(command + recordings, capture_output=True, check=True).stdout.decode("utf8")
    words = lambda text: [json.loads(line)["text"] for line in text.splitlines()[1:]]
    said = words(free)
    if len(said) != 3 or not all(said):
        raise Bad("the recordings gave no text")
    for options in ([], ["--continuous"], ["--no-text"], ["--no-text", "--cancel"]):
        with tempfile.TemporaryDirectory() as folder:
            done, tried = confined(command + options + recordings, Path(folder).resolve())
        if done.returncode or tried:
            raise Bad(f"{' '.join(options) or 'a transcription'} with nothing allowed: status {done.returncode}, tried {tried[:5]}")
        printed = done.stdout.decode("utf8")
        if not options and words(printed) != said:
            raise Bad("the text differs without network and file writes")
        if done.stderr:
            raise Bad("something was printed as an error")
        if "--no-text" in options:
            spoken = {word for text in said for word in text.split() if len(word) > 3}
            if any(word in printed for word in spoken):
                raise Bad("the library printed words of the transcript")
    print("Transcribed the same text with no network and no file writes; no file was left and nothing else was printed")


def samples_of(path):
    """A FLEURS clip as 16-bit samples."""
    data = Path(path).read_bytes()
    start = data.index(b"data") + 8
    floats = struct.unpack(f"<{(len(data) - start) // 4}f", data[start:start + (len(data) - start) // 4 * 4])
    return struct.pack(f"<{len(floats)}h", *(max(-32768, min(32767, round(value * 32767))) for value in floats))


AUDIO_RATES = (16000, 48000)
ONE_STEP = 1 / 32768


def audio(library_path, save):
    """Writes the 16 kHz audio the library hands to the model, for every clip at each rate."""
    count = len(json.loads((ROOT / "evaluation/voice/manifest.json").read_text(encoding="utf8"))["fleurs"]["clips"])
    paths = clip_paths(count)
    with open(save, "wb") as file:
        for rate in AUDIO_RATES:
            written = subprocess.run(runner_command(library_path) + ["--samples", "--rate", str(rate), *paths], capture_output=True, check=True).stdout
            recordings = recordings_in(written)
            if len(recordings) != count or not all(recordings):
                raise Bad(f"at {rate} Hz not every clip gave the model audio")
            file.write(written)
    print(f"Wrote the model's audio for {count} clips at {' and '.join(map(str, AUDIO_RATES))} Hz")


def recordings_in(data):
    at, found = 0, []
    while at < len(data):
        size, = struct.unpack_from("<I", data, at)
        if at + 4 + size * 4 > len(data):
            raise Bad("a file of the model's audio is cut off")
        found.append(struct.unpack_from(f"<{size}f", data, at + 4))
        at += 4 + size * 4
    return found


def same_audio(first, second):
    """Two builds must hand the model the same audio: no sample may differ by more than one
    16-bit step."""
    first, second = (recordings_in(Path(path).read_bytes()) for path in (first, second))
    if not first or [len(samples) for samples in first] != [len(samples) for samples in second]:
        raise Bad("the builds gave the model another number of recordings or of samples")
    most = 0.0
    for one, other in zip(first, second):
        for a, b in zip(one, other):
            difference = abs(a - b)
            if not difference <= ONE_STEP:
                raise Bad(f"the audio for the model differs by {difference / ONE_STEP:.2f} 16-bit steps")
            most = max(most, difference)
    print(f"Both builds gave the model the same audio in {len(first)} recordings; largest difference {most / ONE_STEP:.4f} 16-bit steps")


def dictate(library_path):
    """The microphone rules every platform follows, as the runner applies them."""
    command = runner_command(library_path) + ["--pcm-rate", "16000"]
    read = lambda *more: json.loads(subprocess.run(command + list(more), capture_output=True, check=True).stdout.splitlines()[-1])
    first, second = (samples_of(path) for path in clip_paths(2))
    with tempfile.TemporaryDirectory() as folder:
        recording = Path(folder) / "recording"
        recording.write_bytes(second)
        alone = read(str(recording))["text"].split()
        recording.write_bytes(first + bytes(32000 * 4) + second + bytes(32000 * 10))
        two = read("--continuous", str(recording))
        if [phrase["status"] for phrase in two["phrases"]] != ["ok", "ok"] or two["phrases"][1]["text"].split()[0] != alone[0]:
            raise Bad(f"two phrases gave {[(phrase['status'], len(phrase['text'].split())) for phrase in two['phrases']]} or lost a first word")
        if two["off"] != "nothing heard":
            raise Bad(f"after 8 s of silence the microphone was turned off by: {two['off']}")
        # A room that is loud every other second, so that the gate keeps hearing something.
        burst = os.urandom(32000)
        quiet = bytes(byte if at % 2 == 0 else 0 for at, byte in enumerate(os.urandom(32000)))
        recording.write_bytes((burst + quiet) * 300)
        noise = read("--continuous", str(recording))
        if noise["off"] not in ("limit", "no text", "longest dictation", "nothing heard") or noise["off_ms"] > 300_000:
            raise Bad(f"ten minutes of noise: {noise['off']} after {noise['off_ms']} ms")
    print(f"Two phrases kept their first words; ten minutes of noise turned the microphone off after {noise['off_ms'] / 1000:.0f} s "
          f"({noise['off']}), with {sum(len(phrase['text'].split()) for phrase in noise['phrases'])} words")


def measure(library_path, built):
    budgets = json.loads((ROOT / "evaluation/voice/budgets.json").read_text(encoding="utf8"))
    with tempfile.TemporaryDirectory() as folder:
        speech = b"".join(samples_of(path) for path in clip_paths(12))
        for seconds in (15, 30):
            (Path(folder) / f"{seconds}").write_bytes(speech[:32000 * seconds])
        command = runner_command(library_path) + ["--pcm-rate", "16000"]
        read = lambda *more: json.loads(subprocess.run(command + list(more), capture_output=True, check=True).stdout.splitlines()[-1])
        short, long = read("--measure", f"{folder}/15"), read("--measure", f"{folder}/30")
        fed = read("--rate", "48000", "--chunk-ms", "1000", f"{folder}/30")
    used = str(short["threads_used"])
    result = {
        "load_ms": round(max(short["load_ms"], long["load_ms"]), 1),
        "finish_15_s_ms": round(short["finish_ms"][used]["slowest_ms"], 1),
        "finish_15_s_ms_by_threads": {count: round(value["median_ms"], 1) for count, value in short["finish_ms"].items()},
        "threads_used": short["threads_used"],
        "extra_memory_30_s_mb": round(long["extra_memory"] / 1e6, 1) if long["extra_memory"] else None,
        "feed_1_s_48000_ms": round(fed["slowest_feed_ms"], 3),
        "partial_ms": round(max(short["slowest_partial_ms"], long["slowest_partial_ms"]), 3),
    }
    if built:
        files = [Path(built)] + ([Path(library_path)] if library_path else [])
        result["library_mb"] = round(sum(path.stat().st_size for path in files) / 1e6, 2)
    print(json.dumps(result, indent=1))
    print("Budgets, and what the reference device measured (a virtual machine's figures are not a budget met):")
    device = budgets["reference_devices"][0]
    for name, limit in budgets["budgets"].items():
        print(f"  {name}: here {result.get(name)}, reference {device['measured'].get(name)}, budget {limit}")


# Imports of the linked Apple library that the pinned runtime library for macOS 11 does not have.
# None is newer than macOS 13 or iOS 17, the oldest systems of the apps.
APPLE_REVIEWED = {
    # The Rust standard library as one group: it supports macOS 11 and iOS 10 itself.
    **dict.fromkeys("""_Unwind_Backtrace _Unwind_GetDataRelBase _Unwind_GetIP _Unwind_GetIPInfo _Unwind_GetLanguageSpecificData
        _Unwind_GetRegionStart _Unwind_GetTextRelBase _Unwind_RaiseException _Unwind_SetGR _Unwind_SetIP __error _dyld_get_image_header
        _dyld_get_image_name _dyld_get_image_vmaddr_slide _dyld_image_count abort calloc close closedir dirfd dispatch_release
        dispatch_semaphore_create dispatch_semaphore_signal dispatch_semaphore_wait free fstat getcwd getenv getpagesize log10f malloc open
        opendir posix_memalign pthread_mutex_destroy pthread_mutex_init pthread_mutex_lock pthread_mutex_trylock pthread_mutex_unlock
        pthread_mutexattr_destroy pthread_mutexattr_init pthread_mutexattr_settype pthread_threadid_np readdir realloc stat strerror_r sysconf
        write writev dlopen dlsym""".split(), "macOS 11, iOS 10"),
    "__chkstk_darwin": "macOS 10.15, iOS 13",
    "_dso_handle": "from the linker",
    "bzero": "macOS 10.0, iOS 2",
    "sysctlbyname": "macOS 10.3, iOS 2",
}


def link_apple(platform, arch, source, output_path, *libraries):
    lowest = {"macosx": "macos13.0", "iphoneos": "ios17.0", "iphonesimulator": "ios17.0-simulator"}[platform]
    done = subprocess.run(["xcrun", "--sdk", platform, "clang", "-target", f"{arch}-apple-{lowest}", "-I", str(ROOT / "shared/include"),
                           str(ROOT / "voice/tests" / source), *map(str, libraries), "-lc++", "-dead_strip", "-o", str(output_path)],
                          capture_output=True, text=True)
    if done.returncode:
        raise Bad(f"{source} does not link for {platform} {arch}: {done.stderr[-600:]}")


def apple(platform):
    built = ROOT / f"build/voice-apple/{platform}/libneptype_voice.a"
    engine_built = ROOT / f"build/rust-apple/{platform}/libneptype_engine.a"
    old, _ = imports(fetcher.STAGE / "x86_64-apple-darwin/libcactus.dylib")
    old = {plain(name) for name in old}
    header = set(re.findall(r"^[^/ ].*[ *](neptype_voice_\w+)\(", (ROOT / "shared/include/neptype_voice.h").read_text(), re.M))
    for arch in output("xcrun", "lipo", "-archs", built).split():
        visible = {name.strip().lstrip("_") for name in output(tool("llvm-nm"), "--defined-only", "--extern-only", "--format=just-symbols", f"--arch={arch}", built).split() if not name.endswith(":")}
        if visible != header:
            raise Bad(f"{arch}: these are visible and should not be, or the other way round: {sorted(visible ^ header)[:9]}")
        with tempfile.TemporaryDirectory() as folder:
            program = Path(folder) / "voice"
            link_apple(platform, arch, "voice_only.c", program, built)
            target = {"macosx": f"{'aarch64' if arch == 'arm64' else arch}-apple-darwin", "iphoneos": "aarch64-apple-ios",
                      "iphonesimulator": "aarch64-apple-ios-sim" if arch == "arm64" else "x86_64-apple-ios"}[platform]
            library(program, target)
            names, _ = imports(program)
            # Older systems' variants of a function have a suffix ($INODE64).
            new = {plain(name) for name in names} - old - {plain(name) for name in APPLE_REVIEWED}
            new = {name for name in new if name.split("$")[0] not in APPLE_REVIEWED}
            if new:
                raise Bad(f"{platform} {arch} imports functions nobody has checked on the oldest systems: {', '.join(sorted(new))}")
            both = Path(folder) / "both"
            link_apple(platform, arch, "both_libraries.c", both, engine_built, built)
            if platform == "macosx":
                (Path(folder) / "clip.wav").write_bytes(bytes(44) + samples_of(clip_paths(1)[0]))
                said = output("arch", f"-{arch}", both, fetcher.STAGE / "voice-model.bin", Path(folder) / "clip.wav",
                              fetcher.STAGE / "x86_64-apple-darwin/libcactus.dylib")
                if json.loads(said.splitlines()[1])["status"] != "ok":
                    raise Bad(f"{arch}: the program with both libraries gave no text")
        print(f"{platform} {arch}: links with the typing engine" + (" and transcribes" if platform == "macosx" else ""))


def android(ndk):
    bin_folder = next(Path(ndk).glob("toolchains/llvm/prebuilt/*/bin"))
    for target, clang in (("aarch64-linux-android", "aarch64-linux-android28-clang"), ("armv7-linux-androideabi", "armv7a-linux-androideabi28-clang"),
                          ("x86_64-linux-android", "x86_64-linux-android28-clang")):
        environment = dict(os.environ, **{f"CARGO_TARGET_{target.upper().replace('-', '_')}_LINKER": str(bin_folder / clang)})
        subprocess.run([sys.executable, str(ROOT / "scripts/fetch-voice-runtime.py"), "--no-model", "--target", target], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["rustup", "target", "add", target], check=True, capture_output=True, cwd=ROOT)
        subprocess.run(["cargo", "rustc", "--quiet", "--lib", "--crate-type", "cdylib", "--locked", "--release", "--target", target,
                        "--manifest-path", str(ROOT / "voice/Cargo.toml")], check=True, env=environment)
        built = ROOT / f"voice/target/{target}/release/libneptype_voice.so"
        library(built, target)
        with tempfile.TemporaryDirectory() as folder:
            done = subprocess.run([str(bin_folder / clang), "-I", str(ROOT / "shared/include"), str(ROOT / "voice/tests/voice_only.c"), str(built),
                                   "-Wl,--no-undefined", "-o", f"{folder}/voice"], capture_output=True, text=True)
            if done.returncode:
                raise Bad(f"no program links for {target}: {done.stderr[-600:]}")
        print(f"{target}: a program links, {built.stat().st_size / 1e6:.2f} MB")


def stub():
    """The library for a system the manifest does not name, built with nothing fetched, and its tests."""
    with tempfile.TemporaryDirectory() as folder:
        copy = Path(folder).resolve() / "voice"
        shutil.copytree(ROOT / "voice", copy, ignore=shutil.ignore_patterns("target"))
        manifest = json.loads((copy / "vendor/manifest.json").read_text(encoding="utf8"))
        manifest["runtime"]["targets"] = {}
        (copy / "vendor/manifest.json").write_text(json.dumps(manifest), encoding="utf8")
        done = subprocess.run(["cargo", "test", "--quiet", "--locked", "--test", "library", "--manifest-path", str(copy / "Cargo.toml")], capture_output=True, text=True)
        if done.returncode or "2 passed" not in done.stdout:
            raise Bad("the stub's tests failed: " + (done.stdout + done.stderr)[-900:])
    print("The stub builds with nothing fetched and refuses everything as the contract says")


def bundle(folder):
    """An app as a Mac gets it: signing changes the runtime library, which must still load."""
    app = Path(folder) / "Voice.app/Contents"
    pinned = fetcher.STAGE / "x86_64-apple-darwin/libcactus.dylib"
    for name in ("MacOS", "Frameworks"):
        (app / name).mkdir(parents=True, exist_ok=True)
    (app / "Info.plist").write_text('<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>neptype-voice-runner</string>'
                                    "<key>CFBundleIdentifier</key><string>com.neptype.voice-check</string></dict></plist>\n")
    shutil.copyfile(pinned, app / "Frameworks/libcactus.dylib")
    shutil.copy(ROOT / "voice/target/x86_64-apple-darwin/release/neptype-voice-runner", app / "MacOS/neptype-voice-runner")
    for part in (app / "Frameworks/libcactus.dylib", app.parent):
        output("codesign", "--force", "--sign", "-", part)
    output("codesign", "--verify", "--strict", app.parent)
    if fetcher.verifies(app / "Frameworks/libcactus.dylib", TARGETS["x86_64-apple-darwin"]["library"]):
        raise Bad("signing did not change the runtime library, so this proves nothing")
    print(app / "MacOS/neptype-voice-runner", app / "Frameworks/libcactus.dylib")


def allocator(library_path):
    """The runtime library has its own operator new: a program that opens it must keep the system's."""
    with tempfile.TemporaryDirectory() as folder:
        program = Path(folder) / "host"
        output(shutil.which("g++") or "c++", ROOT / "voice/tests/allocator.cpp", "-std=c++11", "-ldl", "-o", program)
        done = subprocess.run([str(program), str(ROOT / "voice/target/release/libneptype_voice.so"), str(Path(library_path).resolve()),
                               str(fetcher.STAGE / "voice-model.bin")], capture_output=True, text=True)
    if done.returncode:
        raise Bad(f"the memory functions of a program changed: {done.stdout[-300:]}")
    print("A program that uses the system's C++ library keeps its memory functions")


def swap():
    """Another model in the manifest, and nothing else changed: the library names it and refuses the first one."""
    with tempfile.TemporaryDirectory() as folder:
        copy = Path(folder).resolve() / "voice"
        shutil.copytree(ROOT / "voice", copy, ignore=shutil.ignore_patterns("target"))
        (copy.parent / "build").symlink_to(ROOT / "build", target_is_directory=True)
        other = Path(folder) / "other-model"
        other.write_bytes(b"another model" * 1000)
        manifest = json.loads((copy / "vendor/manifest.json").read_text(encoding="utf8"))
        model = manifest["model"]
        model["id"], model["revision"] = "another-model", "0" * 40
        model["file"].update(size=other.stat().st_size, sha256=hashlib.sha256(other.read_bytes()).hexdigest())
        (copy / "vendor/manifest.json").write_text(json.dumps(manifest), encoding="utf8")
        subprocess.run(["cargo", "build", "--quiet", "--lib", "--locked", "--release", "--manifest-path", str(copy / "Cargo.toml")], check=True)
        name = {"darwin": "libneptype_voice.dylib", "win32": "neptype_voice.dll"}.get(sys.platform, "libneptype_voice.so")
        built = ctypes.CDLL(str(copy / "target/release" / name))
        built.neptype_voice_model_id.restype = ctypes.c_char_p
        said = built.neptype_voice_model_id().decode()
        runtime_file = next((fetcher.STAGE / fetcher.host_target()).glob("libcactus.*"))
        built.neptype_voice_set_runtime_library(str(runtime_file).encode())
        first = built.neptype_voice_load_path(str(fetcher.STAGE / "voice-model.bin").encode())
        # The made-up file passes the pin and only the runtime can refuse it.
        second = built.neptype_voice_load_path(str(other).encode())
        if (said, first, second) != ("another-model@" + "0" * 40, -4, -6):
            raise Bad(f"after a swap: {said}, the first model gave {first}, the new one {second}")
    print("A build with another model names it, refuses the first model and accepts the new file's pin")


def engine(path):
    names = output(tool("llvm-nm"), "--format=just-symbols", *(["-D"] if Path(path).suffix == ".so" else []), path)
    if "neptype_engine_voice_text" not in names:
        raise Bad(f"{path}: the engine's own functions are not listed")
    if re.search(r"cactus|neptype_voice_", names):
        raise Bad(f"{path} has something of the speech runtime")
    print("The typing engine has nothing of the speech runtime or the voice library")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("runtime")
    commands.add_parser("swap")
    commands.add_parser("stub")
    commands.add_parser("allocator").add_argument("--runtime", required=True)
    commands.add_parser("bundle").add_argument("folder")
    commands.add_parser("engine").add_argument("file")
    commands.add_parser("apple").add_argument("platform", choices=["macosx", "iphoneos", "iphonesimulator"])
    commands.add_parser("android").add_argument("--ndk", required=True)
    built = commands.add_parser("library")
    built.add_argument("--target", required=True)
    built.add_argument("file")
    compared = commands.add_parser("same-audio")
    compared.add_argument("first")
    compared.add_argument("second")
    for name in ("run", "dictate", "measure", "audio"):
        command = commands.add_parser(name)
        command.add_argument("--runtime")
        if name == "audio":
            command.add_argument("--save", required=True, help="write the audio to this file")
        if name == "measure":
            command.add_argument("--library")
    args = parser.parse_args()
    try:
        if args.command == "runtime":
            runtime()
        elif args.command == "library":
            library(args.file, args.target)
        elif args.command == "swap":
            swap()
        elif args.command == "allocator":
            allocator(args.runtime)
        elif args.command == "stub":
            stub()
        elif args.command == "bundle":
            bundle(args.folder)
        elif args.command == "engine":
            engine(args.file)
        elif args.command == "apple":
            apple(args.platform)
        elif args.command == "android":
            android(args.ndk)
        elif args.command == "run":
            run(args.runtime)
        elif args.command == "audio":
            audio(args.runtime, args.save)
        elif args.command == "same-audio":
            same_audio(args.first, args.second)
        elif args.command == "dictate":
            dictate(args.runtime)
        else:
            measure(args.runtime, args.library)
    except Bad as problem:
        raise SystemExit(f"FAILED: {problem}")


if __name__ == "__main__":
    main()
