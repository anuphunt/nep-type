# Voice typing in ordinary Windows builds

## Why

The maintainer decided on 2026-12-27 that voice typing ships together on all platforms, that
ordinary Windows builds include it as Mac builds do, and that people test it on Windows after
the release. Today's spec says the opposite: an ordinary Windows build cannot contain voice
typing, and nothing with it is public before 70% of English words are right and one person
has checked it on a real PC.

## What Changes

- `package.ps1` puts voice typing in the installer unless `NEPTYPE_VOICE=0`, the same build
  value as on the Mac. The `-WithVoice` switch and the `voice-test` file name are gone.
- `scripts/sign-windows-update.sh` no longer refuses an installer because of its name.
- The full installer check runs on the installer with voice typing, the one people get. A
  second job checks what voice typing adds, and that a version without it takes it away.
- A person who starts the Windows installer workflow by hand can choose a build without it.
- On Windows, 70% of English words becomes a goal, as on the Mac. The baseline rule, the
  silence and noise rule, the Beta label and the maintainer's go-ahead stay.
- A check on a real PC is no longer needed before a release. Release notes say that none was
  done until one is recorded.

Out of scope: the rules for Android, iPhone and Linux, and any release. The release notes and
the website's privacy policy are conditions for the later release, listed as manual tasks; this
change does not write them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `windows-voice-typing`: which Windows builds have voice typing, and what must be tested
  before a release.
- `voice-quality`: the release pass mark on Windows.

## Impact

- `platforms/windows/installer/`, `.github/workflows/windows-installer.yml`,
  `scripts/sign-windows-update.sh`, `scripts/tests/test_windows_voice_build.py`,
  `platforms/windows/README.md` and `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`.
- The Windows download grows by about 29 MB, also for people who never use voice typing.
- No change to the keyboard, the pad, the helper, typing or any other platform.
