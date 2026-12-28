# Tasks

## 1. Build

- [ ] 1.1 `platforms/android/app/build.gradle`: `NEPTYPE_VOICE` decides for debug and release; unset is on; another value stops the build with a message; `-PneptypeVoice` is gone.
- [ ] 1.2 `scripts/check-android-voice.py`: its description names the new value.
- [ ] 1.3 The Android job in CI builds and checks the ordinary release, then the one with `NEPTYPE_VOICE=0`.

## 2. Run

- [ ] 2.1 Ordinary release: the package check passes, over a build without voice typing.
- [ ] 2.2 `NEPTYPE_VOICE=0`: the check `--without` passes, over a build with voice typing, and with no model or voice library staged.
- [ ] 2.3 `NEPTYPE_VOICE=yes` stops before building.
- [ ] 2.4 Unit tests pass with voice typing and without it.
- [ ] 2.5 The check fails on the wrong kind of release, in both directions.
- [ ] 2.6 Record the download size with and without voice typing.
- [ ] 2.7 `NEPTYPE_VOICE=0 gradle assembleDebug`, over a debug build with voice typing: the APK has no model, voice library, voice licence file or `RECORD_AUDIO`.
- [ ] 2.8 Right before archiving, take "Release pass mark" from the newest main and add only the Android parts to it. The Windows and iPhone changes edit the same requirement, and archiving replaces all of it: their wording must still be there afterwards.

## 3. Manual, before the first public release with voice typing

- [ ] 3.1 The privacy policy names voice typing on Android, in both languages (`androidVoicePublished`).
- [ ] 3.2 The speech runtime's redistribution terms are settled.
- [ ] 3.3 From the release's commit: `scripts/verify-voice-accuracy.sh` passes on the Mac with the recordings, and the Nepali set and the fixtures pass with the fixture runner built for `aarch64-linux-android`, on an arm64 emulator or phone. The first alone is not enough. The maintainer tests that exact build and gives the go-ahead.
- [ ] 3.4 The release notes call voice typing Beta and say that it was not measured on a real phone, if none was.
- [ ] 3.5 Play Console: the data safety form and the English and Nepali listing say what "Play Console declarations" requires.
- [ ] 3.6 With the maintainer's approval by file name: `platforms/android/README.md` and `.claude/skills/build-release/SKILL.md`.
