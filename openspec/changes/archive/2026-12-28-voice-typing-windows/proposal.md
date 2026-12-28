# Proposal

## Why

NepType is adding on-device voice typing to the system keyboard on every platform. The
shared model, runtime, voice library and text rules are specified in the parent change
`voice-typing-core`. Windows needs its own change because the keyboard is a TSF text
service that is loaded into every host application, as 64-bit and as 32-bit code. A
microphone, a speech model and an inference engine that has no 32-bit build cannot
live inside those processes.

## What Changes

- Add one voice helper process, `NepTypeVoice.exe` (x64), which is the only NepType
  process that opens the microphone, loads the model and runs the shared voice library.
  It starts on first use, serves one signed-in session and exits when idle.
- Add a small voice client to the text service (`NepTypeTsf.dll` and
  `NepTypeTsf32.dll`). It reaches the helper over a named pipe that only the same user,
  in the same session, at medium integrity can open, and it checks that the pipe server
  is the installed helper.
- Add a shortcut, **Ctrl+Shift+Alt+M**, that turns the microphone on and off for the
  focused field in Nepali + EN and All Nepali, a one-time question at its first use, and
  an on/off switch in the tray menu and the pad's More menu. Off passes the shortcut to
  the app. The feature is labelled "Voice typing (Beta)" everywhere. In English mode
  NepType does not dictate; the shortcut shows a note that points to Windows' own voice
  typing on Win+H, which NepType leaves alone and cannot start itself.
- Add one skippable screen after the pad's first-run keyboard setup guide where the person
  can practise voice typing, opened again with "Practice voice typing" in the menus. The
  helper listens and the pad shows the result, so it works before the keyboard is added.
  Practice text is never saved. The screen is left out where voice typing cannot run.
- Dictate continuously: after each pause the phrase just spoken is inserted while the
  microphone stays open. The microphone turns off on a second press, after 8 seconds
  without speech, when a phrase reaches the 120-second limit, when the person types a
  character (kept and entered after the phrase), when focus leaves the field or the
  caret is moved, on an error, and in any case 5 minutes after it was turned on. Speech
  already recorded is still transcribed, unless the person cancels.
- Add a recording indicator window owned by the helper. It is on screen for as long as
  the microphone is open, shows the words heard so far, and has Stop and Cancel.
- Insert each phrase through TSF in its own edit, written the way a typed word is, so
  each phrase is one undo step and the caret behaves as it does after typing. The text
  to insert comes from the core's engine call; when it differs from what was heard, the
  candidate window offers the transcript back.
- Add two settings to the tray menu and the pad's More menu, both on by default, that
  are passed to the engine call: "English words in English" and "Numbers as digits". The
  keyboard's existing "Nepali digits" setting is passed with them. Text that cannot be
  inserted (focus moved, a word is being typed, the app refused the edit) is never
  written somewhere else; it stays readable in the indicator until closed.
- Handle the Windows microphone privacy setting, a missing microphone and a device that
  disappears mid-recording, each with a plain message and no retry loop.
- Make 32-bit host apps work: the 32-bit text service talks to the same 64-bit helper.
- Keep voice typing off where typing conversion is already off (password, PIN, URL,
  email, number, read-only and console fields, the secure desktop) and, in this first
  version, in apps run as administrator, Store apps in an AppContainer and low-integrity
  processes.
- Extend the installer: the helper, the Windows build of the shared voice library
  (`neptype_voice.dll`), the Cactus engine library it uses (`libcactus.dll`) and the
  model, under the neutral name `voice-model.bin`, join
  the hash-bound keyboard payload; `package.ps1`, `verify.ps1`,
  `bind_payload.py`, `keyboard_setup.cpp` and `neptype.iss` learn the new files.
- Record how the Cactus engine reaches an MSVC-built program (see `design.md`, D11):
  the prebuilt `libcactus.a` cannot be linked by MSVC, so the core's MSVC-built voice
  DLL uses Cactus's own `libcactus.dll`. The installer ships it beside the voice DLL,
  bound by hash; the helper gives the voice library its full path and never loads or
  links it; the voice library opens it after its own hash check. No LLVM MinGW
  toolchain is needed. The route ran on GitHub's Windows machine on 2026-12-27
  (`design.md` D11).
- Reconcile the Windows README's statement that the keyboard uses no "network service
  or subprocess per key": typing still uses neither; voice typing adds one helper
  process per signed-in session, started only when voice typing is used.

Out of scope: voice typing into the typing pad's document (the practice screen is the
only place in the pad that listens), ARM64 Windows (still not supported by the
installer), analytics (the Windows keyboard has none and this change adds none, so the
core's `voice_dictation` event is not sent on Windows), voice commands, punctuation by
voice, model choice or download, and anything the parent change owns (vendoring, the
voice library's C ABI, silence gating, language, text post-processing, insertion text
rules, privacy rules).

## Capabilities

### New Capabilities

- `windows-voice-typing`: the Windows helper process and its lifetime, the pipe between
  the text service and the helper and its access control, the dictation shortcut and
  recording indicator, the Beta label, microphone capture and the Windows privacy
  setting, phrase-by-phrase dictation, inserting each phrase through TSF, the two voice
  settings, the switch and the practice screen, 32-bit host apps, where voice typing is
  off, supported architectures, and the installer payload.

### Modified Capabilities

None. No requirement in `openspec/specs/` changes. Typing behaviour is untouched.

## Impact

- Depends on `voice-typing-core` for the shared voice library, the model file, the
  engine call that turns a transcript into the text to insert, and the privacy rules.
  This change follows that change's "Platform contract", Decisions 11 to 13 and the
  maintainer's decisions as they stood on 2026-12-24; `design.md`, "Assumptions about
  voice-typing-core", lists what is taken from it and twelve points (C1 to C12) where
  Windows differs or reads the contract in a particular way; all are settled with the
  core or by the maintainer. The maintainer's decisions are listed at the end of
  `design.md`; the open questions are whether a public release may come before a person
  has tried it on a real PC, and who that tester is.
- The privacy policy is not edited here: the Mac change carries its voice section and
  Android the analytics sentences.
- The two voice settings are rules of the engine (`voice-text-normalization`, landed on
  2026-12-25); Windows only passes them.
- An ordinary Windows build holds no voice files. Only a build that asks for them with
  `-WithVoice` does, its installer is named as a voice test, and the update-signing script
  refuses it, so voice typing cannot become public by accident.
- New code under `platforms/windows/`: a `voice/` folder for the helper, a voice client
  and protocol header shared by both text-service builds, and tests.
- Changed code: `tsf/live_service.cpp` (shortcut, client, insertion),
  `tsf/owned_range.cpp` (reading around a selection), `tsf/candidate_window.h`
  (transcript choice, note duration),  `main.cpp`
  (practice window, first-run step, tray and More menu items), `CMakeLists.txt`, and
  outside `platforms/windows` the shared C++ engine wrapper `shared/cpp/engine.hpp`
  (bind the voice call),
  `installer/neptype.iss`, `installer/keyboard_setup.cpp`, `installer/bind_payload.py`,
  `installer/package.ps1`, `installer/verify.ps1`, `installer/preview-voice.txt`, and
  `.github/workflows/windows-installer.yml` (voice files, runner tests).
- Documents that change, approved by name by the maintainer:
  `platforms/windows/README.md` and `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`. A line on the
  MinGW-w64 runtime in `THIRD_PARTY_NOTICES.md` still needs that approval.
- The installer with voice typing grows by about the size of the model file plus a few MB for the helper
  and voice library, and the model is on disk twice after installation (unverified
  until the package is built; the pull request records both sizes). Setup removes the
  voice files of older version folders after an upgrade so the copies do not add up.
- Budgets (100 MB, 4 s load, 1.5 s for 15 s of speech) are unverified on Windows: no
  PC is available to measure on, and the release notes say so. The GitHub Windows runner
  covers what needs no person; `design.md` D18 lists what stays untested.
- New third-party material on Windows is only what the parent change vendors (Cactus,
  the model). This change adds no other dependency.
- Privacy: audio is captured and transcribed in one local process and never written to
  disk or sent anywhere. The helper has no network code; the installer check proves it
  from the binaries' import tables.
