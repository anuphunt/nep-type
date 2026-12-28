# Android releases include voice typing by default

## Why

The Android keyboard has voice typing (Beta), but a release has none of it unless it is built
with `-PneptypeVoice`, and it may not be public until 70% of English words are right in two
sets of recordings. One of those sets has no recordings yet. The maintainer decided on
2026-12-27 that voice typing ships together on all platforms, that public Android releases
include it by default, and that neither the 70% score nor a test on a real phone holds an
Android release back.

## What Changes

- An Android build has voice typing unless it is built with `NEPTYPE_VOICE=0`, the same value
  the Mac uses. It replaces `-PneptypeVoice`. Any value other than `0` or `1` stops the build.
- CI builds both kinds of release and checks that the one without voice typing has none of it.
- 70% on each set becomes a goal on Android, as on the Mac. The other conditions stay: scores no
  worse than the baseline, no text from silence or noise, the Beta label, and the maintainer's
  test of that exact build and go-ahead.
- A test on a real phone is not a condition. Until one is measured, the release notes say so.
- What must be settled before the first public Android release with voice typing is written down:
  the privacy policy, the speech runtime's redistribution terms and the Play Console texts.

Out of scope: publishing anything, the privacy policy's text and switch, version numbers, and
the rules of the other platforms.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `android-voice-typing`: which builds have voice typing, and what the first public release needs.
- `voice-quality`: the release pass mark is a goal on Android too.

## Impact

- `platforms/android/app/build.gradle`, `scripts/check-android-voice.py` and the Android job in
  `.github/workflows/shared-engine.yml`.
- An ordinary Android release downloads about 28 MB more on an arm64 phone and asks for the
  microphone when voice typing is first used.
- `platforms/android/README.md` and `.claude/skills/build-release/SKILL.md` describe the old
  default. They change only when the maintainer approves each file by name.
- No change to the keyboard, the engine, the voice library or any other platform.
