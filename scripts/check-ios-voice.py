#!/usr/bin/env python3
"""Checks the voice typing parts of the iPhone app and its keyboard.

    python3 scripts/check-ios-voice.py source              # the sources and the project; needs no Mac
    python3 scripts/check-ios-voice.py app NepTypeMobile.app       # a built device app
    python3 scripts/check-ios-voice.py app NepTypeMobile.app --without     # one built with NEPTYPE_VOICE=0
        --compare OTHER.app       # what the voice library adds to the app without it
        --keyboard-before OLD.appex   # what voice typing adds to the keyboard
    python3 scripts/check-ios-voice.py values              # what the build does for every value of NEPTYPE_VOICE"""
import argparse
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IOS = ROOT / "platforms/ios"
MANIFEST = json.loads((ROOT / "voice/vendor/manifest.json").read_text(encoding="utf8"))
MODEL = MANIFEST["model"]
NOTICES = ("RUNTIME-LICENSE", "MODEL-LICENSE", "MODEL-NOTICE")
RUNTIME = b"cactus_load"  # only the real library has it
MOST_LIBRARY = 6_000_000  # for one architecture, with its runtime
MOST_KEYBOARD = 300_000

# Written so that a sentence in a comment does not match.
NETWORK = re.compile(r"\b(?:URLSession|URLRequest|URLConnection|NSURLSession|NWConnection|NWListener|NWBrowser|NWPathMonitor|CFHTTP\w*|CFSocket\w*|"
                     r"CFStreamCreatePair\w*|CFNetwork|WKWebView|SFSafariViewController|MultipeerConnectivity|getaddrinfo|PostHog\w*|AppAnalytics|WordUpdates|BGTaskScheduler)\b"
                     r"|\b(?:socket|connect|sendto)\(|^\s*import\s+(?:Network|CFNetwork|WebKit|BackgroundTasks)\b", re.M)
NETWORK_SYMBOL = re.compile(r"_(?:OBJC_CLASS_\$_(?:NSURL(?:Session|Connection|Request|Download)\w*|NSMutableURLRequest|WKWebView|BG\w*Task\w*|PH\w+|PostHog\w*)|"
                            r"socket|connect|sendto|sendmsg|getaddrinfo|gethostbyname\w*|nw_\w+|CFHTTP\w+|CFSocket\w+|CFReadStreamCreateForHTTP\w+|CFStreamCreatePair\w+)")
NETWORK_LIBRARY = re.compile(r"/(?:CFNetwork|Network|WebKit|SafariServices|MultipeerConnectivity|BackgroundTasks)\.framework/|PostHog")
# Voice code hands its text to the text field and to nothing else.
KEEPS_TEXT = re.compile(r"\b(?:print|debugPrint|dump|NSLog|os_log|os_signpost|Logger|OSLog|FileHandle|NSKeyedArchiver|UIPasteboard|AVAudioRecorder|AVAudioFile)\b\s*[(.]"
                        r"|\.write\(to|\.createFile\(|\bfopen\(|^\s*import\s+(?:os|OSLog|CoreData|SwiftData)\b", re.M)
# Functions Apple wants a reason for, with the group each belongs to.
REASONS = {"UserDefaults": r"_OBJC_CLASS_\$_NSUserDefaults", "SystemBootTime": r"_mach_absolute_time|systemUptime",
           "FileTimestamp": r"_(?:f|l)?stat(?:at)?(?:\$\w+)?|_f?getattrlist\w*", "DiskSpace": r"_f?stat(?:fs|vfs)(?:\$\w+)?"}


def need(true, what):
    if not true:
        raise SystemExit("FAILED: " + what)


def output(*command):
    return subprocess.run([str(part) for part in command], check=True, capture_output=True, text=True).stdout


def code_only(text):
    """Swift without its comments. Texts in quotes stay, as an address in one would count."""
    return re.sub(r"/\*.*?\*/|(?<!:)//[^\n]*", "", text, flags=re.S)


def found(pattern, paths):
    return [f"{path.name}: {match.group(0).strip()}" for path in paths for match in pattern.finditer(code_only(path.read_text(encoding="utf8")))]


def check_background(app, keyboard, identifier):
    """What iOS may start the app for: a voice session, and the word check about once a day."""
    need(app.get("UIBackgroundModes") == ["audio", "fetch"], f"the app's background modes are {app.get('UIBackgroundModes')}, not audio and fetch")
    need(app.get("BGTaskSchedulerPermittedIdentifiers") == [identifier + ".words"], "the app's only background task is not the word check")
    need(not {"UIBackgroundModes", "BGTaskSchedulerPermittedIdentifiers"} & set(keyboard), "the keyboard has a background mode or task")


# The sources

def compiled(project):
    """{target: names of the files it compiles}."""
    names = dict(re.findall(r"^\s*(\w{24}) = \{isa = PBXBuildFile; fileRef = (\w{24});", project, re.M))
    paths = {key: path.strip('"') for key, path in re.findall(r"^\s*(\w{24}) = \{isa = PBXFileReference;[^\n]*?\bpath = (\"[^\"]+\"|[^;]+);", project, re.M)}
    phases = dict(re.findall(r"^\s*(\w{24}) = \{isa = PBXSourcesBuildPhase;.*?files = \((.*?)\);", project, re.M | re.S))
    targets = {}
    for target in re.findall(r"isa = PBXNativeTarget;[^\n]*", project):
        phase = next(key for key in phases if key in target)
        targets[re.search(r"\bname = (\w+);", target).group(1)] = {paths[names[key]] for key in re.findall(r"\w{24}", phases[phase])}
    return targets


def check_source(ios=IOS):
    project = (ios / "NepTypeMobile.xcodeproj/project.pbxproj").read_text(encoding="utf8")
    targets = compiled(project)
    app, keyboard = targets["NepTypeMobile"], targets["NepTypeKeyboard"]
    shared = {name: next((path for path in app | keyboard if path.endswith("Sources/VoiceDictation/" + name)), None)
              for name in ("VoiceLibrary.swift", "VoiceAudio.swift", "VoiceClock.swift", "VoicePreferences.swift")}
    need(shared["VoiceLibrary.swift"] in app and shared["VoiceAudio.swift"] in app, "the app does not compile the shared voice library code")
    need(shared["VoicePreferences.swift"] in keyboard, "the keyboard does not compile the shared voice settings")
    need(not {Path(path).name for path in keyboard} & {"VoiceLibrary.swift", "VoiceAudio.swift"}, "the keyboard compiles the voice library's code")
    # Only the app fetches word updates. The keyboard reads the saved file.
    need("WordUpdates.swift" in app and "WordUpdates.swift" not in keyboard, "WordUpdates.swift belongs to the app and to nothing else")
    copies = [path.name for path in ios.rglob("*.swift") if path.name in shared]
    need(not copies, f"copies of the shared voice code: {copies}")

    # One value for both targets, from the project.
    values = re.findall(r"NEPTYPE_VOICE_DEFAULT = (\w+);", project)
    need(len(values) == 2 and len(set(values)) == 1, f"NEPTYPE_VOICE_DEFAULT is set to {values}; Debug and Release each set it once, for both targets")
    for part in ("NepTypeMobile", "NepTypeKeyboard"):
        need(plistlib.loads((ios / part / "Info.plist").read_bytes()).get("NepTypeVoiceDefault") == "$(NEPTYPE_VOICE_DEFAULT)", f"{part} does not read the default of the build")

    check_background(*(plistlib.loads((ios / part / "Info.plist").read_bytes()) for part in ("NepTypeMobile", "NepTypeKeyboard")), "$(NEPTYPE_APP_BUNDLE_IDENTIFIER)")

    # The engine for tests accepts words signed with a key anyone can have.
    need("test-key" not in project, "the project uses the engine that accepts the test key")

    # Which model it is, only core's manifest says.
    for path in ios.rglob("*"):
        if path.suffix in (".swift", ".sh", ".pbxproj", ".plist", ".xcconfig", ".md", ".json", ".entitlements") and path.is_file():
            text = path.read_text(encoding="utf8", errors="replace")
            for word in (MODEL["id"], MODEL["revision"], str(MODEL["file"]["size"]), MODEL["file"]["sha256"], MODEL["file"]["path"]):
                need(word not in text, f"{path.relative_to(ios)} names the speech model")

    keyboard_files = sorted((ios / "NepTypeKeyboard").glob("*.swift"))
    need(not found(NETWORK, keyboard_files), f"network or analytics code in the keyboard: {found(NETWORK, keyboard_files)}")
    voice = sorted(path for part in ("NepTypeMobile", "NepTypeKeyboard", "NepTypeVoiceActivity") for path in (ios / part).glob("*.swift")
                   if "Voice" in path.name or path.name in ("Microphone.swift", "SpeechLibrary.swift"))
    voice += [ROOT / "Sources/VoiceDictation" / name for name in shared]
    need(len(voice) > 15, "the voice code was not found")
    need(not found(KEEPS_TEXT, voice), f"voice code logs or stores something: {found(KEEPS_TEXT, voice)}")

    for path in ios.glob("*/PrivacyInfo.xcprivacy"):
        kinds = {item["NSPrivacyCollectedDataType"] for item in plistlib.loads(path.read_bytes()).get("NSPrivacyCollectedDataTypes", [])}
        need(not [kind for kind in kinds if "Audio" in kind], f"{path.parent.name} says it collects sound")
    for path in ios.glob("*/*.entitlements"):
        need(set(plistlib.loads(path.read_bytes())) <= ALLOWED, f"{path.name} asks for more than the App Group and the keychain")

    fields = json.loads((ROOT / "shared/voice/analytics-schema.json").read_text(encoding="utf8"))["fields"]
    code = (ios / "NepTypeMobile/Analytics.swift").read_text(encoding="utf8")
    lists = {name: json.loads(f"[{values}]") for name, values in re.findall(r'"(\w+)": \[([^\]]*)\]', code[code.index("static let voiceValues"):code.index("static let voicePatterns")])}
    patterns = dict((name, json.loads(f'"{text}"')) for name, text in re.findall(r'"(\w+)": "((?:[^"\\]|\\.)*)"', re.search(r"static let voicePatterns = \[(.*)\]\n", code).group(1)))
    need(patterns == {name: rule["pattern"] for name, rule in fields.items() if "pattern" in rule}, "Analytics.swift has other patterns than the schema")
    need(lists == {name: ["ios"] if name == "platform" else rule["values"] for name, rule in fields.items() if "values" in rule}, "Analytics.swift has other values than the schema")
    print("iPhone voice typing sources: passed")


# A built app

def size(path):
    return sum(file.stat().st_size for file in Path(path).rglob("*") if file.is_file())


def program(bundle):
    return Path(bundle) / plistlib.loads((Path(bundle) / "Info.plist").read_bytes())["CFBundleExecutable"]


def check_keyboard_binary(path):
    libraries, symbols = output("xcrun", "otool", "-L", path), output("xcrun", "nm", "-u", path)
    need("UIKit" in libraries and "_objc_" in symbols, f"{path.name} could not be read")
    bad = [line.strip() for line in libraries.splitlines()[1:] if NETWORK_LIBRARY.search(line)] + [name for name in symbols.split() if NETWORK_SYMBOL.fullmatch(name)]
    need(not bad, f"the keyboard can reach a network: {bad}")
    need("neptype_voice_" not in output("xcrun", "nm", path), "the voice library is in the keyboard")


def check_reasons(bundle):
    """Every function Apple wants a reason for has one in the bundle's privacy file."""
    declared = {item["NSPrivacyAccessedAPIType"].removeprefix("NSPrivacyAccessedAPICategory")
                for item in plistlib.loads((bundle / "PrivacyInfo.xcprivacy").read_bytes())["NSPrivacyAccessedAPITypes"]}
    used = set(output("xcrun", "nm", "-u", program(bundle)).split()) | set(output("xcrun", "strings", "-a", program(bundle)).split())
    missing = {kind: sorted(name for name in used if re.fullmatch(pattern, name)) for kind, pattern in REASONS.items() if kind not in declared}
    need(not any(missing.values()), f"{bundle.name} uses functions its privacy file gives no reason for: { {kind: names for kind, names in missing.items() if names} }")


# What signing adds by itself is allowed; anything else has to be in the sources.
SIGNING = {"application-identifier", "com.apple.developer.team-identifier", "get-task-allow", "beta-reports-active"}
ALLOWED = {"com.apple.security.application-groups", "keychain-access-groups"}


def check_entitlements(bundle):
    """What a signed bundle may do. An unsigned build, as in CI, has nothing to read."""
    if plistlib.loads((bundle / "Info.plist").read_bytes()).get("DTPlatformName") == "iphonesimulator":
        print(f"{bundle.name}: a simulator build, which is not signed for its entitlements, skipped")
        return
    done = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(bundle)], capture_output=True)
    if done.returncode and b"not signed at all" in done.stderr:
        print(f"{bundle.name}: not signed, entitlements skipped")
        return
    need(done.returncode == 0, f"the signature of {bundle.name} could not be read: {done.stderr.decode(errors='replace').strip()}")
    if not done.stdout:
        print(f"{bundle.name}: signed without entitlements (not with a profile), entitlements skipped")
        return
    has = plistlib.loads(done.stdout)
    need(set(has) <= ALLOWED | SIGNING, f"{bundle.name} is signed for more than the App Group and the keychain: {sorted(set(has) - ALLOWED - SIGNING)}")
    need(has.get("com.apple.security.application-groups"), f"{bundle.name} is signed without the App Group")
    print(f"{bundle.name}: entitlements passed")


def check_app(app, without, compare, before):
    app = app.resolve()
    keyboard, activity = app / "PlugIns/NepTypeKeyboard.appex", app / "PlugIns/NepTypeVoiceActivity.appex"
    models = [str(path.relative_to(app)) for path in app.rglob("voice-model.bin")]
    notices = sorted(path.name for path in app.rglob("VOICE-*.txt"))
    if without:
        need(not models and not notices, f"voice typing is in this app: {models + notices}")
        need(RUNTIME not in program(app).read_bytes(), "the real voice library is in this app")
    else:
        need(models == ["voice-model.bin"], f"the model is packaged as {models}")
        need((app / models[0]).read_bytes() == (ROOT / "build/voice-runtime/voice-model.bin").read_bytes(), "the packaged model is not the staged one")
        need(notices == sorted(f"VOICE-{name}.txt" for name in NOTICES), f"the notices are {notices}")
        for name in NOTICES:
            need((app / f"VOICE-{name}.txt").read_bytes() == (ROOT / "build/voice-runtime/licenses" / name).read_bytes(), f"{name} is changed")
        need(RUNTIME in program(app).read_bytes(), "the voice library in this app is the stub")
    check_keyboard_binary(program(keyboard))
    for bundle in (app, keyboard):
        check_reasons(bundle)
        check_entitlements(bundle)
    main, other = (plistlib.loads((bundle / "Info.plist").read_bytes()) for bundle in (app, keyboard))
    check_background(main, other, main["CFBundleIdentifier"])
    need(main["NSMicrophoneUsageDescription"] and main["NSSupportsLiveActivities"] is True, "the app's Info.plist lacks a voice typing entry")
    need([scheme for kind in main["CFBundleURLTypes"] for scheme in kind["CFBundleURLSchemes"]] == ["neptype"], "the app does not answer to neptype:")
    need(not {"NSMicrophoneUsageDescription", "NSSupportsLiveActivities", "CFBundleURLTypes", "NSAppTransportSecurity"} & set(other), "the keyboard's Info.plist has an entry of the app")
    need(main["NepTypeVoiceDefault"] == other["NepTypeVoiceDefault"] in ("0", "1"), "the app and the keyboard have different defaults")
    need(activity.is_dir(), "the Live Activity is missing")
    if compare:
        added = program(app).stat().st_size - program(compare).stat().st_size
        print(f"the voice library adds {added / 1e6:.2f} MB")
        need(0 < added <= MOST_LIBRARY, f"the voice library adds {added} bytes")
    if before:
        added = size(keyboard) - size(before)
        print(f"voice typing adds {added / 1e3:.0f} KB to the keyboard")
        need(added < MOST_KEYBOARD, f"the keyboard grew by {added} bytes")
    print(f"{app.name}: {'no voice typing' if without else 'voice typing'}, {size(app) / 1e6:.1f} MB: passed")


# The build's values

def stage(root, folder, platform, archs, offline=False, **values):
    environment = {key: value for key, value in os.environ.items() if not key.startswith("NEPTYPE_VOICE")}
    environment |= {"TARGET_BUILD_DIR": str(folder), "UNLOCALIZED_RESOURCES_FOLDER_PATH": "App.app", "PLATFORM_NAME": platform, "ARCHS": archs, **values}
    if offline:
        environment |= {name: "http://127.0.0.1:9" for name in ("http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY")} | {"no_proxy": "", "NO_PROXY": ""}
    done = subprocess.run(["bash", str(root / "scripts/stage-ios-voice.sh")], env=environment, capture_output=True, text=True)
    return done.returncode == 0, done.stdout + done.stderr, sorted(path.name for path in (Path(folder) / "App.app").glob("*"))


def check_values():
    full = sorted(["voice-model.bin", *(f"VOICE-{name}.txt" for name in NOTICES)])
    real, stub = (ROOT / f"build/{name}/iphoneos/libneptype_voice.a" for name in ("voice-apple", "voice-apple-stub"))
    with tempfile.TemporaryDirectory() as folder:
        folder = Path(folder)
        # Each kind of build right after the other, in the same folder.
        for value, expected in (("1", full), ("0", []), ("1", full), (None, full)):
            passed, said, files = stage(ROOT, folder / "device", "iphoneos", "arm64", **({"NEPTYPE_VOICE": value} if value else {}))
            need(passed and files == expected, f"a device build with NEPTYPE_VOICE={value} packages {files}: {said[-400:]}")
        need(RUNTIME in real.read_bytes() and RUNTIME not in stub.read_bytes(), "the two libraries are mixed up")
        for archs, expected in (("arm64 x86_64", full), ("x86_64", [])):
            passed, said, files = stage(ROOT, folder / "simulator", "iphonesimulator", archs)
            need(passed and files == expected, f"a simulator build for {archs} packages {files}: {said[-400:]}")
        for values in ({"NEPTYPE_VOICE": "yes"}, {"NEPTYPE_VOICE": ""}, {"NEPTYPE_VOICE_DEFAULT": "2"}):
            passed, said, _ = stage(ROOT, folder / "wrong", "iphoneos", "arm64", **values)
            need(not passed and "error: NEPTYPE_VOICE" in said, f"a build with {values} did not fail")

        # A checkout where nothing was fetched, and one with only the model and no network.
        empty = folder / "checkout"
        (empty / "build").mkdir(parents=True)
        for name in ("scripts", "voice", "shared"):
            (empty / name).symlink_to(ROOT / name)
        shutil.copy(ROOT / "rust-toolchain.toml", empty)
        # fetch-voice-runtime.py finds its folder through the link, so this one is a copy.
        (empty / "scripts").unlink()
        shutil.copytree(ROOT / "scripts", empty / "scripts", ignore=shutil.ignore_patterns("__pycache__"))
        passed, said, _ = stage(empty, folder / "nothing", "iphoneos", "arm64")
        need(not passed and "scripts/fetch-voice-runtime.py" in said, f"a build without the model did not say what to run: {said[-400:]}")
        (empty / "build/voice-runtime").mkdir()
        shutil.copy(ROOT / "build/voice-runtime/voice-model.bin", empty / "build/voice-runtime")
        passed, said, _ = stage(empty, folder / "nothing", "iphoneos", "arm64", offline=True)
        need(not passed and not list((folder / "nothing/App.app").glob("*")), "a build without the speech runtime passed")
        passed, said, files = stage(empty, folder / "nothing", "iphoneos", "arm64", offline=True, NEPTYPE_VOICE="0")
        need(passed and files == [], f"a build without voice typing needs something that was not fetched: {said[-400:]}")

        # Another model needs no change on the iPhone's side.
        (empty / "voice").unlink()
        shutil.copytree(ROOT / "voice", empty / "voice", ignore=shutil.ignore_patterns("target"))
        shutil.copytree(ROOT / "build/voice-runtime", empty / "build/voice-runtime", dirs_exist_ok=True)
        fixture = b"another speech model"
        manifest = json.loads(json.dumps(MANIFEST))
        manifest["model"] |= {"id": "fixture-model", "revision": "f" * 40, "file": {"path": "x", "size": len(fixture), "sha256": hashlib.sha256(fixture).hexdigest()}}
        (empty / "voice/vendor/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf8")
        (empty / "build/voice-runtime/voice-model.bin").write_bytes(fixture)
        passed, said, files = stage(empty, folder / "other", "iphoneos", "arm64")
        need(passed and files == full and (folder / "other/App.app/voice-model.bin").read_bytes() == fixture, f"another model does not build: {said[-600:]}")
        need(b"fixture-model@" in (empty / "build/voice-apple/iphoneos/libneptype_voice.a").read_bytes(), "the library does not name the other model")
    print("every value of NEPTYPE_VOICE: passed")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("source")
    commands.add_parser("values")
    app = commands.add_parser("app")
    app.add_argument("app", type=Path)
    app.add_argument("--without", action="store_true")
    app.add_argument("--compare", type=Path)
    app.add_argument("--keyboard-before", type=Path)
    args = parser.parse_args()
    if args.command == "source":
        check_source()
    elif args.command == "values":
        check_values()
    else:
        check_app(args.app, args.without, args.compare, args.keyboard_before)


if __name__ == "__main__":
    main()
