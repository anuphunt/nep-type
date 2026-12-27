# Tasks

## 1. Build

- [x] 1.1 Set `neptype_voice_architectures` to `arm64` in `scripts/mac-voice.sh`.
- [x] 1.2 `--voice-check --require-model`: status 3 where the build turns voice typing off.
- [x] 1.3 `scripts/check-mac-bundle.py`: stop when arm64 is not in the list; with `--release`, stop when a part that is not in the list does not end with status 3.

## 2. Checks and tests

- [x] 2.1 `VoiceCheck.swift`: the arm64 part must be complete; the x86_64 part is complete or refuses Option-V and shows the menu line of the spec.
- [x] 2.2 `test_mac_voice_typing.py`: the model and recording checks run in each part where voice typing is on; the other part must say that it is off.
- [x] 2.3 `test_mac_voice_build.py`: a built app is on for arm64 only; a runtime library in it is found; a build with Intel on still needs exactly one; a list without arm64 is found.
- [x] 2.4 App smoke test: with voice typing not offered there is no voice setting, no practice screen and no mention in the About text. In an x86_64 build that has it off, only these voice checks run.
- [x] 2.5 Test the release-only check with stand-in tools: the part that is off must end with status 3, and where both are on both must name the same model.

## 3. Run

- [x] 3.1 Swift tests, script tests on a universal build, the app smoke test with and without voice typing and in the x86_64 part under Rosetta, and the input method's typing checks in both parts.

## 4. Manual

- [ ] 4.1 On a real Intel Mac, when there is one: the menu line, Option-V, typing, no practice screen, no voice entry in Typing Settings, and the About text.
- [ ] 4.2 Release notes (GitHub and the update feed): voice typing is not on Intel Macs yet. This replaces the Intel wording of task 8.2 in `voice-typing-macos`.
