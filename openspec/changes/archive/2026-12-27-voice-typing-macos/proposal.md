# Proposal

## Why

People who use NepType as their Mac keyboard can only type. The maintainer has decided to add on-device voice typing on every platform, using the bundled model through the shared voice library that `voice-typing-core` (done and archived) added. It ships labelled Beta. This change covers the Mac part: how a person speaks into any text field through the NepType input method, with nothing leaving the Mac.

## What Changes

- The NepType input method ("NepType Input.app", shown as **NepType Nepali**) gains voice typing, labelled **Beta** everywhere the Mac introduces it. In the Nepali modes **Option-V** turns the microphone on and off and **Esc** discards the phrase in progress. The input menu gains a **Voice typing (Beta, Option-V)** item that does the same.
- Dictation is continuous: after each 2.0 s pause the phrase is inserted as its own edit and listening goes on with the microphone open. The microphone turns off on Option-V, after 8 s with no speech, after a phrase that reaches the 120 s limit (its text is inserted first), after a session that hears no speech or fails, 5 minutes after the dictation started, when the field or app changes, and (Mac additions) on Esc, on any other key and when secure input turns on.
- While it listens, a small floating panel near the caret shows that the microphone is on, the text heard so far and the two keys. Nothing is written into the document until a phrase ends; each phrase then arrives as one insert with the caret after it. Whether an app's Undo treats each phrase as its own step is the app's decision.
- The input method asks for the microphone the first time voice typing is started. It carries its own usage description and is signed with the `com.apple.security.device.audio-input` entitlement (required under the release build's hardened runtime). If the person says no, typing works as before and the panel says where to allow it.
- The microphone is captured in the input method process, mixed to mono and handed to the shared voice library (`neptype_voice`) at a rate it accepts. Audio stays in memory and is never written to disk or sent anywhere.
- The final transcript goes through the typing engine's voice text call for spacing and mode rules before it is inserted. When the engine changed a word, **Tab** brings back the phrase as heard for 5 seconds.
- Keys pressed while speaking turn the microphone off. The phrase in progress is written first, then every character typed meanwhile, in order; none is lost. Keys that type nothing, such as Return and arrows, are not applied, and the panel says so.
- Two new input menu settings, both on by default, passed to the engine as flags: **Voice: English words in English** and **Voice: numbers as digits**. Their rules belong to `voice-text-normalization`. The existing **Nepali digits** setting is passed as a third flag, so dictated digits are written ०–९ in All Nepali mode when it is on.
- **Not in English mode.** There Option-V is left alone and the menu points to macOS Dictation as a macOS feature. The input method cannot start macOS Dictation itself (no public API known; unverified).
- **No analytics.** The Mac apps have none today and this change adds none, so the core's `voice_dictation` event is not sent from the Mac.
- Voice typing does nothing while macOS secure input is on (password fields and apps that turn secure keyboard entry on).
- **In Mac releases by default, as Beta.** One build value, `NEPTYPE_VOICE`, decides whether a build has voice typing. Releases (`scripts/package-mac.sh`), local builds (`scripts/build.sh`) and CI have it on; `NEPTYPE_VOICE=0` leaves it out. A build without it has no trace of voice typing and Option-V types its usual character. Merging publishes nothing: the maintainer tests the signed build before it is public.
- **The 70% mark is a goal on the Mac.** The maintainer decided this for the Mac only. A public Mac release needs their go-ahead for that exact signed build, scores no worse than the baseline and no text from silence or noise. Other platforms keep the mark.
- **Both Mac architectures.** The release stays one universal download. The arm64 slice uses the runtime's static library. The x86_64 slice (Intel Macs) uses the runtime's shared library `libcactus.dylib`, which `voice-typing-core` pins by SHA-256 in its manifest: it is bundled inside the input method and signed with the app. The input method gives its path to the voice library at start (`neptype_voice_set_runtime_library`) and never links or loads it itself; the voice library opens it on first use. If it is missing or cannot be loaded, voice typing is not offered and typing is unaffected. The dylib needs macOS 11.0, which is below NepType's minimum of 13.0. The Intel route works in a signed bundle under Rosetta (core task 9.4).
- The staged model ships once, as `voice-model.bin`, inside the nested input method bundle, next to the dictionary pack. Nothing is downloaded separately. No Mac file names the model, its size or its hash. The Mac download and each Sparkle update grow by the model's size.
- Release signing passes an entitlements file for the input method only, and the release script checks the entitlements, the usage description and the model file before notarizing.
- **One practice screen in the app's setup.** After Keyboard setup has added the NepType keyboard, the app shows one screen, **Try voice typing** (Beta), where the person can say `म आज office जान्छु` and see the text. It can be skipped in every state and opened again from Typing Settings. Its states and wording are the core's. The input method does the listening, so the microphone permission given there is the one voice typing needs in every app.
- **An on/off switch** for voice typing in the app's Typing Settings, on by default. Off gives Option-V back its `√`.
- The typing pad itself does not get voice typing in this change (reason in `design.md`).
- The app's About text says there are no network requests and no system-wide input method. Both are untrue today, apart from voice typing, and are corrected here.

## Capabilities

### New Capabilities

- `mac-voice-typing`: voice typing in the NepType Mac input method: starting and stopping, the recording panel, microphone permission, capture and hand-off to the shared voice library, insertion through InputMethodKit, secure input, the practice screen and the on/off switch in the app, both Mac architectures and the bundled x86_64 runtime library, where the model lives, and release signing.

### Modified Capabilities

- `voice-quality`: the release pass mark is a goal on the Mac and stays a requirement elsewhere.

No main spec covers the Mac input method today, and typing behavior is unchanged except that Option-V is taken in the Nepali modes where voice typing is offered.

## Impact

- Builds on `voice-typing-core`, which is implemented and archived; its contract is in the main specs `openspec/specs/voice-*`. `design.md` lists what this change takes from it and twelve points (M1–M12) where the Mac differs or adds to it. A Mac input method cannot see a field's kind, so it uses the core's exception for desktop input methods: voice typing starts only from the shortcut, the menu item or the practice screen's microphone button, and never under secure input. An app may join phrases into one undo step; the maintainer has accepted that.
- `Sources/NepTypeInput/`: `main.swift` (shortcut, menu item, session hooks on focus and input-source changes, a `--voice-check` self-check) and new files for the panel and the adapter to the voice library. The dictation logic is in a new Swift target, `Sources/VoiceDictation`, which has no C dependency.
- `Sources/NepaliKeyboard/main.swift` and a new file beside it: the practice screen after Keyboard setup, the voice typing entry in Typing Settings, and the About text. The app gets no voice library, model, microphone entitlement or usage description. The shared on/off value and the practice messages are in `Sources/VoiceDictation`.
- `Package.swift` and `shared/include/module.modulemap`: the voice library's header module, the `VoiceDictation` target, and the link to the voice library when `NEPTYPE_VOICE=1`. The library comes from the existing `scripts/build-apple-voice.sh macosx`.
- `Sources/NepaliCore`: the Swift adapter for the engine's voice text call, shared with the iOS change.
- `scripts/build-input-source.sh` and `scripts/build.sh` (voice typing on unless told otherwise; the voice library, and `scripts/fetch-voice-runtime.py` for the model, licence files and x86_64 runtime library; usage description), `scripts/package-mac.sh` (voice typing off unless told otherwise; entitlements for the input method, signing the runtime library, pre-notarization checks), a new `platforms/mac/NepTypeInput.entitlements`.
- `.github/workflows/shared-engine.yml` and `scripts/verify-local.sh`: run the Mac job when a voice input changes, build and check both forms of the app, and run the new self-check. Plain `swift test` still needs only the engine library.
- Mac releases with voice typing must be built on an Apple silicon Mac with Rosetta installed, because the release script loads the model through both slices of the built input method.
- The input method gains one nested dynamic library. It adds about 1 MB (the wheel that holds it is about 873 KB; not measured). No Intel Mac is available, so the Intel slice is only proven to work under Rosetta and on a hosted shared Intel Mac, where 15 s of speech took 0.8 s and 1.8 s in two runs (for information only). Its budgets stay unverified, and voice typing ships there as Beta with release notes saying that speed and memory were not measured on a real Intel Mac. Once someone measures a real Intel Mac, voice typing is turned off on Intel if 15 s of speech takes over 3 s to appear; between 1.5 s and 3 s it stays, and the release notes say it is slower there.
- Download size: the Mac DMG grows by the size of the staged model, from about 118 MB to about 148 MB with the model pinned today (estimate, not measured); the installed input method grows by the same amount. Once voice typing has been used, the input method may hold up to about 100 MB more memory until it quits (the core's budget; unverified until measured on the reference Mac, a MacBook Pro with an M3 Pro and 18 GB; slower Macs and Macs with less memory are not measured).
- **Behavior change:** in the Nepali modes, where voice typing is offered and switched on, Option-V no longer types `√` (U.S. layout) while NepType is the selected input source.
- No change to the Rust engine, the voice library, the dictionary pack, accuracy baselines or other platforms from this change.
- Privacy policy: the Mac is the first platform to ship voice typing, so this change adds the voice typing section to `landing-page/legal-pages.mjs`, in English and Nepali. The section stays hidden on merge and is published as part of the first Mac release with voice typing turned on, just before its download is public. It adds no analytics sentence and rewords no existing one; Android carries that part (task 8.5).
- Beta wording and the practice screen's texts are read from the core's `shared/voice/strings.json`, and so are the labels of the two voice settings.
