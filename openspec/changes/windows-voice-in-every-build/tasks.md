# Tasks

## 1. Build

- [x] 1.1 `package.ps1`: `NEPTYPE_VOICE` decides, yes when unset; stop on an unknown value; one file name; `voiceTyping` in `package.json`.
- [x] 1.2 `neptype.iss` and the preview text: no tester wording.
- [x] 1.3 `scripts/sign-windows-update.sh`: no refusal by name.
- [x] 1.4 `windows-installer.yml`: the ordinary package has voice typing; a choice without it when started by hand; the voice job uses the package of the first job.

## 2. Checks and tests

- [x] 2.1 `verify.ps1`: the package is the kind that was asked for; its own setup helper is used.
- [x] 2.2 `verify-voice.ps1`: installed files against `package.json`; without over with, and with over without, each with the helper started.
- [x] 2.3 `test_windows_voice_build.py`: an unknown value stops the build; the text of each kind.

## 3. Docs

- [x] 3.1 `platforms/windows/README.md` and `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`.

## 4. Run

- [ ] 4.1 The Windows checks on GitHub pass on the final commit.

## 5. Manual, with the first Windows release that has voice typing

- [ ] 5.1 Release notes call voice typing Beta and say that no person has tried it on a real Windows PC and that speed and memory were not measured on real hardware.
- [ ] 5.2 The privacy policy on the website names voice typing on Windows before the release.
