# Proposal

## Why

People who use the NepType keyboard on iPhone and iPad can only type. The maintainer has decided to add on-device voice typing on every platform, with the shared parts in the parent change `voice-typing-core`. iOS is the hardest platform: a keyboard extension cannot use the microphone at all, so the keyboard has to hand recording to the NepType app and get text back. The maintainer's instruction for this is "we'll do whatever Wispr Flow is doing", so this change records what Wispr Flow does and specifies the same flow for NepType, with speech recognised on the device instead of in the cloud.

## What Changes

- A microphone key in the keyboard's bottom row, absent in secure and other literal fields, in fields the keyboard cannot classify as ordinary text, and in English mode. Voice typing is labelled "Beta" ("बिटा") everywhere it is introduced or switched on.
- A **voice session** kept by the NepType app: the first tap on the microphone key opens the app, which starts listening and tells the person to go back; while the session lasts, later dictations start and finish inside the keyboard with no app switch. The session ends by itself after a period without dictation (always 5 minutes on a device without a passcode), on lock, after an error and when one dictation reaches 5 minutes, and the person can end it at any time.
- Continuous dictation: a listening panel over the keys with Cancel and Done; each phrase is inserted when the person pauses, as its own undo step, while listening goes on. Listening stops by itself after silence, after a phrase of 120 seconds and 5 minutes after it started.
- Recognised text comes back from the app in memory, is prepared by the typing engine as `voice-typing-core` specifies, and is inserted at the cursor as one edit with an Undo control.
- First-use screens in the app for microphone permission, shown when the person first uses the microphone key, and a new reason to allow Full Access. **Voice typing needs Full Access; typing does not, and stays as it is.**
- **One practice page in setup.** Page 6 of 7, before the privacy page: the person taps a large microphone button, says "म आज office जान्छु" and sees what was recognised. The app records there itself, so it needs the microphone permission and not Full Access. It can be skipped at any moment. The page follows the design the maintainer approved.
- A "Voice typing" card with a Beta label in the app's "Settings and help": the on/off switch, "Practice voice typing", which opens the same page, and "Start voice typing".
- The model file (packaged as `voice-model.bin`) and the shared voice library from `voice-typing-core` are in the **app only**. The keyboard extension gets neither. There is no separate download.
- When iOS ends the app during a trip to Settings from the voice page, the guide opens again at the right page.
- The app declares the `audio` background mode and a microphone usage description, and shows a Live Activity while a session is on.
- A one-time hint in English mode that says where Apple's own dictation is.
- iOS's own microphone below the keyboard is turned off while NepType's microphone key is shown.
- Two keyboard settings, on by default: "English words in English" and "Numbers as digits", passed to the engine as flags, together with the keyboard's existing Nepali digits and "Space before ।" choices.
- One content-free `voice_dictation` analytics event per dictation, sent by the app under its existing analytics switch.
- Privacy policy text, `PrivacyInfo.xcprivacy` and the App Store privacy answers are updated to say what voice typing does with sound. The shared voice typing and analytics text comes with the Mac and Android changes, merged before this one; this change adds the iOS statements and rewords what iOS makes untrue.
- **Public releases have voice typing in them, on by default,** and it ships on all platforms together. 70% of the English words right is a goal on the iPhone, as on the Mac; that part is a reading of the maintainer's answer, see decision 21 in `design.md`.
- **A test on a real iPhone comes before a public release.** It was planned as a gate before any product code. The maintainer decided on 2026-12-28 to build now and test all platforms together, so it is postponed, not passed.

Not in this change: anything `voice-typing-core` owns (the model, the voice library and its C ABI, apart from a build option that makes the stub, silence gating, post-processing of recognised text, the insertion and privacy rules shared by all platforms), voice typing inside the app's own typing pad, the word rules behind the two settings (`voice-text-normalization`), punctuation commands, other languages, the system's dictation, and the Mac, Android, Windows and Linux keyboards.

## Capabilities

### New Capabilities

- `ios-voice-typing`: voice typing in the NepType iPhone and iPad keyboard: the microphone key, the voice session and hand-off to the app, permissions, recording states, how text returns and is inserted, limits, privacy and the test on a real iPhone that a public release needs.

### Modified Capabilities

- `ios-keyboard-setup`: a trip to Settings from the voice page is remembered, and after a restart the guide opens on the page the person needs next instead of the first page on how to use the keyboard. Such a trip counts no "keyboard seen" event.
- `voice-quality`: the 70% mark is a goal on the iPhone, with the conditions a public Mac release has in its place. The silence and noise fixtures also run through the iOS library.
- `voice-runtime`: a build option makes the voice library a stub for a target that has a runtime, for builds without voice typing.

`iphone-haptics-setup` is unchanged: the haptic feedback page stays last, and its rule that Full Access is not asked for twice covers the trip from the voice page.

## Impact

- Depends on `voice-typing-core` and its "Platform contract". `design.md` lists where iOS departs from that contract and what the maintainer decided. The contract's runtime-library call and its typing-pad composer actions do not apply to iOS.
- `Sources/NepaliCore`: nothing new; the Swift binding for the engine's voice text call (`VoiceText.swift`) came with the Mac version.
- `voice/build.rs` and `scripts/build-apple-voice.sh`: the option for the stub. CI's `apple` job fetches the model and also builds once without voice typing.
- `Sources/VoiceDictation`: the Mac's library, audio and word-setting files are compiled for iOS too; a few declarations move between files there, with no change to the Mac. `design.md` says what is shared and what is not.
- `platforms/ios/NepTypeKeyboard/`: `KeyboardViewController.swift` (key, states, insertion), a new link file compiled into both targets like `UpdateNotice.swift`, `PrivacyInfo.xcprivacy`.
- `platforms/ios/NepTypeMobile/`: a new page in `KeyboardSetup.swift` with its practice recorder, a new card in "Settings and help", a new voice session (audio capture, the voice library, session lifetime), new screens, `AppDelegate.swift` (opening from the keyboard), `Info.plist` (`NSMicrophoneUsageDescription`, `UIBackgroundModes` `audio`, a URL scheme, Live Activity support), `PrivacyInfo.xcprivacy`, and a small Live Activity widget extension target.
- `platforms/ios/NepTypeMobile.xcodeproj`: the voice library and `voice-model.bin` in the app target only. The x86_64 simulator gets core's stub and no voice typing.
- The app download grows by the size of the model and the voice library.
- `landing-page/legal-pages.mjs` (English and Nepali privacy text) and the App Store privacy answers.
- Tests in `platforms/ios/Tests/SimulatorHost/` and `platforms/ios/NepTypeMobile/Tests/`.
- App Review risk: background audio and opening the app from a keyboard are used by shipping apps but are not documented as allowed. See `design.md`.
