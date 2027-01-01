#!/usr/bin/env python3
"""Say what stands in the way of a NepType release build, before any long build starts.

    python3 preflight.py --checkout DIR [mac windows android ios linux]

Reads only: it builds, changes, publishes and starts nothing. It never prints a key, a password,
a certificate name or an account name. Exit status 1 means something under BLOCKED must be
settled first; UNSIGNED means the platform can be built, but not as a release file."""
import argparse
import html
import json
import os
import platform
import re
import shutil
import subprocess
import urllib.request
from pathlib import Path

PLATFORMS = ("mac", "windows", "android", "ios", "linux")
REPOSITORY = "anuphunt/nep-type"
REQUIRED_CHECK = "All tests pass"
WEBSITE = "https://neptype.com"
APP_STORE_ID = "6829130224"
CLIPS = Path.home() / "neptype-voice-recordings/clips"
found = {"BLOCKED": [], "UNSIGNED": []}


def say(state, area, text):
    print(f"  {state:<9}{text}")
    if state in found:
        found[state].append(f"{area}: {text}")


def run(*command, cwd=None, env=None, timeout=90):
    """(worked, output). Nothing here may stop the other checks."""
    try:
        done = subprocess.run([str(part) for part in command], cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)
        return done.returncode == 0, done.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return False, ""


def gh(path):
    worked, text = run("gh", "api", f"repos/{REPOSITORY}/{path}")
    return json.loads(text) if worked and text else None


def numbers(version):
    return tuple(int(part) for part in re.findall(r"\d+", version))


def newer(area, version, public, where):
    if not public:
        say("CHECK", area, f"version {version}; the last public version could not be read from {where}")
    elif numbers(version) > numbers(public):
        say("ok", area, f"version {version}, newer than the public {public}")
    else:
        say("BLOCKED", area, f"version {version} is not newer than the public {public}: raise it in a pull request first")


def last_release(prefix):
    worked, text = run("gh", "release", "list", "--repo", REPOSITORY, "--limit", "100", "--json", "tagName,isDraft")
    tags = [r["tagName"][len(prefix):] for r in json.loads(text or "[]") if r["tagName"].startswith(prefix) and not r["isDraft"]]
    return max(tags, key=numbers) if worked and tags else None


def source(root):
    print("\nSource")
    fetched, _ = run("git", "fetch", "--quiet", "origin", "main", cwd=root)
    head = run("git", "rev-parse", "HEAD", cwd=root)[1]
    tip = run("git", "rev-parse", "origin/main", cwd=root)[1]
    if not fetched:
        say("BLOCKED", "source", "origin/main could not be fetched, so it may be out of date")
    if head == tip:
        say("ok", "source", f"commit {head}, the newest on main")
    elif run("git", "merge-base", "--is-ancestor", head, "origin/main", cwd=root)[0]:
        say("CHECK", "source", f"commit {head} is on main, but main is now at {tip[:7]}")
    else:
        say("BLOCKED", "source", f"commit {head} is not on main")
    dirty = run("git", "status", "--porcelain", cwd=root)[1]
    if dirty:
        say("BLOCKED", "source", f"the checkout is not clean ({len(dirty.splitlines())} changed or untracked files)")
    else:
        say("ok", "source", "the checkout is clean")
    checks = (gh(f"commits/{head}/check-runs?per_page=100") or {}).get("check_runs", [])
    required = next((c for c in checks if c["name"] == REQUIRED_CHECK), None)
    if required and required["conclusion"] == "success":
        say("ok", "source", f"'{REQUIRED_CHECK}' is green")
    else:
        state = (required["conclusion"] or required["status"]) if required else "not found"
        say("BLOCKED", "source", f"'{REQUIRED_CHECK}' is not green for this commit: {state}")
        for check in checks:
            if check["conclusion"] not in ("success", "skipped", None) and check is not required:
                notes = [n["message"] for n in gh(f"check-runs/{check['id']}/annotations") or [] if n.get("annotation_level") == "failure"]
                print(f"           {check['name']}: {check['conclusion']}. {notes[0][:150] if notes else ''}")
    free = shutil.disk_usage(root).free / 1e9
    say("ok" if free > 40 else "CHECK", "source", f"{free:.0f} GB free (each platform's engine build uses several)")
    return head, tip


def read(address):
    try:
        with urllib.request.urlopen(urllib.request.Request(address, headers={"User-Agent": "NepType"}), timeout=30) as answer:
            return answer.read().decode("utf8")
    except (OSError, ValueError):
        return None


def word_updates(root, area):
    """An app that downloads word fixes needs their keys, their file and its privacy text online first.
    Such an app has its own switch for that text in the website."""
    text = (root / "landing-page/legal-pages.mjs").read_text(encoding="utf8")
    switch = re.search(rf"export const {area}WordUpdatesPublished = (true|false);", text)
    if not switch:
        return
    lines = (root / "engine/data/word-update-keys.txt").read_text(encoding="utf8").splitlines()
    keys = [line for line in lines if line.strip() and not line.startswith("#")]
    say("ok" if len(keys) == 2 else "BLOCKED", area, "word updates: the main and the backup public key are here" if len(keys) == 2
        else f"word updates: engine/data/word-update-keys.txt has {len(keys)} public keys, not the main and the backup one. The maintainer makes them")
    if switch.group(1) == "false":
        say("BLOCKED", area, f"word updates: the privacy text is off. Turn on {area}WordUpdatesPublished and put the website online first")
    else:
        own = text.split(f"const {area}WordUpdates = {{", 1)[-1]
        sentence = re.search(r'"([^"]*? about once a day for corrected words)', own)
        live = sentence and sentence.group(1) in html.unescape(read(f"{WEBSITE}/privacy/") or "")
        say("ok" if live else "BLOCKED", area, "word updates: the privacy text is online" if live
            else f"word updates: the privacy text was not found on {WEBSITE}/privacy/. Put the website online first")
    number = json.loads((root / "engine/data/word-update.json").read_text())["compatibility"]
    address = f"{WEBSITE}/updates/words/v{number}/latest.json"
    try:
        revision = json.loads(read(address) or "null")["revision"]
    except (ValueError, TypeError, KeyError):
        revision = None
    good = type(revision) is int and revision >= 0
    say("ok" if good else "BLOCKED", area, f"word updates: revision {revision} is online" if good
        else f"word updates: {address} cannot be read, so apps would ask every hour")


def tool(area, name, state="BLOCKED", hint=""):
    where = shutil.which(name) or shutil.which(name, path=str(Path.home() / ".cargo/bin"))
    say("ok" if where else state, area, name if where else f"{name} is missing{hint}")
    return where


def developer():
    """The environment that gives Xcode's own tools, also where command-line tools are selected."""
    env = os.environ.copy()
    xcode = Path("/Applications/Xcode.app/Contents/Developer")
    if not run("xcodebuild", "-version", env=env)[0] and xcode.is_dir():
        env["DEVELOPER_DIR"] = str(xcode)
    return env


def mac(root, _head, _tip):
    text = (root / "scripts/package-mac.sh").read_text()
    default = {k: re.search(rf"NEPTYPE_MAC_{k}:-([\d.]+)", text).group(1) for k in ("VERSION", "BUILD")}
    version, build = (os.environ.get(f"NEPTYPE_MAC_{k}", default[k]) for k in ("VERSION", "BUILD"))
    newer("mac", version, last_release("mac-v"), "GitHub releases")
    public = json.loads((root / "landing-page/mac-release.json").read_text())["build"]
    say("ok" if int(build) > int(public) else "BLOCKED", "mac", f"build {build}; the public build is {public}")
    if platform.system() != "Darwin":
        say("BLOCKED", "mac", "the Mac app can be built only on a Mac")
        return
    arm = run("sysctl", "-n", "hw.optional.arm64")[1] == "1"
    rosetta = run("arch", "-x86_64", "/usr/bin/true")[0]
    say("ok" if arm and rosetta else "BLOCKED", "mac", "Apple silicon with Rosetta" if arm and rosetta
        else "a release with voice typing needs an Apple silicon Mac with Rosetta")
    tool("mac", "cargo")
    for name in ("swift", "notarytool", "stapler", "lipo", "vtool"):
        if not run("xcrun", "--find", name)[0]:
            say("BLOCKED", "mac", f"{name} is missing")
    clips = len(list(CLIPS.rglob("*.wav"))) if CLIPS.is_dir() else 0
    say("ok" if clips else "CHECK", "mac", f"{clips} private voice recordings for the accuracy check" if clips
        else "the private voice recordings are not in this account: the voice check must pass for this commit in one that has them")

    worked, names = run("security", "find-identity", "-v", "-p", "codesigning")
    identities = re.findall(r'([0-9A-F]{40}) "(Developer ID Application: [^"]*)"', names)
    wanted = os.environ.get("NEPTYPE_MAC_SIGNING_IDENTITY")
    if not worked or not identities:
        say("UNSIGNED", "mac", "no Developer ID Application certificate in this account")
    elif not wanted:
        say("UNSIGNED", "mac", "a Developer ID certificate is here, but NEPTYPE_MAC_SIGNING_IDENTITY is not set")
    else:
        match = any(wanted == digest or wanted in name for digest, name in identities)
        say("ok" if match else "UNSIGNED", "mac", "Developer ID certificate" if match else "NEPTYPE_MAC_SIGNING_IDENTITY names no certificate in this account")
    profile = os.environ.get("NEPTYPE_MAC_NOTARY_PROFILE")
    if not profile:
        say("UNSIGNED", "mac", "NEPTYPE_MAC_NOTARY_PROFILE is not set, so the notary profile was not checked")
    else:
        works = run("xcrun", "notarytool", "history", "--keychain-profile", profile)[0]
        say("ok" if works else "UNSIGNED", "mac", "notary profile" if works else "the notary profile is missing or Apple refused it")
    # Attributes only: this never reads the key itself.
    if run("security", "find-generic-password", "-s", "https://sparkle-project.org", "-a", "ed25519")[0]:
        say("ok", "mac", "a Sparkle update key is here; package-mac.sh compares it with the public one")
    else:
        say("UNSIGNED", "mac", "no Sparkle update key in this account. Never make a new one: people could not install the update")


def windows(root, head, tip):
    version = (root / "platforms/windows/installer/version.txt").read_text().strip()
    newer("windows", version, last_release("windows-v"), "GitHub releases")
    base = re.sub(r"-preview\.\d+$", "", version)
    if f"'{base}-preview." not in (root / ".github/workflows/windows-installer.yml").read_text():
        say("BLOCKED", "windows", f"the upgrade test versions in windows-installer.yml are not for {base}")
    runs = (gh(f"actions/workflows/windows-installer.yml/runs?head_sha={head}&per_page=20") or {}).get("workflow_runs", [])
    good = next((r for r in runs if r["conclusion"] == "success"), None)
    going = next((r for r in runs if r["status"] != "completed"), None)
    if good:
        say("ok", "windows", f"GitHub built this commit: run {good['id']}")
    elif going:
        say("CHECK", "windows", f"GitHub is building this commit now: run {going['id']}")
    elif head == tip:
        say("CHECK", "windows", "GitHub has not built this commit; the build must be started there")
    else:
        say("BLOCKED", "windows", "GitHub has not built this commit and can start only the newest one on main")
    say("UNSIGNED", "windows", "no Windows certificate exists for the project; the preview is published unsigned")


def android(root, _head, _tip):
    text = (root / "platforms/android/app/build.gradle").read_text()
    code = re.search(r"versionCode (\d+)", text).group(1)
    version = re.search(r"versionName '([^']+)'", text).group(1)
    say("CHECK", "android", f"version {version}, code {code}. Google Play shows no public version; the maintainer compares the code with Play Console")
    tool("android", "cargo")
    tool("android", "gradle")
    java = subprocess.run(["java", "-version"], capture_output=True, text=True).stderr if shutil.which("java") else ""
    major = re.search(r'version "(\d+)', java)
    good = bool(major) and int(major.group(1)) >= 17
    say("ok" if good else "BLOCKED", "android", f"Java {major.group(1)}" if good else "JDK 17 is not the one in use; set JAVA_HOME to it")
    places = [os.environ.get("ANDROID_HOME"), Path.home() / "Library/Android/sdk", Path.home() / "Android/Sdk"]
    sdk = next((Path(p) for p in places if p and Path(p).is_dir()), None)
    kits = sorted(sdk.glob("ndk/28.*")) if sdk else []
    say("ok" if kits else "BLOCKED", "android", f"Android SDK with NDK {kits[-1].name}" if kits else "no Android SDK with NDK 28 found")
    if sdk and not os.environ.get("ANDROID_HOME"):
        say("CHECK", "android", "ANDROID_HOME is not set; set it to the SDK for the build")
    local(root, "android", "platforms/android/analytics.local.properties", "CHECK", "usage counts would be off in this build")
    local(root, "android", "platforms/android/keystore.local.properties", "UNSIGNED", "no Play upload key is set, so the bundle cannot be uploaded")


def ios(root, _head, _tip):
    text = (root / "platforms/ios/NepTypeMobile.xcodeproj/project.pbxproj").read_text()
    version, build = (sorted(set(re.findall(rf"{key} = ([\d.]+);", text))) for key in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"))
    if len(version) != 1 or len(build) != 1:
        say("BLOCKED", "ios", f"the project names more than one version or build: {version}, {build}")
    try:
        with urllib.request.urlopen(f"https://itunes.apple.com/lookup?id={APP_STORE_ID}&country=us", timeout=30) as answer:
            public = json.load(answer)["results"][0]["version"]
    except (OSError, ValueError, LookupError):
        public = None
    newer("ios", version[-1], public, "the App Store")
    say("CHECK", "ios", f"build {build[-1]}; the maintainer compares it with App Store Connect")
    if platform.system() != "Darwin":
        say("BLOCKED", "ios", "the iPhone app can be built only on a Mac")
        return
    env = developer()
    sdks = run("xcodebuild", "-showsdks", env=env)
    say("ok" if "iphoneos" in sdks[1] else "BLOCKED", "ios", "Xcode with the iPhone SDK" if "iphoneos" in sdks[1] else "Xcode with the iPhone SDK is missing")
    if env.get("DEVELOPER_DIR") != os.environ.get("DEVELOPER_DIR"):
        say("CHECK", "ios", f"command-line tools are selected; build with DEVELOPER_DIR={env['DEVELOPER_DIR']}")
    tool("ios", "cargo")
    local(root, "ios", "platforms/ios/Analytics.local.xcconfig", "CHECK", "usage counts would be off in this build")
    say("UNSIGNED", "ios", "the repository has no signed iPhone build: no team in the project and no archive script")


def linux(_root, _head, _tip):
    say("CHECK", "linux", "no version number and no public release exist")
    say("UNSIGNED", "linux", "only a source preview can be made: no package, and its README allows no distribution yet")


def local(root, area, name, state, effect):
    """An ignored settings file: only whether it is there, here or in the main checkout."""
    if (root / name).is_file():
        say("ok", area, f"{name} is here")
        return
    common = run("git", "rev-parse", "--path-format=absolute", "--git-common-dir", cwd=root)[1]
    elsewhere = common and (Path(common).parent / name).is_file()
    say(state, area, f"{name} is {'only in the main checkout' if elsewhere else 'missing'}: {effect}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("platforms", nargs="*", metavar="platform", help="any of: " + ", ".join(PLATFORMS) + " (default: all)")
    parser.add_argument("--checkout", type=Path, default=Path.cwd(), help="the checkout that will be built")
    args = parser.parse_args()
    unknown = set(args.platforms) - set(PLATFORMS)
    if unknown:
        parser.error("unknown platform: " + ", ".join(sorted(unknown)))
    worked, top = run("git", "rev-parse", "--show-toplevel", cwd=args.checkout)
    if not worked:
        parser.error("--checkout is not a Git checkout")
    root = Path(top)
    if not run("gh", "auth", "status")[0]:
        print("  CHECK    gh is not signed in, so GitHub could not be asked")
    head, tip = source(root)
    for name in PLATFORMS:
        if not args.platforms or name in args.platforms:
            print(f"\n{name}")
            try:
                globals()[name](root, head, tip)
                word_updates(root, name)
            except Exception as problem:  # one platform's fault must not hide the others
                say("BLOCKED", name, f"this check itself failed: {type(problem).__name__}: {problem}")
    for state, lines in found.items():
        print(f"\n{state}: " + ("nothing" if not lines else ""))
        for line in lines:
            print("  - " + line)
    raise SystemExit(1 if found["BLOCKED"] else 0)


if __name__ == "__main__":
    main()
