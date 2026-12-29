---
name: build-release
description: Build the NepType release files for Mac, Windows, Android, iPhone and Linux together from one main commit, run each platform's release checks, and end with one summary (path, version, size, SHA-256, signed or not, what was tested) plus draft release notes. Publishes nothing. Use when the maintainer asks to build a release, build all platforms, make the DMG, installer, app bundle or iPhone build, check whether a release can be built, or runs /build-release. Optional arguments are platform names (mac windows android ios linux); the default is all five.
---

# Build the release files

One request builds every platform the maintainer named, or all five, from one commit of
`main`. It ends with files on this computer and a summary. **Publishing is a separate step.**

This skill never:
- tags, makes a GitHub release, or uploads to TestFlight, the App Store or Google Play;
- changes `landing-page/*-release.json`, `macVoicePublished`, an update feed or the website;
- creates, exports, copies or prints a certificate, key or password. A new Sparkle key would
  stop everyone who has the Mac app from getting the update;
- merges, or raises a version by itself.

A yes to publish covers one exact file, by its SHA-256. A file that was built again needs a
new test and a new yes, even from the same commit.

## 1. Pick the commit and the checkout

```sh
git fetch origin main
```

Use the newest commit on `main` unless the maintainer names another. If this checkout is
clean and already at that commit, build here. If not, make a checkout for the release under
the main checkout's `.claude/worktrees/` (ignored by Git):

```sh
main=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
git worktree add --detach "$main/.claude/worktrees/release-<short commit>" <commit>
```

Run every later command from the release checkout. A new checkout does not have the ignored
settings files (`*.local.*`); the preflight says which are missing and what that changes.

## 2. Preflight, before any long build

```sh
python3 <this skill>/scripts/preflight.py --checkout <release checkout> [platforms]
```

It takes seconds and only reads. Tell the maintainer in a few lines what it found:

- **BLOCKED**: not a release candidate until settled. For a red required check, give the
  reason it prints: a test that failed is different from GitHub having no free Mac machine.
  Running those jobs again on GitHub needs the maintainer's yes. A version that is already
  public needs its own pull request, and the release is then built from the new commit.
  Commit `237714a` shows the files; Windows also has test versions in `windows-installer.yml`.
  A problem under "source" blocks every platform.
- **UNSIGNED**: it can be built and checked, but not as the file people download. The exception
  is Windows, whose public preview is unsigned today.
- **CHECK**: only the maintainer can compare it, or it changes the build. Say which.

Ask everything in one message now, so the builds can then run without stopping:
- whether to build blocked platforms anyway as **test builds**, which the summary must call
  "not for release"; the ones that are not blocked go ahead;
- whether to run failed GitHub jobs again, if no free machine was the reason;
- whether to start the Windows build on GitHub, if this commit has none;
- whether missing usage-count settings (`Analytics.local.xcconfig`,
  `analytics.local.properties`) are fine for this build, or they will add the files.

If nothing needs an answer, go on.

## 3. Build

Run this first. In a new checkout the voice check fails without the dictionary and the folder:

```sh
mkdir -p build/releases/logs && python3 scripts/engine-data.py check
```

Then run two lanes at the same time, in the background, each platform with its own log in
`build/releases/logs/`. Within a lane go one after another, because those builds write the
same files:

- **Lane 1:** the Mac voice check, then the Mac build.
- **Lane 2:** iPhone, then Android, then Linux.
- Windows is built on GitHub and needs neither lane.

If a platform fails, keep its log, carry on with the next one, and report the failure. Do not
change code or weaken a check to get past it: a fix is a pull request and a new commit.

### Mac

Guide: [docs/MAC_RELEASE.md](../../../docs/MAC_RELEASE.md), "Release procedure".

First the voice check on this commit's own code. The recordings are private and stay on the
maintainer's Mac:

```sh
NEPTYPE_VOICE_CLIPS=~/neptype-voice-recordings/clips bash scripts/verify-voice-accuracy.sh --report build/releases/mac-voice-accuracy.md
```

It must end with `PASSED`, with a score for the read set. The held-out set says `PENDING` until
it has recordings; after that it needs a score too. "Release mark: NOT MET" does not stop a Mac
release (70% is a goal there), but it goes in the summary. If the check fails, voice typing
cannot be public in this build: stop the Mac part and ask. The report has results for each
private recording: never attach it or quote it beyond the totals.

**With all signing items** (nothing about the Mac under UNSIGNED), and only if the maintainer
asked for the signed build:

```sh
bash scripts/package-mac.sh
```

It builds, signs, notarizes and writes the DMG, its checksum and `release.json` to
`build/releases/mac-<version>/`. Then do the final checks from the guide on a copy taken from
the mounted DMG, never on the installed app, and run the checks below on that copy.

**Without them**, make a test build. It is signed only for this Mac, has a prototype
identifier and an old version number, and is never given to anyone:

```sh
scratch=$(mktemp -d)   # the default folder is shared by every checkout
export NEPTYPE_BUILD_SCRATCH_PATH=$scratch/app NEPTYPE_INPUT_BUILD_SCRATCH_PATH=$scratch/input
bash scripts/build.sh --arch arm64 --arch x86_64
```

Checks, for either build. Run them as one script, because variables do not last between calls:

```bash
set -euo pipefail
app="$PWD/build/NepType.app"    # for the signed build: the copy from the DMG
release=()                      # for the signed build: release=(--release)
input="$app/Contents/Resources/Input Methods/NepType Input.app/Contents/MacOS/NepTypeInput"
work=$(mktemp -d)
python3 scripts/check-mac-bundle.py bundle "$app" --voice 1 ${release[@]+"${release[@]}"}
[ "${#release[@]}" -gt 0 ] || NEPTYPE_VOICE=1 NEPTYPE_MAC_APP="$app" python3 -m unittest discover -s scripts/tests -p 'test_mac*.py'
"$app/Contents/MacOS/NepType" --smoke-test "$work/smoke"
python3 -c 'import json,sys; sys.exit(not json.load(open(sys.argv[1]))["passed"])' "$work/smoke/ui-smoke-test.json"
python3 shared/voice/check.py texts --platform mac "$work/smoke/voice-texts.json"
bash scripts/test-mac-shortcuts.sh "$app/Contents/MacOS/NepType" "$work/shortcuts.json"
"$input" --mode-menu-check
arch -arm64 "$input" --voice-check --require-model    # prints the model
intel=0; arch -x86_64 "$input" --voice-check --require-model || intel=$?
[ "$intel" = 3 ]    # 3 means voice typing is off on Intel
echo 'Mac checks passed'
```

**Handing over the signed build.** The signing items may be in another account on the same
Mac. Give the maintainer these steps with the commit filled in, to run there in a checkout of
the repository:

```sh
git fetch origin main && git worktree add --detach ../neptype-release <commit> && cd ../neptype-release
export NEPTYPE_MAC_SIGNING_IDENTITY='<their Developer ID Application identity>'
export NEPTYPE_MAC_NOTARY_PROFILE='<their notarytool profile>'
python3 .claude/skills/build-release/scripts/preflight.py mac   # nothing may be BLOCKED or UNSIGNED
bash scripts/package-mac.sh
```

If the commit is older than this skill, run the preflight from another checkout and add
`--checkout "$PWD"`. If the voice recordings are not in that account, the check that passed
here counts, as long as the commit is the same.

### Windows

Guide: [docs/WINDOWS_RELEASE.md](../../../docs/WINDOWS_RELEASE.md). The installer is built and
tested only by the `Windows installer` workflow on GitHub. It makes no release, but its files can
be downloaded from the run by anyone signed in to GitHub. Use the successful run for exactly
this commit that the preflight names. If there is none and the maintainer said yes, start one
while this commit is still the newest on `main`, and check that the run's `headSha` is this commit:

```sh
gh workflow run windows-installer.yml --ref main
gh run download <run> --name neptype-windows-x64 --dir build/releases/windows-<version>
```

From the download, only the installer named in `package.json` is the release file. The ones in
`upgrade-fixture/` and `rollback-fixture/` are test installers that must never be given out.
Check that:
- `package.json`: `tested` is true, `testFixture` and `rollbackInjection` are false, and
  `sourceCommit` and `version` are right, and `voiceTyping` is true, or false if the maintainer
  asked for a build without it;
- `verification.json`: `success` is true;
- the SHA-256 of the file is the one in both of them and in the `.sha256` file;
- `installed-pad.png` shows Devanagari correctly (look at it);
- the run's `voice` job succeeded and was not skipped, for a build with voice typing.

The installer includes voice typing (Beta) by default. `NEPTYPE_VOICE=0` leaves it out: add
`-f voice=0` to the `gh workflow run` command, only if the maintainer asks. With voice typing,
these must be true before it is public ("Release pass mark" in the voice quality spec):
- the voice check under "Mac" passed on this commit's own code. The recordings stay on the
  maintainer's Mac, so it runs there; 70% is a goal. On Windows, GitHub's `voice-windows` job
  passed, which includes the silence and noise clips;
- the privacy policy on the website names voice typing on Windows;
- the notes call it Beta and say what section 5 lists;
- the maintainer tested the build where they can and gave the go-ahead for this release.

It is unsigned, and Windows warns about that. `scripts/sign-windows-update.sh` changes the
website's release file, so it belongs to publishing.

### Android

Guide: [platforms/android/README.md](../../../platforms/android/README.md), "Build" and
"Release bundle". Run the README's commands for all three processor types, with `ANDROID_HOME`
set, then in `platforms/android`:

```sh
gradle testDebugUnitTest bundleRelease assembleDebug bundletoolJars
```

- **Release file:** `app/build/outputs/bundle/release/app-release.aab`. It is signed only if
  `keystore.local.properties` is in the release checkout. That file holds passwords: the
  maintainer puts it there, you never open or copy it.
- **For testing on a phone:** `app/build/outputs/apk/debug/app-debug.apk`. It is not a release file.

The release has voice typing (Beta) unless it is built with `NEPTYPE_VOICE=0`. From the
repository root, check what is in it and the download size (add `--without` for a release
without voice typing):

```sh
python3 scripts/check-android-voice.py
```

### iPhone

Guide: [platforms/ios/README.md](../../../platforms/ios/README.md). The repository has no
signed build: no team in the project and no archive script. Build what CI builds, with
`DEVELOPER_DIR` set if the preflight says so. The first line fetches the speech model and its
runtime, without which the build stops:

```sh
python3 scripts/fetch-voice-runtime.py --target aarch64-apple-ios
xcodebuild -project platforms/ios/NepTypeMobile.xcodeproj -scheme NepTypeMobile -configuration Release \
  -destination generic/platform=iOS -derivedDataPath build/releases/ios-derived CODE_SIGNING_ALLOWED=NO build
sh platforms/ios/Tests/run-core.sh "$PWD"
```

The unsigned app is in `build/releases/ios-derived/Build/Products/Release-iphoneos/`. It proves
that the commit builds; it cannot go on a phone or to Apple. A signed build also needs an Apple
identifier for the Live Activity extension.

The release has voice typing (Beta) by default. Check that it is in the app and not in the
keyboard:

```sh
python3 scripts/check-ios-voice.py app build/releases/ios-derived/Build/Products/Release-iphoneos/NepTypeMobile.app
```

To leave voice typing out, add `NEPTYPE_VOICE=0` to the end of the `xcodebuild` command and
`--without` to the check.

### Linux

Guide: [platforms/linux/README.md](../../../platforms/linux/README.md). There is no Linux
package, and the README does not allow giving anything out yet. What can be made is a source
preview, for the maintainer only:

```sh
bash scripts/build-shared-engine.sh
(cd platforms/linux && NEPTYPE_TEST_CORE="$OLDPWD/engine/target/release/neptype-conformance" python3 -m unittest discover -s tests)
mkdir -p build/releases/linux && python3 platforms/linux/prepare_preview.py "$PWD/build/releases/linux/neptype-linux-source-preview.zip"
```

It never overwrites a file, so an earlier copy stops it.

One test here waits only a few seconds for the engine and can time out while other builds run.
Run the tests again when the computer is idle; if they pass then, report both results.

### Voice typing on Android, iPhone and Linux

The rules are in `openspec/specs/voice-quality/spec.md`, "Release pass mark".

**Android:** 70% is a goal, and no test on a real phone is needed. Before a public release with
voice typing:
- the voice check above passes on the Mac from this commit;
- the Nepali set and the silence and noise clips pass with the arm64 Android library of this
  commit, on an emulator or a phone;
- the maintainer tested the exact signed bundle and gave the go-ahead;
- the privacy policy names voice typing on Android (`androidVoicePublished`), the speech
  runtime's redistribution terms are settled, and the Play Console texts are entered.

If any of these is not met, or you cannot tell, no public release may have voice typing: build
the bundle with `NEPTYPE_VOICE=0`, check it with
`python3 scripts/check-android-voice.py --without`, and name the missing condition in the
summary. Nothing automatic stops a bundle with voice typing before the privacy policy covers it.

For the second condition, start one arm64 emulator or connect one arm64 phone, set
`ANDROID_HOME` and `NDK` (the NDK folder used for the build), and run this in bash from the
repository root. It runs the voice check with the Android build of the voice code on that
device, and leaves the private recordings on the Mac:

```bash
set -e
export PATH="$HOME/.cargo/bin:$PATH" ADB="$ANDROID_HOME/platform-tools/adb"
out="$PWD/build/releases/android-voice"; mkdir -p "$out/cxx"
tools=$(echo "$NDK"/toolchains/llvm/prebuilt/*)
python3 scripts/fetch-voice-runtime.py --target aarch64-linux-android
rustup target add aarch64-linux-android
# Only these two libraries: with the whole NDK folder on the search path the program crashes.
cp "$tools"/sysroot/usr/lib/aarch64-linux-android/libc++{_static,abi}.a "$out/cxx/"
(cd voice && CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$tools/bin/aarch64-linux-android28-clang" \
  RUSTFLAGS="-L native=$out/cxx" CARGO_TARGET_DIR="$out/target" \
  cargo build --locked --release --target aarch64-linux-android --bin neptype-voice-runner)
cargo build --locked --release --manifest-path engine/Cargo.toml
"$ADB" shell mkdir -p /data/local/tmp/neptype-voice
"$ADB" push "$out/target/aarch64-linux-android/release/neptype-voice-runner" \
  build/voice-runtime/voice-model.bin /data/local/tmp/neptype-voice/
# Stands in for the runner: copies each recording to the device and runs it there.
cat > "$out/runner.sh" <<'RUNNER'
#!/bin/bash
there=/data/local/tmp/neptype-voice; args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --model) args+=(--model "$there/voice-model.bin"); shift ;;
    *.wav) name=$(shasum "$1" | cut -c1-12).wav
      "$ADB" push "$1" "$there/$name" >/dev/null </dev/null || exit 1; args+=("$there/$name") ;;
    *) args+=("$1") ;;
  esac
  shift
done
exec "$ADB" shell -n "$there/neptype-voice-runner" "${args[@]}"
RUNNER
chmod +x "$out/runner.sh"
env -u NEPTYPE_VOICE_CLIPS python3 evaluation/voice/check.py --runner "$out/runner.sh" \
  --platform android-arm64 --report build/releases/android-voice-accuracy.md
"$ADB" shell rm -r /data/local/tmp/neptype-voice
```

It must end with `PASSED` and say `no text from any fixture`. "NOT RUN" for the mixed sets and
"Release mark: NOT MET" are expected here: those recordings are scored on the Mac.

**iPhone:** 70% is a goal. Before a public release with voice typing:
- the voice check above passes on the Mac from this commit;
- the silence and noise clips give no text through the arm64 iOS library of this commit. The
  simulator test below does this. The private recordings stay on the Mac and never go on a phone;
- the test on a real iPhone was done and the maintainer approved what it measured (tasks 1.3 to
  1.5 and 9.3 of the `voice-typing-ios` change);
- the maintainer tested that build and gave the go-ahead;
- voice typing is called Beta in the app, the App Store text and the notes;
- the privacy policy names voice typing on iPhone (`iosVoicePublished`, together with
  `androidVoicePublished` or after it, never before), and the speech runtime's redistribution
  terms are settled;
- before submitting, the maintainer decided on the risk with Apple's guideline 4.4.1, because the
  keyboard opens the app.

If any of these is not met, or you cannot tell, build with `NEPTYPE_VOICE=0` as under "iPhone" and
name the missing condition in the summary. Nothing automatic stops a build with voice typing
before the privacy policy covers it. A TestFlight build for invited testers is not a public
release; its test notes say what was not measured.

For the second condition, start an iPhone simulator on a Mac with Apple silicon and run:

```sh
python3 scripts/fetch-voice-runtime.py --target aarch64-apple-ios-sim
sh platforms/ios/Tests/VoiceHost/run.sh <simulator id>
```

It must say `0 failed` and end with `Voice typing passed`.

**Linux:** the rule keeps it out of public builds until, on that platform and with
that release's own code, at least 70% of English words are
right in the read set and in the held-out set, each on its own. Leave it out by default. If
the maintainer asks to put it in, run the voice check on that platform first and go on only if
it prints `Release mark: MET`. A private test build for invited testers is not a public
release; the summary must say that is what it is.

## 4. Summary

Write `build/releases/summary-<short commit>.md` and give the maintainer the same in chat, in
plain, short sentences. Read size and SHA-256 from the final files, after the last step that
changes them. Start with one sentence that says which platforms have a file ready to test,
which have only a test build, and which failed. Then:

- the commit, and the state of its required check;
- one table row per platform, failed ones included: file path, version and build, size,
  SHA-256, signed or not, release file or test build;
- **Checked:** what ran on this file, with real results. For the Mac add the word error rate,
  the English-word score of each voice set and whether the 70% goal was met;
- **Not checked:** what no one tested, such as Intel Macs, home Windows computers or real phones;
- **Missing before this can be released:** signing, version numbers, the gaps named above;
- **Please test:** 3 to 6 short steps per platform on the exact file, taken from what changed
  since the last release and always including typing `ma office janchu`. For a signed release
  file and for Windows add installing over the public version; a test build cannot do that. On a Mac with Apple silicon add voice typing with Option-V in two apps.

## 5. Draft release notes

For each platform with a version newer than the public one, write
`build/releases/notes-<platform>.md`. Read the changes since the last public release's commit
(`git log <last>..<commit>`). For Mac and Windows that commit is `sourceCommit` in
`landing-page/<platform>-release.json`, and the last notes are `gh release view <tag>`. For
Android and iPhone use the commit that set the last public version number. Name only what people will notice, call voice typing "Beta" (`बिटा` in Nepali), and copy the test
limits from the summary. For the first Mac release with voice typing the notes also say that
speed was measured on Apple silicon only and that voice typing is off on Intel Macs. For
Windows with voice typing they say that no person has tried it on a real Windows PC, until such
a check is recorded in `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`, and that speed and memory were not
measured on real hardware. For Android they say that speed and
memory were not measured on a real phone, until one was. For iPhone with voice typing they name
the iPhone model that speed and memory were measured on, and say that slower iPhones were not
measured.

## 6. Stop

Give the summary, list the files that need the maintainer's test, and stop. Do not offer to
publish an untested file. If the first Mac release with voice typing is next, remind them that
publishing it also sets `macVoicePublished` and the privacy policy's date.

Keep the release checkout: it holds the only copy of these files. Remove it only when the
maintainer says the release is out or dropped, following `CLAUDE.md`.
