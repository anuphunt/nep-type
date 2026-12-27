# Proposal

## Why

People who find Roman typing slow, or who are holding the phone in one hand, want to
speak Nepali and get Devanagari. The maintainer has decided to add on-device voice
typing, labelled Beta, to the NepType system keyboard on every platform. This change is
the Android part. It depends on the parent change `voice-typing-core`, which owns the model, the
Cactus runtime, the shared voice library and its C ABI, silence gating, text
post-processing, insertion rules and the privacy rules.

## What Changes

- Add a mic key at the far right end of the Android keyboard's top bar, where Gboard has its
  microphone. It keeps that place while the bar is idle and while suggestions show, in
  normal fields in `ने+EN` and `ने` mode. The gear, or the arrow that opens all
  suggestions, moves one place to its left. On phones narrower than about 387dp the emoji
  beside three suggested words makes room for it. Tapping it in the middle of a word
  finishes that word first.
- Where the key is not shown (`EN` mode, voice typing off or unavailable, password and
  other literal fields) the bar stays exactly as it is today. This change does not offer
  the phone's own voice input in `EN` mode.
- Add a voice panel that covers the bar and keys while the microphone is on. It shows
  the permission explanation, listening, writing and error states, with Cancel and Done.
- Make dictation continuous: each pause ends a phrase, the phrase is inserted as its own
  edit, and listening goes on until Done, Cancel, 8 seconds of silence, a phrase that
  reaches the length limit, a change of field or app, a problem, or 5 minutes.
- Declare `RECORD_AUDIO` and an optional microphone feature. Because an input method
  service cannot show the permission dialog, add a small dialog-styled activity that
  asks for it, and that leads to Android Settings when Android no longer shows the
  dialog.
- Capture 16 kHz mono 16-bit PCM with `AudioRecord` in the keyboard's process and hand
  it over a pipe to a new isolated service process, which calls the shared voice library
  through a new JNI binding. The keyboard's process never loads the voice library, so
  ending that process returns the model's memory and a fault in it cannot take the
  keyboard down.
- Insert each phrase with the engine's voice text call in one edit, passing the two
  word rule flags and the Nepali digits setting, and offer the last phrase's unchanged transcript back through the
  bar's existing restore state.
- Ship the staged model in a new install-time asset pack under the neutral name
  `voice-model.bin`, stored uncompressed and mapped in place by file descriptor, the
  same way as the dictionary. Nothing on Android names the model, so a later model is a
  rebuild.
- Package the real voice library for `arm64-v8a` and `armeabi-v7a` and the parent
  change's stub for `x86_64`. On `x86_64` (most emulators and Chromebooks) the mic key
  is not shown.
- Hide the mic key where voice typing must not run: password and other literal fields,
  before the first unlock, while the screen is locked, on devices without a microphone,
  on low-memory devices, and where the host app asks for no microphone key.
- Add three switches to the keyboard's own settings panel, all on by default: "Voice
  typing" (tagged Beta), "English words in English" and "Numbers as digits".
- Add one skippable setup screen where people practise voice typing before using it in the
  keyboard, left out on devices that cannot run it, and a "Voice typing" card in Help with
  the switch and "Practice voice typing".
- Note one content-free record per dictation, which the app sends as a
  `voice_dictation` event under its existing analytics switch, the way keyboard days are
  sent today. The keyboard itself still sends nothing.
- Show "Beta" wherever voice typing is introduced, described or switched on.
- Change the privacy wording in setup and Help to cover speech where voice typing is offered, and record the Play Console
  data safety answers.
- Carry the analytics part of the privacy policy edit the parent change's
  `voice-privacy` spec requires, because Android is planned as the first app that sends
  the voice typing event.
- Hide the mic key until the keyboard process restarts after the model fails to load.
- Add JVM tests, build checks, checks on Android 15 arm64 emulators and screenshots.
  Speed and memory stay unverified until a real phone is measured, and the release notes
  say so.

### Visible changes

- A mic icon appears near the right end of the top bar when the keyboard is idle.
- The first tap explains why the microphone is needed and opens Android's permission
  dialog. Later taps start listening at once.
- While listening, a panel the size of the keyboard replaces the bar and keys.
- Setup has seven pages instead of six on supported devices; the new page 6 is "Try voice
  typing". Help has a "Voice typing" card.
- Where voice typing is offered, the setup guide says "Words you type or say never leave
  your device." and "Typing and voice typing (Beta) never use the internet". Elsewhere
  today's wording stays.
- Help says when voice typing is not available on the device.

Out of scope: anything the parent change owns (model choice, runtime, the C ABI,
silence gating, post-processing, insertion rules), the word rules behind the two flags
(the change `voice-text-normalization`), voice typing inside the app's typing
pad, voice commands and spoken punctuation, Bluetooth headset routing, a wake word,
other languages, and the other platforms.

## Capabilities

### New Capabilities

- `android-voice-typing`: the mic key, the voice panel and its states, the microphone
  permission flow, capture and hand-off to the shared voice library, where voice typing
  is unavailable, continuous dictation, the voice settings, the practice screen in setup, how the model and library
  ship, memory rules, dictation counts, the Beta label and the privacy statements for
  voice typing in the Android keyboard.

### Modified Capabilities

- `setup-guide`: the voice practice page joins the pages whose body stays at the top. The
  edit covers the iPhone app too, because Android ships first.

- `android-keyboard-top-bar`: the mic slot becomes a fourth region of the bar, and the emoji
  beside three words is left out on narrow bars while the mic key shows. The mic slot's own
  rules are in `android-voice-typing`; precedence, panel and right-action-area rules stay.

## Impact

- Android frontend:
  - `platforms/android/app/src/main/AndroidManifest.xml` (permission, optional feature,
    permission activity, isolated voice service)
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/` (`BarState.kt`,
    `BarLayout.kt`, `KeyboardView.kt`, `Icons.kt`, `SettingsPanel.kt`,
    `NepTypeInputMethodService.kt`, new voice files)
  - `platforms/android/app/src/main/java/app/neptype/keyboard/core/` (binding for the
    engine's voice text call, dictation notes)
  - a new `platforms/android/app/src/main/java/app/neptype/keyboard/voice/` package for
    the voice process (service, JNI binding)
  - `NepTypeApplication.kt` (skip the dictionary in the voice process)
  - `platforms/android/app/src/main/java/app/neptype/keyboard/app/` (permission
    activity, practice screen, Help card, setup and help wording)
  - `platforms/android/app/build.gradle`, `settings.gradle`, a new asset pack module,
    `app/src/main/cpp/CMakeLists.txt`, `proguard-rules.pro`
  - a new JNI source file beside `shared/cpp/neptype_jni.cpp`, an addition to that file
    for the engine's voice text call, and a script that builds the voice library for
    Android
  - JVM tests under `platforms/android/app/src/test/`
- Download size for an arm64 phone grows from about 141 MB to an estimated 173 to
  177 MB (unverified until measured; a build check fails at 200 MB), against the 200 MB limit the Android README cites.
- New third-party material on Android: the voice runtime and the voice model the parent
  change pins. Their notices are owned by the parent change.
- Play Console: data safety form and store listing.
- Website: `landing-page/legal-pages.mjs` and its tests, for the analytics part of the
  privacy policy.
- No engine language logic, no network use by the keyboard or the voice process, and no
  storage of audio or transcripts. One new analytics event, `voice_dictation`, sent by the
  app with bucketed, content-free fields.
