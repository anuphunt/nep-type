# Design

## Context

See `proposal.md` for why. The maintainer's instruction for the iPhone keyboard is "we'll do whatever Wispr Flow is doing". This section records what Wispr Flow does, what iOS allows, and what this repository already has. Labels used below:

- **Verified**: a fetched page says it.
- **Snippet**: seen only in a search-result summary; the page could not be fetched.
- **Inferred**: reasoned from sources; no source says it.
- **Unverified**: not known. Nothing here was tried on a device.

### What Wispr Flow does (researched 2026-12-24)

Wispr Flow has had two designs. The second replaced the first as the normal path in November 2026.

**Design A, "Flow session" (2025 to November 2026, now the fallback).**

| Step | What happens | Evidence |
| --- | --- | --- |
| Tap the key | The keyboard's "Start Flow" key opens the Wispr Flow app, which starts a session | Verified: [9to5Mac, 2025-06-30](https://9to5mac.com/2025/06/30/wispr-flow-is-an-ai-that-transcribes-what-you-say-right-from-the-iphone-keyboard/) |
| Return | Automatic when the app can find a way back, with a one-time alert to accept; otherwise the person swipes right along the bottom edge | Verified: [Wispr docs, "Adapting to iOS 26.4"](https://docs.wisprflow.ai/articles/6269634092-adapting-to-ios-26-4) |
| Return on iOS 26.4 and later | Automatic return stopped working for third-party keyboards because the keyboard can no longer learn which app it is in. People swipe back by hand | Verified: [Superwhisper docs](https://superwhisper.com/docs/common-issues/ios-26-keyboard-changes.md), [Cult of Mac, 2026-11-22](https://cultofmac.com/news/third-party-voice-typing-iphone-finally-works-way-should). How Wispr reopened the host app before 26.4 is inferred (a non-public host bundle ID) |
| Later dictations | The app keeps the microphone on in the background, so the keyboard starts and stops dictation with no app switch. Sound is processed only between start and stop | Verified that the session persists: [Wispr docs, orange dot article](https://docs.wisprflow.ai/articles/3634682593-why-the-orange-dot-or-mic-indicator-stays-on-after-dictating-ios). "Processed only between start and stop" is a snippet. That it uses the `audio` background mode is inferred |
| How long | Setting "Disable Flow after": Never, 1 hour, 15 minutes, 5 minutes (default), Immediately. The clock runs only while the app is in the background and the keyboard is not in use | Verified, same page |
| What ends it | The timeout, a Control Center control, the stop control in the Live Activity, an interruption, or low memory | Verified, same page |
| What the person sees | The orange microphone dot and a Dynamic Island pill or Live Activity for the whole session | Verified, same page |
| Permissions | Microphone and Full Access are both required. Without Full Access the keyboard shows "Enable Full Access" with "Open Settings"; before setup it shows "Start" instead of the microphone | Verified: [setup article](https://docs.wisprflow.ai/articles/7453988911-set-up-the-flow-keyboard-on-iphone), [post-onboarding article](https://docs.wisprflow.ai/articles/7523910584-try-flow-in-your-apps-ios-post-onboarding-experience) |
| While recording | A check button finishes, an X cancels and discards the sound. The key brightens with a short buzz. Typing is unavailable while recording or processing | Verified, same pages. A waveform is not documented |
| Limit | One dictation lasts at most five minutes | Verified, orange dot article |
| Interruptions | Calls, Siri and alarms stop recording; what was captured is still transcribed. Connecting or disconnecting an audio device ends the dictation | Verified, same page. Behavior on lock: not found |
| Other sound | Music is not paused or lowered, so speaker sound can leak into the text. With a Bluetooth microphone music drops to call quality, so "Built-in mic" is on by default | Verified: [background audio article](https://docs.wisprflow.ai/articles/8415579688-why-wispr-flow-doesn-t-pause-background-audio-on-iphone-ios) |
| How text returns | Unverified for Wispr. Another developer describes "an App Group command and a Darwin notification" for the same pattern | Verified for that developer only: [Apple forum thread 843118](https://developer.apple.com/forums/thread/843118) |

**Design B, recording inside the keyboard (since November 2026).** Wispr's docs now say the keyboard records in place, and the app opens only when in-keyboard dictation is off, the app is already running in the background, or Lockdown Mode is on (verified, "Adapting to iOS 26.4"). Press reports say this probably works by putting a nearly invisible web view in the keyboard and using the browser's microphone API, because WebKit records in a separate process; they call it "not an official API". Raycast shipped it first on 2026-11-19 and Wispr Flow, Superwhisper, Aqua Voice and others followed within hours (verified as press speculation: Cult of Mac, 2026-11-22). Superwhisper says its in-keyboard recording works only with cloud models (verified, its docs).

**Complaints** (verified): having to reopen the app and swipe back several times (App Store review); setup is fiddly (9to5Mac); the orange dot lingers after dictating (Wispr docs); a developer's privacy concern that the microphone stays available between dictations (Apple forum 843118). No battery complaints were found.

**What Apple says.**

- Custom keyboards "have no access to the device microphone", and Full Access (`RequestsOpenAccess`) gives a "shared container with the keyboard's containing app" (verified: [Custom Keyboard guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html)). The guide gives no memory limit.
- App Review guideline 4.4.1: keyboards must not "Launch other apps besides Settings" and must stay functional without Full Access. 2.5.4 limits background modes to their intended purposes. 2.5.14 requires consent and a clear indication when recording (verified: [guidelines](https://developer.apple.com/app-store/review/guidelines/)).
- A developer asked Apple whether opening the containing app for dictation complies with 4.4.1; no reply was on the page (verified, forum 843118). An App Review contact is said to have allowed it in a barcode case (snippet, forum 812091). An Apple engineer is said to confirm there is no API to bring the host app back (snippet, forum 826851).
- The pattern is tolerated in practice: several such apps are in the App Store (inferred). No documented approval or rejection was found.
- Apple announced systemwide dictation in its own keyboard for iOS 27; whether other keyboards get access is unclear (snippet: TechCrunch, 2026-06-08).
- Keyboard extension memory limits are not published. Figures of 30 MB (2015) and 48 MB (React Native docs) are snippets; nothing supports 60 to 70 MB. Every number is anecdotal.

### What NepType does differently

Wispr Flow sends sound to its servers. NepType must recognise speech on the device with the model and voice library from `voice-typing-core`, and must send no sound or text anywhere. That decides where the model runs (see Decisions) and rules out Design B for now.

### What the repository has

- `NepTypeKeyboard/Info.plist` sets `RequestsOpenAccess` to true. Full Access is optional today: it gives haptics, usage days and the paste chip. `landing-page/legal-pages.mjs` says the keyboard "does not require Full Access".
- App and keyboard share the App Group `group.$(NEPTYPE_APP_BUNDLE_IDENTIFIER)`. `UpdateNotice.swift` and `KeyTaps.swift` are compiled into both targets and read App Group defaults; iOS lets the keyboard write there only with Full Access. `ReportMailbox.swift` passes word reports from keyboard to app through a shared keychain group.
- `openSettingsApp` in `KeyboardViewController.swift` already finds `UIApplication` up the responder chain and calls `open`. Its comment says a keyboard may open Settings and no other app.
- `literalField` is true for secure, password, one-time-code, URL, email and number fields and for the app's own Roman input box.
- The bottom row is: 123, globe on older iPhones, emoji, Space, Return.
- The keyboard's measured peak is 51 MB in a simulator test host; device memory is unmeasured (`platforms/ios/README.md`).
- The engine is a static library in the extension. The dictionary is in the app bundle and the extension maps it from there.
- CI builds the app for the generic iOS Simulator, which includes x86_64. Core's voice library is real for `ios-arm64` and `ios-sim-arm64` only.
- The app has no URL scheme, no `NSMicrophoneUsageDescription` and no background modes.

### What `voice-typing-core` gives and requires

This change builds on the "Platform contract" in `openspec/changes/archive/2026-12-25-voice-typing-core/design.md` (merged; its specs are `openspec/specs/voice-*`), its Decisions 11, 12 and 13 and "Decided by the maintainer", and defines nothing core owns. The parts that shape the iOS design:

- One library `neptype_voice` with `shared/include/neptype_voice.h`; real for iOS arm64 device and simulator, a stub for the x86_64 simulator (`neptype_voice_supported()` is 0, so no voice typing there for now).
- **The runtime library call does not concern iOS.** `neptype_voice_set_runtime_library` and error `-8` are for macOS x86_64, Windows and Linux, where the speech runtime is a separate shared library. On iOS the runtime is linked into `neptype_voice`; the call "does nothing and returns 0", so the app does not make it and packages no runtime library.
- The model is a replaceable part. The app packages the staged model file under the neutral name `voice-model.bin`. Nothing in this change's code or spec names the model, its size or its hash; `neptype_voice_model_id()` gives its identifier for bug reports and analytics.
- A session takes mono PCM at 16000, 44100 or 48000 Hz and resamples itself. `feed` returns a state: waiting, speech, end of speech (2.0 s pause), or length limit (120 s per phrase).
- `finish` returns a status (`ok`, `no_speech`, `limit`, `cancelled`, `error`), a `code` (0, or the error code when the status is `error`) and the **raw** transcript. `neptype_voice_last_error_code()` gives the code when a call returns NULL. `partial` gives text for display only. `cancel` may be called from another thread while `finish` waits.
- The text to insert comes from the typing engine (ABI 5): `neptype_engine_voice_text(engine, raw, before, after, mode, flags)`. `flags` carries platform settings: bit 0 (value 1) "English words in English" and bit 1 (value 2) "Numbers as digits", both on by default, whose rules belong to `voice-text-normalization` (merged, in `engine/src/voice_words.rs`); bit 2 (value 4), the platform's effective Nepali digits setting, which writes digits as ०–९ in All Nepali mode; and bit 3 (value 8), the platform's "Space before ।" setting. When the result has candidate 0 (the unchanged transcript), the platform offers it as a one-tap restore. The Swift binding for the call exists since the Mac version: `VoiceText.convert` in `Sources/NepaliCore/VoiceText.swift`. The Mac version also left platform-neutral code in `Sources/VoiceDictation` (`VoiceSession`, `VoiceFeed`, `VoiceLibrary`) that the app can use.
- The composer actions `voice` and `voiceRestore` are for typing pads. This change puts no voice typing in the app's own typing pad, so it does not use them.
- **Continuous dictation**: a dictation is the time the microphone is on. On end of speech the platform finishes, inserts that phrase as its own edit and undo step, and starts a new session with the microphone still open; sessions are strictly one after another, and audio captured in between is queued and fed to the new session.
- **The microphone always turns itself off**: on a second tap or cancel; when a session has had 8 s of audio with no speech; when a session finishes as `no_speech`, `limit` or `error` (a `limit` phrase is inserted first, and listening does not continue); when the field or app changes; and 5 minutes after the dictation started (accepted by the maintainer "for now"). A platform that cannot reopen the microphone by itself may instead stop *listening* and keep the device's microphone open inside a voice session the person started, which must be visible, can be ended by the person, and closes after an `error`, at the 5-minute cap, on lock and after a set time without a dictation. iOS uses this rule.
- **Cancel** puts the document back to where it was when the current session started. Phrases inserted by earlier sessions of the dictation stay.
- **The model is bundled with the app**; there is no separate download (decided by the maintainer).
- **One practice screen** (core's Decision 13 and `voice-practice` spec): one skippable screen in the first-run guide where the person can try voice typing, opened again from the app's settings, where the on/off switch is. Core fixes its states and wording.
- **The mic key rule** is a core requirement: shown only when the library is supported, the model file is present and voice typing is switched on; never in a secure or literal field or a field the platform cannot classify as ordinary text; hidden until the app restarts after a load failure; not in English mode, where the system's own dictation may be offered if the platform can hand over to it.
- **Beta**: wherever voice typing is introduced, described or switched on it is called "Beta" ("बिटा"). The strings are in `shared/voice/strings.json`.
- **Analytics**: at most one content-free `voice_dictation` event per dictation (one microphone-on period), with only the fields and values of Decision 12, which core publishes as `shared/voice/analytics-schema.json`, under the consent the platform already has.
- **Privacy policy**: voice typing ships on all platforms together. The Mac change carries the voice typing section and the Android change the analytics sentences (core's Decision 9 has the draft). This change adds the iOS statements and rewords the sentences that iOS makes untrue.
- Other rules: nothing reaches the document before `finish`; one edit that replaces a selection; a composed word is settled before the dictation starts; a stale result is re-read, or kept in memory for a few minutes behind a control the person presses, or dropped; **audio and transcripts are never written to a file, log, crash report, clipboard or analytics**, except that a result which could not be inserted may stay visible in the platform's own UI until the person closes it, with a Copy control they press; no network permission is added.
- Budgets: 100 MB of extra memory during a session, 4 s to load, final text within 1.5 s for 15 s of speech, each measured on a real reference device. A simulator run shows that a feature works and never counts as a speed or memory measurement. A platform with no measured device may ship as Beta if its release notes say so.

Where iOS differs from the contract as written, it is listed under "Where iOS departs from the contract", not worked around.

## Goals / Non-Goals

**Goals:**

- The same flow as Wispr Flow's session design, as it works on current iOS: open the app once, swipe back, then dictate in the keyboard until the session ends.
- Speech is recognised on the device, in the app. No sound is stored or sent.
- Typing works exactly as today for people who never use voice, with or without Full Access.
- The keyboard never inserts text the person cannot see coming, and never loses what they dictated or typed.
- The risky platform behavior is proved on a real iPhone before a public release, and the code that depends on it is easy to change.

**Non-Goals:**

- Recording inside the keyboard (Design B). See Decisions.
- Returning to the previous app automatically. It needs a non-public API and stopped working in iOS 26.4.
- Showing words in the text field while the person is still speaking.
- A Control Center control, Action Button, Shortcut or widget that starts a session.
- Voice typing in the app's own typing pad, in secure or other literal fields, or on the lock screen.
- Punctuation by voice, voice commands, other languages.

## Decisions

### Follow Wispr's session design, not its in-keyboard recording

Design B is what Wispr does today, but it cannot be copied here yet:

- It rests on an undocumented behavior of web views in keyboards that Apple could close in any release, as it closed automatic return in 26.4.
- The model cannot run in the keyboard (next decision), so the sound would still have to reach the app, and the app would still have to be running. The app switch would remain.
- The only way around that, running the model inside the web view's process, needs a WebAssembly build of the voice runtime that does not exist.

Design A is still in Wispr's product as the fallback and uses documented pieces except for opening the app from the keyboard. Alternative, waiting for Apple to open iOS 27 dictation to other keyboards: rejected, nothing says it will happen.

### The model runs in the app

The keyboard extension cannot record, so sound always starts in the app. Recognising in the extension would add core's 100 MB budget (unmeasured on iOS) to a process that already peaks at 51 MB and whose limit is unpublished and reported as low as 48 MB. The app has no such limit while it holds a background audio session. So `neptype_voice` and the model file, packaged as `voice-model.bin`, are in the app target only. The extension keeps the typing engine it already links, which is where core's `neptype_engine_voice_text` runs, so the extension's memory does not grow beyond a key, a panel and a few strings.

The model is loaded when a session or a practice starts, off the main thread, and `neptype_voice_unload` is called when the session ends or the practice page is left. Core does not promise that memory falls after unload; once the session's audio stops iOS may suspend the app, and the experiment measures what remains.

Because the extension does not link `neptype_voice`, it cannot call `neptype_voice_supported()`. It offers the key when it is built for arm64, `voice-model.bin` is present in the containing app's bundle, which it can read as it reads the dictionary, and the app's switch is on ("The voice typing switch"). The app makes the real check when the session starts.

Core hides the key "until the app restarts" after a load failure. On iOS the process that loads is the app, not the keyboard, so: when load fails, the app sets a flag with no content (`voiceLoadFailed`) in App Group defaults and clears it each time the app process starts. While the flag is set the keyboard shows no microphone key. The keyboard also remembers a failure reply until it appears again, and then follows the flag. A load that works clears the flag too. Without Full Access the keyboard can still read App Group defaults, only not write them ([Apple, open access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), read 2026-12-24; `UpdateNotice.swift` relies on it), so this flag and the switch work and a tap shows the Full Access panel.

### The practice page

Core's Decision 13 and its `voice-practice` spec fix the states and the wording. The maintainer approved the design on 2026-12-24 as an [iPhone mockup](https://claude.ai/artifact/8RCa5qZ4t1Gu7H6VQAAxfZ). This section says how iOS does it.

**Where it is.** Page 6 of 7 in the setup guide: turn on, practise typing, modes, choices, report, **voice**, privacy. The haptic feedback page stays the optional extra after the last page. The page is left out, and the guide has 6 pages as today, when `neptype_voice_supported()` is 0, `voice-model.bin` is missing, or voice typing is switched off. The number of pages is decided when the guide opens and does not change while it is open.

**The app records there itself.** The other choice in core is a text field in which NepType's own keyboard dictates. On iOS that would need Full Access, a message port, and an app opening itself, all before the person has seen that voice typing works. The app already holds the model and the voice library, so on this page it records, recognises and shows the text alone:

- It needs the app's microphone permission and nothing else. Full Access belongs to the keyboard extension and has no part in the app's own microphone.
- It uses no message port, hand-off stamp, background audio or Live Activity, and starts no voice session.
- The text is made with the engine call the keyboard uses, in Nepali + EN mode, with no text before or after and the flags 3 (both word rules on). The keyboard's own word settings are in the extension's storage, which the app cannot read, so practice always uses the defaults.

**States on the page.** Title and body stay at the top and do not move between states.

| State | What the person sees | Controls |
| --- | --- | --- |
| start | "Try voice typing", "Tap the microphone and speak." with Beta; "Say this" and "म आज office जान्छु"; a round microphone button, "Tap to speak"; an empty box, "Your words appear here"; "Your voice never leaves your phone" | Microphone, Not now |
| getting ready | The same, a spinner in the button, "Getting ready…" | Not now |
| listening | The button is a Stop button with a halo; level bars take the place of the box; "Listening. Tap to stop." | Stop, Not now |
| writing | A spinner in the button, "Writing your words…" | Not now |
| success | "It works", "You just typed with your voice."; the recognised text in the box; the "Use it in any app" card | Try again, Open Settings (when needed), Next, or Done when opened from the settings |
| nothing heard | As start, with the card "We didn’t hear anything", "Hold the phone a little closer and speak normally."; "Tap to try again" under the button | Microphone, Not now |
| microphone off | Sentence, and the card "Microphone is off", "To use voice typing, turn on Microphone for NepType in Settings." in place of the button and box | Open Settings, Not now |
| unavailable | The card "Voice typing isn’t available right now", "You can go on. Typing works as usual." in place of the button and box | Not now |
| failed | As start, with the card "That didn’t work", or the title and tip of a known cause (below); "Tap to try again" | Microphone, Not now |

The arrows in the header also go back and on in every state. Every state but success keeps the title, Beta and the sentence, and every state before success keeps the line that the voice stays on the device.

**Causes in the failed state.** iOS uses three of core's cause texts. The others cannot happen here: an iPhone or iPad always has its built-in microphone, and practice does not use the keyboard.

| Cause on iOS | Core's text |
| --- | --- |
| The audio session cannot be activated because a call or another app holds the microphone | `mic_busy_title`, `mic_busy_tip` |
| iOS's audio service was lost or the input cannot start for another reason | `no_sound_title`, `no_sound_tip` |
| iOS sends a memory warning during a try with the model loaded; the try is cancelled and the model unloaded | `low_memory_title`, `low_memory_tip` |
| Anything else, an `error` from the library, no text after 20 s, or a dictation already running | `failed_title` alone |

Which error iOS gives in the first two cases is unverified; an error the app does not recognise counts as anything else. A load that fails, for whatever reason, is still unavailable, as core says.

**Wording.** The texts are core's, with its curly apostrophes, and core's shared-text check runs over them. iOS fills in only these parts:

| Part | On iOS |
| --- | --- |
| `{device}` | "phone", as in the approved mockup and in the app's other texts; "iPad" on an iPad |
| `{press}` | "Tap" |
| `{settings}` | "Settings" |
| `{mic_app}` | "NepType", the app's name in iOS's microphone list |
| `{mic_path}` | "Settings" |
| `{trigger}` on success | "Tap the microphone on the NepType keyboard.", and, until Full Access has been seen, "It needs Allow Full Access, which you turn on in Settings." |
| `{trigger}` in the settings card | "Tap the microphone on the NepType keyboard and speak." |

The iPhone app has no Nepali interface: its texts are English, with Nepali only in examples and a few words, such as the thanks in the report form. So the page and the card are in English, except for the sentence to say, and core's Nepali drafts are not shown on iOS. A Nepali interface would be a change of its own.

The mockup drawn at iPhone SE size (375 by 667 points) fits without scrolling at the default text size, in listening, nothing heard and success, the fullest state. This was a drawing in a browser, not the app.

**One try, step by step.**

1. Opening the page reads the permission without asking. If the microphone is already refused, the page opens in microphone off. If the model failed to load earlier in this process, it opens in unavailable.
2. A tap on the microphone asks for permission if it was never asked. Refused leads to microphone off.
3. The model loads off the main thread, if it is not loaded. The page shows getting ready, for up to core's 4 s. The microphone opens after the load, and listening shows when the first sound has reached the voice library, so the page never says it listens when it does not. If the load has not finished after 20 s, the page shows unavailable; a load failure does the same and sets the mark that hides the microphone key until the app restarts.
4. The try is one phrase. It ends on Stop, 2.0 s after speech, at the 120 s limit, or after 8 s without speech. The microphone closes at that moment, and iOS's orange dot goes away.
5. Text gives success; the text is what the engine returned, never compared with the sentence. `no_speech`, 8 s of silence or an empty result gives nothing heard. An `error`, or no text 20 s after the sound ended, gives failed. While a recognition that ran over is still running, another try gives failed at once.
6. Try again goes to the start state and the old text is dropped. The model stays loaded until the page is left, so only the first try waits.

**Leaving.** Not now, Next, both arrows, closing the guide, going to the Home Screen or another app, and locking the phone stop a try at once: the microphone closes, the core session is cancelled, the text is dropped and the model is unloaded when the running call has returned. After the background, a call, Siri or an audio device change during a try, the page is in the start state. A shown result stays while the app runs, also after a trip to Settings, and is never saved.

**Voice session on at the same time.** Core allows one session per process. If a voice session is on, practice uses its loaded model and leaves the session on, and the keyboard's `start` is answered "busy" during a try. If a dictation is running, which only an iPad with two apps side by side can do, a tap on the practice microphone gives failed.

**Full Access on the success page.** Only the keyboard can see whether Full Access is on; it leaves a note that `KeyTapSettings.access` reads. When the note says on, the card has only "Tap the microphone on the NepType keyboard." and the page has no Open Settings; Next becomes the main button. Otherwise the card adds "It needs Allow Full Access, which you turn on in Settings." and Open Settings is the main button. On this page of the guide the note is normally fresh, because the person has just typed with the keyboard on page 2. It can be behind after a trip to Settings, until the keyboard is used again; then the line shows although it is no longer needed, never the other way round.

Open Settings here records the trip with the existing `askedForAccess`. The guide's rule that Full Access is not asked for twice then leaves out the haptic feedback page. `iphone-haptics-setup` is not changed.

**The picture of the key** shows the real bottom row, not the row in the mockup, which has no emoji key: 123, emoji, microphone, Space, Return, or on an iPhone with a home button 123, globe, microphone, emoji, Space, Return. It must follow the place the maintainer chooses (Open Question 2).

**When iOS ends the app in Settings.** iOS ends the app when Allow Full Access changes (known in this repository) and probably when the microphone permission changes (unverified). With today's rule the guide would come back on the modes page, or not at all. So a trip from the voice page is saved with its reason, and the next start opens:

| Trip for | The guide opens on |
| --- | --- |
| Full Access, from the guide | The privacy page, the one after the voice page. The result is gone and the person has done the exercise |
| Microphone, from the guide | The voice page, in the start state |
| Microphone, from "Practice voice typing", within 10 minutes | The practice page on its own |
| Full Access, from "Practice voice typing" | Nothing opens by itself |

This holds whether or not the keyboard can be found on. The saved trip is used once and is deleted when the app comes back still running. It holds a reason and a time, no text. It counts no "keyboard seen" event, because the keyboard was on before. This changes `ios-keyboard-setup`, which has a delta in this change. The page's place in the layout rules of `setup-guide` is edited by the Android change for both apps, because the Android change is merged first; if iOS lands first, it takes that edit over.

**From the settings.** "Practice voice typing" opens the same page alone, over the settings sheet, without page marks. "Done" takes the place of "Next". Leaving it goes back to the settings and does not touch the guide.

**Not counted.** Practice sends no `voice_dictation` event and does not count as having dictated for the English mode hint.

### What is shared with the Mac version

The Mac's voice code is in `Sources/VoiceDictation`. iOS compiles the parts that fit from there, by path, the way it already takes `Sources/NepaliCore`. Mac behavior does not change and its tests keep passing.

| Mac file | On iOS | Why |
| --- | --- | --- |
| `VoiceLibrary.swift`: the protocol for the voice library, the result, one session closed only after its last call | Shared, app target | Core's calling rules are the same on both. The trial build uses it |
| `VoiceAudio.swift`: buffers to mono, rate conversion, and `VoiceFeed`, which feeds one session under a lock, holds sound between two phrases, counts 8 s without speech and cancels while `finish` waits | Shared, app target | The same rules as "Continuous dictation" and "Audio" below. The trial build uses it. The microphone protocols in it have their own iOS implementation |
| `VoicePreferences.swift`: `VoiceSettings`, the two word choices and the engine's flag bits | Shared, keyboard target | The same two choices, defaults and bits. `VoiceSwitch` in the same file is not used: on iOS the switch is in App Group defaults and its default is a build setting |
| `VoiceFakes.swift`: the fake library, clock, microphone and permission | Shared in the iOS tests, after a move | It does not compile without the Mac's controller today. The clock protocols (`VoiceSchedule`, `VoiceTimer`) move from `VoiceTyping.swift` to a file of their own, and `FakeDisplay` and `FakeSecureInput` to a Mac-only one. Declarations only move; no code changes |
| `VoiceTyping.swift`: the dictation controller | Not shared | It inserts each phrase at once and knows the answer; iOS hands phrases to another process and waits for `ack`. It opens and closes the microphone with each dictation; iOS keeps it open for the voice session, ends on lock and calls, and holds text for a gone field. It also holds typed keys, watches secure input and offers Tab. Only the chain of sessions, about 120 of its 517 lines, is common, and taking that out would rewrite the part of the Mac version that must not change |
| `VoicePractice.swift`, `VoicePracticeScreen.swift` | Not shared | They carry messages between the Mac's app and its input method, choose the keyboard and check who clicked. On iOS the app records by itself. The texts have the same source, `shared/voice/strings.json`, and core's check compares both platforms with it |
| `VoiceWording.swift` | Not shared | Option-V, Esc, the input menu and macOS System Settings |
| `HeldKeys.swift`, `VoiceSymbols.swift` | Not shared | AppKit: key events and drawing in the Mac's panel |
| `SpeechLibrary.swift` in `Sources/NepTypeInput`: the calls into core's C library | Not shared | About ten one-line calls; the rest is the Mac bundle and the Intel runtime |

iOS writes its own session controller on top of the shared feed and session types. Its waits stay as decided here: 20 s for text, where the Mac has 15 s. A fix in a shared file reaches both platforms, so a change to one runs the Mac's tests and the iOS tests.

### The voice typing switch

The app's "Settings and help" sheet gets a card under the keyboard's status, from the approved mockup: "Voice typing" with Beta and the on/off switch, "Tap the microphone on the NepType keyboard and speak.", and "Practice voice typing". The card is absent where voice typing cannot run.

This is the only switch. An earlier version of this design had it in the keyboard's settings; two switches could disagree. The app writes the choice to App Group defaults, which the keyboard can read without Full Access. If nothing was chosen, a build setting that is the same in both targets decides: on unless the build says otherwise, and so on in every public release (maintainer's decision 20); the first TestFlight build is made with it off (still open, see Open Questions). In the first TestFlight build testers therefore see the card with the switch off, and no voice page in setup. Off hides the microphone key, "Practice voice typing", "Start voice typing" and the voice group in the keyboard's settings, and ends a voice session. `neptype://voice` then opens the app and nothing else, and a hand-off stamp is deleted unused. If a dictation is running at that moment, which needs an iPad with NepType beside another app, it ends like End: the phrase being spoken is finished and inserted if the keyboard is still shown, and `ended_by` is `person`.

**One row was added after the first mockup: "Start voice typing"**, under the practice row while the switch is on. When iOS refuses to open the app from the keyboard, the keyboard tells the person to tap it, and it is the only way to reach the session length without the microphone key. The maintainer approved the row on 2026-12-24, and the mockup now shows it.

### The voice session

A session is the time during which the app holds an active audio session and a running microphone tap.

- The app declares `UIBackgroundModes` `audio`. iOS does not let a background app start recording, so the microphone tap stays running for the whole session and the app throws each buffer away unless a dictation is in progress. This is why the orange dot stays on, as in Wispr Flow. No sound is kept in memory between dictations.
- It starts only in the foreground, from a tap in the keyboard that opened the app, or from a button in the app.
- It ends: after the chosen time with no dictation, whether the app is in front or not (1 hour by default; 5 or 15 minutes can be chosen in the app), and always after 5 minutes on a device without a passcode; after a voice library `error`, or a recognition that takes longer than 20 s; when a dictation reaches the 5-minute cap; when the person ends it in the app, the keyboard or the Live Activity; when the device locks; on an audio interruption; when the audio route changes; on memory pressure, but only when no dictation is in progress (during one the app keeps going and lets iOS decide); or when iOS stops the app, which is also what iOS does when the person withdraws microphone permission in Settings. "Never" and "Immediately" from Wispr's list are left out: the first keeps a microphone open all day, the second is what the keyboard's End control does.
- Ending on lock is stricter than Wispr (whose lock behavior is unknown). A locked phone with a live microphone is not something a privacy-first keyboard should do. With the 1-hour default this matters more: a phone that locks itself after a short time without touches ends the session then, so the full hour is reached only while the phone stays in use or its Auto-Lock is long or off. The app learns of a lock from iOS's data protection notice, which comes only where a passcode is set; there is no public notice without one. So that a missed lock does not leave the microphone on for an hour in a pocket, a session there ends after 5 minutes without dictation, whatever was chosen (decision 23). The app asks `LAContext.canEvaluatePolicy(.deviceOwnerAuthentication)`, which prompts for nothing, when a session starts and once a minute while it is on. The voice screen then says so in place of the choice.
- The default is longer than Wispr's 5 minutes. The maintainer chose it so that people return to NepType less often. The cost is the orange dot, the battery and up to 100 MB of memory for longer. If iOS runs short of memory it can close other apps in the background, or the session ends.
- It stays open after a normal stop (Done, Cancel), 8 s of silence, a `no_speech` result, the `limit` of one phrase, and a change of field or app. These stop listening only, so the next dictation needs no app switch. The maintainer decided which endings close the session; a change of field or app was not named and is treated as a normal stop, because core's list of what closes a session does not include it.
- Ending on an interruption is simpler than resuming, and whether a background app can resume recording after a call is unverified. The experiment records what iOS allows; resuming can be added later.

### Opening the app and coming back

The keyboard opens `neptype://voice` with the same responder-chain `UIApplication.open` that `openSettingsApp` uses. Whether iOS 17 to 27 allow this for a custom scheme from a keyboard with Full Access is unverified here and is the first thing the experiment proves. Guideline 4.4.1 forbids it as written; see Risks.

The app does not try to return. It shows the listening screen: "NepType is listening", then one instruction, "Swipe right along the bottom edge to go back to your app", and a picture of the gesture. iPhones with a home button have no such gesture, so there it says "Tap the link at the top left to go back to your app", with a picture of the link that iOS puts in the status bar (decision 24). If the open fails, the keyboard says "Open the NepType app and tap Start voice typing".

The URL carries nothing but the fixed path, and any app or web link can open it. So the app does not start a session because of the URL alone. Just before opening it, the keyboard writes a hand-off stamp, a time and nothing else, to App Group defaults. The app starts the session by itself only if it finds a stamp under 30 seconds old, and deletes the stamp; otherwise it shows the voice screen with a Start button. The keyboard deletes the stamp itself when the open fails and on Cancel. The stamp holds no text, so core's no-file rule is not touched.

### How the keyboard and the app talk

Core forbids writing a transcript to any file, and App Group defaults and containers are files. So text and commands cross between the two processes **in memory only**, and no text or sound of a dictation is stored. (The content-free analytics event does pass through the analytics library's own queue on disk, like every other app event.)

A new file `VoiceLink.swift`, compiled into both targets like `UpdateNotice.swift`, owns all of it.

- **The channel** is a message port (`CFMessagePort`) that the app opens while a session is on, and also around a start asked for by the keyboard ("A start that fails" below), named with the App Group identifier as its prefix, which is what lets two sandboxed processes of one group find each other. Processes outside the group cannot look the name up (inferred from the sandbox rule; unverified on iOS). The keyboard sends a request and gets a reply; the app never calls the keyboard.
- **Requests**, each carrying the dictation id the keyboard made: `start` (with the typing mode and the flags, as list values), `status`, `stop` (with why: the person, or the field or app changed; finish the phrase being spoken and stop listening), `cancel` (discard the phrase being spoken or recognised and stop listening), `take` (hand over the next finished phrase of this dictation, with its number), `ack` (the phrase with this number was inserted or discarded; the app forgets it only now, so a lost reply or a keyboard that dies loses nothing), `report` (content-free numbers for analytics, see below), `end` (end the session). A request for an id that is not the current one is refused, so a late Cancel cannot touch a newer dictation, and a cancelled phrase never yields text. The dictation id lives in the keyboard's memory, and iOS may restart the keyboard; so `status` also returns the id of the dictation whose phrases are held, and a new keyboard instance uses that id to take them.
- **Replies** carry: session on, phase (idle, listening, finishing, stopped), core's feed state, a level from 0 to 10, the partial text for display, how many finished phrases wait to be taken, why listening stopped, the id of a held dictation, the raw transcript of one phrase with its number and status (only in the reply to `take`), and a failure code (microphone refused, first-use steps not finished, model could not load, not supported, busy, or the voice library's own error code from `finish` or `neptype_voice_last_error_code()`) so the keyboard can tell a failure from "not ready yet".
- **A start that fails.** With the microphone refused there is never a session, so a port tied to the session could not tell the keyboard why. When a hand-off stamp opened the app, the app therefore opens the port first and then tries to start. If that fails, the microphone stays closed and the port stays open under a background task for as long as iOS lets the app run, at most 30 s, to answer `status` with the failure code. If the person comes back later, or iOS ended the app, nothing answers; the keyboard knows from its own note that it had asked, so it shows "Voice typing isn’t available right now" and the keys after 1 s. Both ways end in the same message, so no reason has to be stored; a stored mark was the alternative and is not needed. If the person came back before finishing the first-use steps, the keys return with no message and the next tap opens the app again. While the keyboard has not been hidden since the tap it goes on waiting, because the app may not be open yet.
- **Session on** is not trusted from any saved value. The keyboard asks; no port, or no reply within 1 second, means no session. A `start` is confirmed by its reply.
- **While its voice panel is up** the keyboard sends `status` five times a second, which is core's limit for reading partial text. These requests are also the keyboard's heartbeat: if the app gets none for 3 seconds during a dictation, the keyboard has been hidden or killed, and the app finishes the dictation and holds the text.
- **A hint**: the app posts one fixed Darwin notification when a session starts or ends, so a visible keyboard can ask again and redraw its key. It carries nothing, and a forged one only causes a harmless `status` request.
- **Held text**: finished phrases that the keyboard has not taken stay in the app's memory, in order, for at most 5 minutes, for one dictation at a time, and are gone if the app stops.
- **The keyboard's own note of a hand-off** (the time of the tap and the document identifier) is kept in the extension's own defaults, because iOS may stop the extension while the app is in front. It holds no text. It is used once: it is deleted when listening first starts by itself, when the keyboard decides on return that the field is another one, on Cancel, on any key press and after 3 minutes, so hiding and showing the keyboard later never starts listening untapped.

Whether a keyboard with Full Access can reach such a port on iOS 17 to 27 is unverified and is an experiment pass condition. If it cannot, there is no documented in-memory channel left. The maintainer has decided that a transcript is never saved to a file, not even a short-lived protected one, so the work then stops and the result is reported.

Alternatives: App Group defaults or a file (as another developer describes in forum 843118): rejected by core's no-file rule. Darwin notifications as commands: rejected, any app can post them. The keychain group as in `ReportMailbox`: rejected, it is storage. The clipboard: rejected, it would destroy what the person copied and core forbids it.

### The microphone key and the keyboard's states

The key has the SF Symbol `mic` and is labelled "Voice typing, Beta" for VoiceOver. The maintainer wants it where Apple's microphone is on the English keyboard. That was checked on 2026-12-24 in the simulator with iOS 27.3, on an iPhone SE (2nd generation) and an iPhone 17e, with Apple's keyboard and a throwaway test keyboard:

| Checked | iPhone SE (home button) | iPhone 17e (no home button) |
| --- | --- | --- |
| Apple's row with another keyboard added | 123, globe, microphone, Space, Return | 123, emoji, Space, Return |
| Apple's microphone | In the row, third key, straight below X, 98.5 to 129.5 points from the left at 375 points, as wide as a letter key | Not in the row: at the right of the strip below the keyboard, which also has the globe |
| Can another keyboard use that place? | Yes | No |

**The strip cannot be used.** The test keyboard's view and window ended where the strip begins (76 points above the bottom of the screen). A button it placed below that edge was not drawn, and taps there never reached it, while the same button inside worked. Apple says the same: a custom keyboard "can draw only within the primary view" ([Apple's archived guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html)).

**Home button: Apple's place.** The key is third, below X, as wide as a letter key. The emoji key, which Apple does not show there, comes after it. 123 and the globe become 40 points at 375 points, as on Apple's keyboard.

**No home button: two places were drawn.** The spec is written for B until the maintainer chooses.

| | A. Far right, above Apple's spot | B. Between emoji and Space |
| --- | --- | --- |
| Row | 123, emoji, Space, Return, microphone | 123, emoji, microphone, Space, Return |
| Distance from Apple's spot at 390 points | About 60 points, straight up | About 220 points to the left |
| Return | Same width, but 41 to 56 points further left than today and than on Apple's keyboard | Unchanged |
| A thumb that goes for Return from habit | Hits the microphone, which without a voice session opens the app | Hits Return |
| Same place as on a home-button iPhone | No | Yes, third key |
| Listening | Cancel, Done, microphone | Cancel, microphone, Done |

iPad was not checked. It keeps the place between emoji and Space.

B is recommended: Return is used far more often than voice typing, `KeyLayout` was made so that keys sit where Apple's do, and B is also the place Apple itself uses when its microphone is in the row.

**Widths in points**, worked out from the layout code, not measured in the app. A and B cost Space the same.

| Screen | Layout | Space today | Space with the key | Return | Microphone |
| --- | --- | --- | --- | --- | --- |
| 320, no home button | Roman | 145 | 103 | 74 | 35 |
| 320, no home button | Traditional | 103 | 64 | 74 | 35 |
| 390, no home button | Roman | 180 | 130 | 90 | 44 |
| 390, no home button | Traditional | 130 | 80 | 90 | 44 |
| 320, home button | Roman | 116 | 99 | 61 | 25 |
| 320, home button | Traditional | 74 | 67 | 61 | 25 |
| 375, home button | Roman | 139 | 118 | 72 | 31 |
| 375, home button | Traditional | 91 | 81 | 72 | 31 |

320 points is Display Zoom on the small iPhones. The earlier rule, no key under 36 points and Space at least 64, could not be met there with the globe key. The current layout code makes Return narrower (20% of the row instead of 24%) as soon as three keys stand before Space, which today only happens with the globe key. The microphone key must not trigger that: the test has to look for the globe, not count the keys.

**Listening** works in both places. With the globe in the row, Cancel is a ✕ in the place of 123, the globe stays, the microphone stays third and Done takes the rest.

**Two microphones.** On iPhones without a home button, iOS draws a row below any third-party keyboard with the globe and its own microphone; the repository's own screenshots of NepType show it. Without a change, the person would see NepType's microphone key and Apple's right below it, and Apple's does not write NepType's Nepali + EN. `UIInputViewController.hasDictationKey`, when true, puts the system dictation key "in a disabled state" ([Apple](https://developer.apple.com/documentation/uikit/uiinputviewcontroller/hasdictationkey)). So the keyboard sets it to true while its own key is shown and to false otherwise. In the simulator (iOS 27.3, iPhone 17e) iOS then removes its microphone, and it goes and comes back at once when the value changes while the keyboard is open. Setting the value only when the keyboard was created or its view loaded did not work: Apple's microphone stayed. So it is set again each time the keyboard appears, and at every change. This is checked once more on a real iPhone.

The key is not in the suggestion bar because the bar is replaced by words while typing, and a dictation key must stay in one place.

The key is absent, not disabled, when the field is not an ordinary text field (below), in English mode, when voice typing is switched off in the app, when the build is not arm64, when `voice-model.bin` is not in the app, and after a load failure until the app restarts. It is present without Full Access, where tapping it explains what is needed, as Wispr does.

**Which fields get the key.** An iOS keyboard can read the field's kind from `textDocumentProxy`: `isSecureTextEntry`, `keyboardType` and `textContentType`. So iOS meets core's rule directly, with a new voice-only test `voiceAllowed` beside `requiresLiteralInput`, which stays as it is so typing does not change. The key is shown only when all of these hold:

- it is not the typing practice field on page 2 of the setup guide, which core keeps free of the key so that setup has one voice page. The app marks that field with a content type of its own, as it does its Roman input box; only `voiceAllowed` looks at it, so the keyboard still converts there;
- `requiresLiteralInput` is false (not secure, password, new password, one-time code, URL, email, number pad, phone pad, decimal pad, ASCII number pad, or the app's own Roman input box);
- the host reported a keyboard type at all. `keyboardType` is optional, and a field that reports none cannot be classified, so it gets no key;
- the keyboard type is not numbers and punctuation;
- the content type is not email address, URL, user name, telephone number, any credit card content type (number, security code, expiry), a postal code, or a one-time code.

iOS replaces third-party keyboards with its own in secure fields, so the secure case is a second guard. Fields the host labels wrongly (a password box with no traits set) look ordinary; no keyboard can tell, and typing has the same limit today.

A tap leads to one of these, drawn as a panel over the keys like `SettingsPanel`:

| State | Shows | Leaves by |
| --- | --- | --- |
| Needs Full Access | "Voice typing (Beta) needs Full Access. Your voice and words stay on this device." Open Settings, Not now | Either button |
| Needs the app | "Opening NepType to turn on the microphone…", then "Swipe back here when NepType is listening.", or "Come back here when NepType is listening." on an iPhone with a home button. Cancel | A session is found; Cancel; 3 minutes after the tap |
| Listening | A level indicator, the words of the phrase being spoken when core gives any, Cancel (✕) and Done (✓); the microphone key stays in its place in the bottom row in its active color, with Cancel to its left and Done to its right (the globe stays where the row has one), and a tap on it is Done | Done, Cancel, 8 s with no speech, a phrase that ends as no speech, the 120 s phrase limit, 5 minutes of one dictation, the field or app changing, an error, the session ending |
| Message | One line: "Didn’t hear anything", "Voice typing stopped. Tap the microphone to start again", "Voice typing isn’t available right now" | Any tap, or 4 s |

Listening is continuous. Each time the person pauses, the phrase they spoke is inserted in the field above while the panel stays up and listening goes on, so text appears phrase by phrase. "Writing…" shows in the panel in place of the words while a phrase is being recognised. The words of the phrase being spoken are drawn only in the panel, never in the host's text. The letter keys are covered while the panel is up, as in Wispr, so dictation and typing cannot interleave. The globe key stays reachable.

When the keyboard comes back within 3 minutes of the hand-off tap, in the same field, and finds a session on, it starts listening at once without another tap, so the first use is: tap, swipe back, speak. Three minutes leaves room for the first-use screens. Later than that, or in another document, the keys are shown and the person taps the key. The document identifier does not survive the trip in Safari on the simulator. So "the same field" means the same identifier, or, for a keyboard that iOS kept running, a field with the same input traits and the same text before and after the cursor as at the tap. That text is kept in the keyboard's memory only, never with the note. If iOS restarted the keyboard and the identifier changed, nothing proves that the field is the same: the keys are shown and the person taps the microphone key once more. The keyboard that opened the app does not start listening before it has been hidden or the host app has been behind another app, because the app can be ready before the old keyboard has gone (dry run).

Another empty box with the same traits looks the same as the box where the key was tapped, because iOS gives a Safari field a new identifier after each trip. An empty box is the usual case, so the rule stays: listening then starts in that box, the person sees it, and Cancel ends it (Open Question 5).

**Waiting for the document identifier.** iOS can report no identifier for up to 0.8 s as the keyboard appears (dry run), and may report the field late. On return the keyboard therefore keeps the waiting panel ("Needs the app" above) and looks again for up to 1.5 s, both when the identifier is missing and when the field does not match. It decides as soon as the field matches. After 1.5 s it shows the keys and deletes its note. The keyboard reads the identifier in a way that does not crash when there is none.

Listening never starts while there is no identifier. A tap on the microphone key in that gap waits for it in the same way, and after 1.5 s the keys return. An identifier that goes missing during a dictation is not a change of field by itself, but no phrase is taken until it is back. If it comes back different, the document has changed. A phrase that still cannot be taken when listening has stopped is held like any other that could not be inserted.

### Continuous dictation

One dictation is the time from the tap on the microphone key until listening stops. Inside it the app runs core sessions strictly one after another, one per phrase:

- One serial queue in the app, the voice queue, starts, finishes and destroys the core sessions, one after another. `feed` is called by the shared `VoiceFeed` in two places: on the capture thread as a buffer arrives, and on the voice queue when a new session opens and is given the buffers that waited. Both hold the same lock, and a new buffer joins the waiting ones while any are left, so two `feed` calls never overlap and the sound stays in order. `feed` only copies, so capture never waits long. `partial` and `cancel` may come from other threads.
- When `feed` returns end of speech, the app calls `finish` there, queues the raw transcript as the next phrase, destroys the session and only then calls `session_start` again. Buffers that arrive meanwhile are kept in a small in-memory queue and fed to the new session first, so no speech is dropped.
- The keyboard, which is already asking for status five times a second, takes each finished phrase in order and inserts it as its own edit.
- Listening stops, as core requires, when:
  - the person taps Done or the microphone key: the phrase being spoken is finished and inserted. If the phrase before it is still in `finish`, the sound that waited until the tap becomes one last phrase, so nothing said before the tap is lost;
  - the person taps Cancel: the current session is cancelled with `cancel`, which core allows from another thread while `finish` waits, so the phrase being spoken or recognised is discarded. Phrases already inserted are not touched. A phrase whose text was ready but which the keyboard had not inserted yet (a gap of at most a fifth of a second) is discarded too, so that nothing appears in the document after the Cancel tap, which is what core's rule protects;
  - a session has been fed 8 s of audio with feed state 0 throughout (the app counts this);
  - a session finishes as `no_speech`: nothing is inserted for it;
  - a session reaches the 120 s limit (feed state 3): its text is inserted and listening does not continue;
  - a session finishes as `error`;
  - 5 minutes have passed since the dictation started (the app counts this): the phrase being spoken is finished and inserted, as for Done;
  - the field or app changes, or the voice session ends.
- What the keyboard shows then: "Didn’t hear anything" when listening stopped for silence or `no_speech` and no phrase was inserted in this dictation; "Voice typing stopped. Tap the microphone to start again" after the phrase limit or the 5 minutes; "Voice typing isn’t available right now" after an error; otherwise the keys without a message.

On iOS "the microphone turns off" means that listening stops, buffers are dropped at once and the keyboard's listening indicator goes away. The device's microphone stays open, with iOS's orange dot, inside the voice session, because a background app cannot reopen it; core's rule allows this. After an `error` and at the 5-minute cap the voice session ends too, so the microphone closes and the next dictation opens the app again.

### Inserting the text

Core's rules decide what is inserted; the keyboard carries them out with the engine it already links.

- Before listening starts, a word being composed is left as typed with `unmarkText`, which writes nothing: the keyboard's usual rule when something else takes over.
- The keyboard remembers the document identifier at the start of the dictation.
- **Asking the host for its real text.** In Safari, a tap on another box of the same page tells the keyboard nothing, and what `textDocumentProxy` reports stays that of the first box (dry run, below). A cursor move that cannot be carried out makes iOS read the field again: `adjustTextPosition(byCharacterOffset:)` with an offset far past the end. In Safari on the simulator the cursor stayed where it was at the start, in the middle and at the end of the text, and in a native search field too, and the text of the box that really has the cursor was reported within 0.35 s. A move of one character and back also works but can leave the cursor one place off, so it is not used. The keyboard does this when listening starts, after each inserted phrase, and before each phrase is taken; it waits up to 0.35 s for the answer, and compares the text around the cursor before and after with what it last knew. If they do not agree, it asks again for up to 1.5 s, because a busy web page answers late with its text from before the insertion (seen once in Safari on the simulator, where it stopped a correct dictation). If they still do not agree, listening stops as for a change of field and nothing more is inserted. The text is compared in memory only. This is in one place in the keyboard, since only a phone can show that every iOS version behaves the same. The move was never tried with selected text, and the first phrase must replace a selection. So the keyboard does not make the move while text is selected; the other checks below still apply. Once the phrase has replaced the selection, the move is made as usual.
- **What this cannot see.** Two boxes with the same text around the cursor look the same. In practice that is two empty boxes on one page, when the person taps the second before the first phrase is in. That phrase then goes into the box that has the cursor. None of the ways tried on the simulator tells two empty boxes apart, so this case is open for the maintainer (Open Question 5). While text is selected, a tap on another box that iOS does not report is not noticed either, because the move is not made then. A tap on another box in the same moment a phrase goes in, less than about half a second, is reported too late as well: that phrase goes into the box that was tapped (seen once in Safari on the simulator). Listening then stops, because the text around the cursor is not the earlier text with the phrase added. If either box was empty, the text agrees as far as it goes, so listening can go on in the box that was tapped, where the person sees it; a host may also report only the last sentence, so shorter text is no proof of another box.
- For each finished phrase with status `ok` or `limit`, the keyboard takes the raw transcript, reads the text before and after the cursor again, calls `neptype_engine_voice_text` with the current typing mode (0 Nepali + EN or 2 All Nepali; never 1, because the key is absent in English mode) and the flags, and inserts the result's output with one `insertText`. A selection is replaced, as core says; the keyboard keeps the replaced text in memory for Undo.
- It checks before taking a phrase, and inserts only if: the panel is still up, the document identifier is unchanged, the text around the cursor, read again as above, is what the keyboard last knew (without the move while text is selected), the field still passes `voiceAllowed` and its input traits are the ones the dictation started with, and, for every phrase after the first, the text before the cursor still agrees with the phrase inserted last. Different fields can share a document identifier and a host can move the cursor without telling the keyboard (`platforms/ios/README.md`), so the last check is what stops the next phrase landing in another input on the same page. When the host reports no text before the cursor at all, there is nothing to compare, and the phrase is inserted on the other checks alone; otherwise continuous dictation would never work in such a host. If a check fails, listening stops and the phrase is held.
- Each phrase is one undo step. When listening stops, the bar shows an Undo pill, drawn like `restoreChip`; each tap removes the latest phrase of that dictation that is still in place, newest first. Beside it, when the engine returned candidate 0 for the latest phrase, the bar offers that unchanged transcript; a tap replaces the phrase with it. This is the same place the keyboard offers the typed Roman word back. Undo deletes a phrase by its length and puts back a replaced selection, but only while the text before the cursor still matches: hosts often return only the last sentence before the cursor, so the check is that the available text and the inserted text agree over the shorter of the two, and that the agreeing part is the whole phrase or at least 8 characters. When the host reports no text there is nothing to check against and Undo does nothing. Any key press or cursor move removes both controls.
- If a phrase cannot be inserted (keyboard hidden, another document), nothing is written and the app holds it, with any later phrases of that dictation, in memory. Core allows such a result to be kept for a few minutes behind a control the person presses; iOS keeps it for 5, because dropping a minute of speech is losing the person's text. The idle bar offers "Insert dictation" in place of the paste chip the next time the keyboard shows in a field where the microphone key is shown. One tap takes the phrases and runs the same engine call for each in order, the first against the field's text and each later one with the output so far as its text before the cursor, so the engine makes the spacing between them; the joined output is inserted with one `insertText` and is one Undo step, with no unchanged-transcript choice. ✕ on the chip, the 5 minutes, or the app stopping removes them.

### Voice settings in the keyboard

The keyboard's settings panel gets a "Voice typing (Beta)" group, only while the microphone key can be offered (arm64, model present, switched on, no load failure): a line that says voice typing is turned on and off in the NepType app, "English words in English" (flag bit 0, value 1) and "Numbers as digits" (flag bit 1, value 2), both on by default, and "End voice typing" while a session is on. The keyboard's settings are in English, so `voice-text-normalization`'s Nepali labels are not shown on iOS yet. They are stored in the extension's own defaults like its other settings. This change only stores the two switches and passes the bits; what they do is `voice-text-normalization`.

Flag bit 2 (value 4) has no new switch. The keyboard passes the value of its existing rule `nepaliDigits(language)`: set in All Nepali mode when the "Nepali digits (१२३)" switch is on (its default there), clear otherwise. Flag bit 3 (value 8) puts a no-break space before the purnabiram in dictated text; the keyboard passes the value of its existing "Space before ।" setting. So the flags are 0 to 15, and digits in dictated text follow the same choice as the digit keys. With the Traditional layout the "Nepali digits" switch is hidden and the digit keys always type ०–९, so there the bit is set whenever the mode is All Nepali, whatever the hidden switch was left at. The mode passed is still the saved typing language, and in Nepali + EN the engine keeps 0–9 as core says, also for the Traditional layout.

### English mode and the system's dictation

In English mode there is no NepType microphone key. iOS gives a keyboard extension no way to start the system's dictation or to switch to Apple's keyboard with dictation on (no API was found; unverified on a device), so NepType cannot start it for the person. On iPhones without a home button, iOS's own microphone is right below NepType's keyboard and stays there in English mode (see "Two microphones"; that it works with NepType open is unverified). On other iPhones and on iPad, a person who wants English dictation switches to Apple's keyboard with the globe key, where the system's own microphone key is.

The keyboard says so once. The first time English mode is in use, in a field where the microphone key would otherwise be shown, after the person has dictated with NepType at least once, the idle suggestion bar shows "For English dictation, use the microphone below the keyboard" where iOS draws its own microphone there (the same phones where `needsInputModeSwitchKey` is false), and "For English dictation, use the microphone on Apple's keyboard" elsewhere, with ✕. It is a hint and not a button, names the feature as Apple's, and goes away on ✕, on any key press or when the keyboard is hidden. If the paste chip is due, the hint waits for the next time. That it was shown is kept in the extension's own defaults, so it never comes back. People who never use voice typing never see it.

### What happens to a dictation in progress when something else happens

| Event | Phrase being spoken | Listening | Session |
| --- | --- | --- | --- |
| Pause of 2.0 s after speech | Recognised and inserted | Continues | Continues |
| 120 s of one phrase | Recognised and inserted | Stops | Continues |
| 5 minutes since the dictation started | Recognised; inserted if the keyboard is still shown | Stops | Ends |
| Done, or a tap on the microphone key | Recognised and inserted | Stops | Continues |
| Cancel | Discarded, also while it is being recognised | Stops | Continues |
| End, or voice typing switched off in the app | Recognised; inserted if the keyboard is still shown, else kept briefly (below) | Stops | Ends |
| 8 s with no speech, or a phrase that ends as no speech | Nothing to insert | Stops | Continues |
| Core reports an error, or a recognition takes longer than 20 s | Lost; "Voice typing isn’t available right now" | Stops | Ends |
| Keyboard hidden, the host app left, another document, or the keyboard's requests stop for 3 s | Finished, recognised, held as "Insert dictation" | Stops | Continues |
| Field stops being an ordinary text field, or the mode becomes English | Discarded | Stops | Continues |
| Call, Siri, alarm, another app takes the microphone | Finished, recognised; inserted if the keyboard is still shown, else kept briefly (below) | Stops | Ends |
| Headphones connected or removed | Finished, recognised; inserted if the keyboard is still shown, else kept briefly | Stops | Ends |
| Device locks | Finished, recognised, kept briefly; lost if the keyboard does not return in time | Stops | Ends |
| App killed | Lost; the keyboard says voice typing stopped | Stops | Ends |

Phrases already inserted are never touched by any of these. Done inserts every phrase of the dictation that is not yet inserted, including one still being recognised; Cancel discards everything of the dictation that is not yet inserted. When a session ends during a dictation the app has no audio to keep it running, so it takes a background task (`beginBackgroundTask`), finishes the recognition, and keeps the port open with the text held for as long as iOS lets that task run (about 30 seconds; unverified, and the experiment records it). A keyboard that is still shown takes the text in that time and inserts it. When the time is up the app unloads the model, closes the port and is suspended, and text nobody took is **lost**: a suspended app cannot answer, and storing the text is what core forbids. So the 5 minutes of "Insert dictation" apply only while the voice session goes on (keyboard hidden, host app left, another document). After a lock, the words spoken just before it are normally lost, and the keyboard says "Voice typing stopped. Tap the microphone to start again". This is a loss of the person's words that only a stored hand-over could avoid, and the maintainer has decided against one. If recognition of a phrase has not completed 20 s after its audio ended, the keyboard sends `cancel`, shows "Voice typing isn’t available right now" and inserts nothing for it; the late text is discarded, not held, and the voice session ends as it does after an `error`. Phrases of the dictation that were ready before the failure are still taken and inserted. Core allows one session per process and a running recognition cannot be interrupted. After an ordinary Cancel the app still accepts `start` at once: it confirms listening, queues the audio in memory and starts the new core session when the cancelled call returns, so Cancel followed by a quick new dictation works. When a recognition has run past the 20 s, the app stops the microphone and ends the session at once, but keeps the port for as long as its background task runs and answers `start` with "busy"; the keyboard then shows the same message instead of opening the app. If the port is already gone the tap opens the app, and if the old recognition is still running there, the voice screen says "Voice typing isn’t available right now" and starts no session until it has returned.

### Audio

- Category `playAndRecord` with `mixWithOthers`, so music is not stopped, as in Wispr. The risk that speaker sound leaks into the text is accepted and measured in the experiment.
- The built-in microphone is always used, so Bluetooth headphones do not drop to call quality. Wispr makes this a setting; here it is fixed until someone asks.
- A tap on the input node gives mono buffers at the system's rate, passed to `neptype_voice_session_feed_f32` in chunks of 20 ms to 1 s; core resamples from 16000, 44100 or 48000 Hz. The app asks iOS for 48000 Hz, which iOS may refuse. At any other rate the shared `VoiceFeed` converts the buffers to 16000 Hz in memory with `AVAudioConverter` before feeding them, because core refuses the session otherwise. The system's voice processing is left at its default, as core requires.
- No buffer is written to disk, and none is kept after its dictation ends.

### Live Activity

While a session is on, the app shows a Live Activity: "NepType voice typing (Beta) is on" and an End button, in the Dynamic Island where there is one. On a phone without one, such as the iPhone SE, it is seen by pulling down Notification Center (unverified); locking the phone ends the session, so the Lock Screen does not show it for long. It answers guideline 2.5.14's "clear indication" and gives a way to end the session from anywhere. It needs a small widget extension target, which contains no engine, model or voice code. If the person has Live Activities turned off, the session still works; iOS's orange dot remains the indication.

Alternative, no Live Activity: rejected. The orange dot alone does not say which app is listening or how to stop it, and the lingering dot is Wispr's documented complaint.

### First use in the app

These steps come when the microphone key is first used, not in setup. The voice screen is where the URL lands and is also opened by "Start voice typing" in the app's settings. In order, it shows only what is still missing. Someone who practised has already allowed the microphone, so they see only the last two:

1. If the microphone was never asked for: what voice typing is, in two sentences, with "Your voice is turned into text on this device. No sound is saved or sent."
2. The iOS microphone prompt, after a Continue tap. If it was refused before: "Allow the microphone in Settings" with Open Settings.
3. If the keyboard has not been seen with Full Access: the existing haptics page's recording of the steps is reused with voice wording. `iphone-haptics-setup` is not changed.
4. Listening: "NepType is listening", the instruction for going back, the session length setting ("Turn off the microphone when not used for" 5 minutes, 15 minutes or 1 hour, with 1 hour selected at first; without a passcode, the sentence about the 5 minutes instead), and End.

`NSMicrophoneUsageDescription`: "NepType listens only while voice typing is on and turns your speech into text on this device. No sound is saved or sent."

### What changes about Full Access

Today: optional, for haptics, usage days and the paste chip. After this change: still optional for typing, and required for voice typing, because without it the keyboard cannot open or reach the app (the second is unverified and recorded in the experiment). The privacy policy sentence becomes, in both languages: typing does not require Full Access; voice typing does; with Full Access the keyboard still has no network code and sends nothing. A new check that the keyboard has no network or analytics code guards that.

### Privacy policy edit

The Mac change carries core's voice typing section and the Android change the analytics sentences. Both are merged before this change; all of it is public with the shared release. This change:

- **adds** the iOS statements: Full Access, practice in the app, the voice session and the device's microphone staying open during it, and held text;
- **rewords** the sentences of those changes that iOS makes untrue: "does not require Full Access", "the microphone is used only while voice typing is active", and that the keyboard "notes" the ranges;
- **checks** that the published analytics sentence lists everything the event holds and says that it shows about when someone dictated, and completes it if it does not.

**Core's draft checked against this design:**

| Core's draft | On iOS | Result |
| --- | --- | --- |
| The keyboard extension "sends nothing itself" | True: no network code, no analytics sender; it passes list values to the app | Keep |
| It "does not require Full Access" | Untrue for voice typing | Reword |
| "For typing, the keyboard notes only the date" | True (`KeyboardDays`) | Keep |
| "For voice typing, it also notes the ranges described below" | Misleading. "Notes" elsewhere on the page means saved on the device. The keyboard saves no range: the app works out speech length, word count and waiting time, and the keyboard hands it the mode, the word settings, the outcome and the share edited, in memory | Reword |
| "The app sends these with the random installation identifier" | True | Keep |
| "Nothing is noted about what you typed or said, or in which app" | True. The keyboard keeps a document identifier for up to 3 minutes during a hand-off, but it does not say which app it is and is never sent | Keep |
| "exact text lengths" are excluded | True | Keep |
| The new sentence about ranges | True but incomplete: the event also has how the dictation ended, an error code, the typing mode, which word settings were on, waiting and loading time, the model version and whether the original wording was restored | Extend |
| (not in the draft) | The policy does not yet say that voice typing needs the microphone, nor that text that could not be inserted is held in memory for at most 5 minutes | Add both |
| (not in the draft) | An app event carries the time it was sent, so unlike the usage dates, which are sent as midnight, a voice event shows about when someone dictated | Add a sentence |

**Wording for iOS** (draft; the maintainer approves the final text in the pull request):

| English | नेपाली |
| --- | --- |
| The keyboard extension works offline and sends nothing itself. Typing does not require Full Access. Voice typing on iPhone and iPad needs the microphone and Full Access. | किबोर्ड एक्सटेन्सन अफलाइन चल्छ र आफैँ केही पठाउँदैन। टाइप गर्न Full Access चाहिँदैन। iPhone र iPad मा बोलेर लेख्न भने माइक्रोफोन र Full Access दुवै चाहिन्छ। |
| For typing, the keyboard notes only the date. For voice typing on iPhone and iPad, the keyboard and the app work out the ranges described below on your device, and the keyboard hands its part to the app without saving it. The app sends these with the random installation identifier. | टाइप गर्दा किबोर्डले मिति मात्र टिप्छ। iPhone र iPad मा बोलेर लेख्दा तल बताइएका मोटामोटी दायरा किबोर्ड र एपले उपकरणमै निकाल्छन्, र किबोर्डले आफ्नो भाग कतै नराखी एपलाई दिन्छ। एपले ती अनियमित इन्स्टलेसन परिचायकसँग पठाउँछ। |
| For voice typing only, the app sends one event per dictation, with broad ranges such as "4 to 10 words" or "5 to 15 seconds of speech", whether the text was kept, edited or removed, roughly how much of it was changed, whether the original wording was restored, how the dictation ended and any error code, how long loading and writing took, and the typing mode, word settings and speech model version in use. The event shows about when you dictated. | बोलेर लेख्दा मात्र एपले हरेक पटकको एउटा घटना पठाउँछ। त्यसमा "४ देखि १० शब्द" वा "५ देखि १५ सेकेन्ड" जस्ता मोटामोटी दायरा, पाठ राखियो, सच्याइयो वा हटाइयो, लगभग कति बदलियो, सुरुको पाठ फर्काइयो कि फर्काइएन, बोलेर लेख्ने काम कसरी टुङ्गियो र त्रुटि भए त्यसको कोड, तयार हुन र लेख्न कति समय लाग्यो, र त्यतिबेलाको टाइप मोड, शब्दसम्बन्धी सेटिङ र बोली चिन्ने मोडेलको संस्करण हुन्छन्। बोलेर लेखेको समय पनि त्यसबाट मोटामोटी थाहा हुन्छ। |
| You can practise voice typing in the NepType app. The microphone is then open only for that one sentence, and its text is not saved or counted. | NepType एपमा बोलेर लेख्ने अभ्यास गर्न सकिन्छ। त्यतिबेला त्यही एउटा वाक्यका लागि मात्र माइक्रोफोन खुल्छ, र त्यसको पाठ न राखिन्छ न गनिन्छ। |
| On iPhone and iPad the microphone is open during a voice session, which you start. It ends when you turn it off, when you lock the phone, or by itself after 1 hour without dictation. You can choose 5 or 15 minutes instead. If the device has no passcode, locking it may not end the session, so the session then always ends after 5 minutes without dictation. Sound is turned into text only while you dictate, and the rest is dropped at once. | iPhone र iPad मा तपाईंले सुरु गरेको भ्वाइस सेसन चलुन्जेल माइक्रोफोन खुला रहन्छ। तपाईंले बन्द गर्दा, फोन लक गर्दा वा १ घण्टासम्म बोलेर नलेख्दा सेसन सकिन्छ। १ घण्टाको सट्टा ५ वा १५ मिनेट पनि छान्न सकिन्छ। उपकरणमा पासकोड छैन भने लक गर्दा सेसन नसकिन सक्छ, त्यसैले त्यस्तोमा ५ मिनेटसम्म बोलेर नलेख्दा सेसन सधैँ सकिन्छ। बोलेर लेख्दाको आवाज मात्र पाठमा बदलिन्छ, बाँकी आवाज तुरुन्तै हटाइन्छ। |
| On iPhone and iPad, if dictated text cannot be inserted, for example because you left the text field, the app keeps it in memory for at most 5 minutes so that you can insert it with a tap. It is never saved. | iPhone र iPad मा बोलेर लेखेको पाठ हाल्न मिलेन भने, जस्तै तपाईं लेख्ने ठाउँबाट बाहिर जानुभयो भने, एपले त्यसलाई बढीमा ५ मिनेट मेमोरीमा मात्र राख्छ, ताकि एक थिचाइमा हाल्न सकियोस्। त्यो कहिल्यै सेभ हुँदैन। |

The row about the voice session is needed because core's "the microphone is used only while voice typing is active" is not true on iOS as core means it. The published sentence is limited to the other devices and that row follows it.

### Privacy declarations

- `PrivacyInfo.xcprivacy` (both targets): no new collected data type for sound or text, which never leave the device, and two reasons next to the defaults reason already declared: elapsed time (`35F9.1`), which the voice session and the hand-off measure with the system's running clock, and file information (`C617.1`), which the voice library and the typing engine read for the files they open. A check compares each built program with its privacy file. The app's manifest already declares product interaction and performance data for analytics, which covers the new event.
- The Beta strings are copied from core's `shared/voice/strings.json` and the event is checked against core's `shared/voice/analytics-schema.json`; this change defines neither.
- App Store privacy answers: "Audio Data" stays not collected. The review notes explain the background audio mode, the hand-off and that recognition is on-device, with a demo video.
- No sound or text is logged, including in debug builds.
- Core's import check runs on the voice library that iOS links, device and simulator. It cannot run on the whole app, which sends analytics and so has network symbols by right. Core's no-files check runs in the app's Apple silicon simulator test with the real library and model: the app's and the App Group's folders are listed before a load, a phrase and an unload, and must be the same after. File tracing as on the Mac is not available there, so a file made and deleted in between would be missed; core's own run on the Mac covers that.
- The iOS keyboard has no automated check today that it contains no network code and nothing that sends analytics (only the Android and Windows builds have one). This change adds it. The keyboard does work out content-free list values for the app's event; the check and the privacy policy say so and do not claim the keyboard has no part in analytics.

### Analytics

Only the app sends analytics; the keyboard has no network code and sends nothing. The app sends one `voice_dictation` event per dictation (one listening period, from the tap on the microphone key until listening stops, however many phrases it inserted), only while "Share anonymous usage analytics" is on, with only the fields and values of core's `shared/voice/analytics-schema.json`. A voice session with several dictations sends one event for each.

| Field | Who knows it | How |
| --- | --- | --- |
| `platform`, `app_version`, `model_id`, `error_code`, `speech_seconds`, `first_use_load` | App | From the voice library; `model_id` is `neptype_voice_model_id()`, `error_code` is `finish`'s `code` or `neptype_voice_last_error_code()`. The model is loaded once per voice session, so `first_use_load` carries the load time on the first dictation of each voice session and "not a first use" on the others |
| `wait` | App | The slowest time from `finish` being called to its text being ready, as a list value |
| `mode`, `rules_enabled` | Keyboard | Sent with `start`: the mode, and which of flag bits 0 and 1 were set (none, loanwords, digits, both). Bit 2 is not part of it |
| `phrases`, `words` | App, from the keyboard's `ack` | Phrases the keyboard confirmed as inserted, and the words in their raw transcripts, as list values |
| `ended_by` | App | See below |
| `transcript_restored`, `outcome`, `edited_share` | Keyboard | Sent with `report`; `no`, `unknown` and `unknown` if no report arrives, and `none` for the last two when nothing was inserted |

No text crosses in `start`, `stop`, `ack` or `report`, only list values. The analytics switch is in the app's own settings. `KeyboardDays` keeps a copy in App Group defaults for the usage dates, but the app is the one that sends, so the app's own value decides and the reply to `start` says whether analytics is on. When it is off the keyboard sends no `report`, and the app counts nothing and keeps nothing for an event; `start` and `ack` still carry their values because dictation needs those requests.

`ended_by` uses core's list. `person`: Done, the microphone key, Cancel, End while dictating, or switching voice typing off in the app. `silence`: 8 s without speech. `no_speech`, `limit`, `error`: the session's status. `time_cap`: the 5 minutes. `field_change`: the field, document or app changed, the keyboard was hidden, or its requests stopped. `interrupted`: a call, Siri, an alarm, another app taking the microphone, an audio device connected or removed, or the device locking. A recognition stopped after 20 s is `error`, with the library's error code if it gave one and else `none`.

`outcome` and `edited_share` are measured by the keyboard over everything the dictation inserted, from listening stopping until the field changes, the next dictation starts or 60 s pass, plus what it saw while the dictation ran, as Decision 12 says. The keyboard can see its own Undo, its own Delete presses and the text the host reports before the cursor. It reports `undone`, `deleted`, `edited` or `kept` when those are enough to tell, and `unknown` for both fields when they are not: when the host reports no text, when the cursor left the range, when the keyboard was hidden, or when another keyboard was used. The app waits up to 70 s for the report. When the voice session is ending, it does not wait and sends the event at once with `unknown`. Because an `error` and the 5-minute cap now end the session, dictations that end that way always report `unknown` if they inserted anything.

Two points fall short of Decision 12 and are listed under departures: `outcome` is `unknown` more often than on a platform that can read the whole field, and an event is lost if iOS stops the app before it is sent.

The app already filters every event through a fixed list (`AppAnalytics.sanitized`), which drops events and fields it does not know. `voice_dictation` and its fields are added there, with values checked against core's schema. Sending it must not count as opening the app: today any event but two also sends `app_opened` on the first event of a new day (`ensureActiveDay`), and the voice event is sent while the app is in the background, so it is left out of that rule.

Practice sends no event.

What the privacy policy says about the event is under "Privacy policy edit".

### Builds without voice typing

`NEPTYPE_VOICE` decides whether a build has voice typing, as on the other platforms: `1`, the default, or `0`. It is a build setting of the project, so `xcodebuild … NEPTYPE_VOICE=0` and a value in a local `.xcconfig` both work. The app target's build phase that stages the voice library and the model reads it. With `0` it links the small stub in place of the library and packages no model and no voice notices, so the app says it is not supported and the keyboard finds no model: no key, no card, no practice page. The Live Activity extension and the code stay in the app, unused. Another value fails the build. With `1`, a build that contains arm64 fails when the model has not been fetched; the message names the command to run. The speech runtime needs no such step: `scripts/build-apple-voice.sh` fetches and verifies it, and the build fails if that fails. For the x86_64 simulator the library is the stub: a simulator build with both architectures packages the model, and one with x86_64 only does not. This is not the switch's default (`NEPTYPE_VOICE_DEFAULT`, on unless the build says otherwise), which only decides what a person sees who has not chosen.

**The stub for arm64.** Today `voice/build.rs` makes a stub only for targets that `voice/vendor/manifest.json` does not name, and it names iOS arm64. So the voice crate gets a build option: with the environment variable `NEPTYPE_VOICE_STUB=1`, `build.rs` makes the stub for any target and needs no runtime file. Without it nothing changes. `scripts/build-apple-voice.sh` uses the option when asked for the stub, fetches no runtime then, and builds and stages the stub in folders of its own, so it cannot be mixed up with the real library, also when one kind of build follows the other. The change to core's rule is in this change's `voice-runtime` delta.

`Info.plist` keeps the microphone text and the `audio` background mode in both kinds of build; a public release always has voice typing.

### Simulator and CI

Core's library is a stub on the x86_64 simulator, so the app links the same library everywhere and CI's generic simulator build keeps passing. That build has both architectures and so needs the model: CI's `apple` job, which fetches no voice files today, fetches the model first, builds the default, and also builds once with `NEPTYPE_VOICE=0`. The keyboard hides the key when not built for arm64. Simulator tests that need recognition run on Apple silicon with core's recorded-audio fixtures; tests of states, hand-off, insertion and the practice page use a fake `VoiceLink` or a fake voice library and need no model.

**Test devices.** The maintainer tests on a simulator of a low-end phone: the **iPhone SE (2nd generation)** on iOS 27.3, a small, low-end phone that the installed runtime still offers (it does not offer the iPhone XR). The iPhone 18 Pro Max is the large screen.

| The simulator can show | Only a real iPhone can show |
| --- | --- |
| Keyboard and app screens, insertion, Undo, Cancel, session states and messages, recognition from the Mac's microphone or from recorded audio, that nothing is stored | Speed, memory limits and battery; the microphone in the background; the orange dot; lock and call interruptions; whether an installed keyboard may open the app and reach the message port |

### Limits

There is no measured reference device yet. The simulator cannot be one: it runs on the Mac's processor and does not enforce a phone's memory limits. The maintainer's own iPhone, used for the device experiment, becomes the reference device; its model and iOS version are filled in under "Experiment results". Until then every limit is unverified. The measured values count for that model only: slower iPhones stay unmeasured, and the results say so.

| What | Limit | Source |
| --- | --- | --- |
| App memory during a session | No more than 100 MB above the app without a session, measured as core does, during a 30 s phrase | Core |
| Model load | 4 s | Core |
| Final text | Within 1.5 s of the end of a phrase of 15 s of speech | Core |
| Listening screen ready | Within 6 s of the app opening from the keyboard, which includes the load | iOS |
| Keyboard extension memory | No more than 3 MB above the same build with voice typing switched off, measured while listening | iOS: the extension gets a key, a panel and `VoiceLink` only |
| Battery, idle session | At most 2% of battery over 15 minutes and at most 8% over 1 hour, with the screen on in another app. The 8% is the same rate carried over to the 1-hour default and needs the maintainer's approval. The fall includes the screen and the other app, so an hour without a session is measured too | iOS |
| Start confirmation | 1 s | iOS |

A miss goes to the maintainer, who may change an iOS limit or the design; core's budgets change only in core.

### Beta label

Voice typing is called "Beta" ("बिटा" in Nepali text) everywhere it is introduced, described or switched on: the microphone key's VoiceOver label, the Full Access panel, the settings group in the keyboard, the card in the app's settings, every voice screen in the app beside or in its title (the practice page's "It works" excepted, as in core), the Live Activity, the privacy policy section, the App Store description and "What's New" text, and release notes. The wording comes from core's `shared/voice/strings.json`. Removing the label is a later change.

### Where iOS departs from the contract

1. **Which process calls what.** The app calls `neptype_voice`; the extension calls `neptype_engine_voice_text`, and so does the app for practice. The extension cannot call `neptype_voice_supported()` and decides to show the key from its architecture, the presence of `voice-model.bin` and the app's switch. "Hidden until the app restarts" after a load failure is done with a content-free flag in App Group defaults, because the keyboard is another process.
2. **Several held phrases are inserted as one edit** with one Undo step by "Insert dictation". Core says one edit for each phrase; here one tap brings back one dictation, and one Undo takes it away again.
3. **The transcript crosses processes**, in memory. If the message port cannot be used the work stops: the maintainer has decided against any file.
4. **Analytics.** `outcome` and `edited_share` depend on the keyboard reaching the app within 70 s and are often `unknown`, always so when the session ended with the dictation; an event is lost if iOS stops the app first.
5. **Cancel also discards a finished phrase that is not in the document yet**, a gap of at most a fifth of a second. Core speaks only of the current session; without this, text would appear after the Cancel tap.
6. **A 20 s limit.** A load or a recognition that takes longer than 20 s counts as failed. Core sets no such limit; without one the keyboard could wait for ever on another process.
7. **Content-free values in App Group defaults**: the hand-off stamp (a time) so that only the keyboard can make the app start a session, the voice typing switch and the load-failure flag. None holds text or sound.

Not departures, stated so nobody looks for them: the device's microphone staying open inside a voice session, and restore for the latest phrase only, are both allowed by core's rules, and so is holding text for 5 minutes behind "Insert dictation"; the runtime-library call and error `-8` do not apply to iOS; the composer `voice` and `voiceRestore` actions are not used because the app's typing pad has no voice typing; the rules about typing during a dictation and about unknown fields are for desktops; cancel follows core (inserted phrases stay; nothing is inserted after the tap); no system dictation is started in English mode, which core allows.

### The device experiment (postponed)

**Changed on 2026-12-28.** This was a gate: no product code before it passed. The maintainer decided to build now and test every platform together (decision 22). Part 2 below is therefore run with the finished app, or with the trial apps if the maintainer prefers, before a public release. The steps and their pass conditions stay. The risk is accepted: if step 1 or 3 fails, the keyboard part of this change cannot work as built, and what is left is voice typing inside the app.

In the plan before that, before any task after group 1 started, a throwaway branch builds the smallest app and keyboard that can do the hand-off with the real model, and a small second app called "Port check". The maintainer runs it on their own iPhone, after a dry run on the simulator. The branch is never merged. It has no practice page.

The build has a **Results screen** that shows the phone model and iOS version, the memory of the app and of the keyboard, load time, time to the listening screen, start time, time to final text, how often the keyboard was restarted, how long iOS let the app finish after its audio stopped, and the files in the app's and the App Group's folders. It shows no dictated text.

**With the finished app**, which has no Results screen, the values that steps 3, 12 and 14 ask for come from elsewhere. A development build of the same commit, or the trial apps, may be used for these three steps instead; the result says which.

| Value | How |
| --- | --- |
| Times: start, listening screen, final text | A screen recording with sound, or a stopwatch. The load is part of the time to the listening screen: if that is within 4 s, the load is too |
| Memory of the app and the keyboard, and whether iOS restarted the keyboard (a new process number) | Xcode Instruments or Xcode's memory report, in a run of its own with the phone connected. That run counts for these values only, not for how the app behaves in the background |
| Files | The app's container, downloaded from Xcode's Devices window. If the App Group's folder is not in it, a development build of the same commit or the trial app lists that folder |
| Battery | The percentage in iOS Settings |

Port check is needed in every case. It must look for the message port of the app that is tested.

**Part 1: dry run on the simulator** (iPhone SE, 2nd generation, iOS 27.3). It finds mistakes in the build and never counts as passing a step of part 2. Recorded audio may be used. Part 2 starts only when all of these work:

1. The keyboard is installed and enabled as a real extension, and the whole flow runs from the tap to the inserted text.
2. Three phrases are inserted; Undo removes each; Cancel works while speaking and while recognising; a sentence spoken straight after a pause arrives whole.
3. Steady noise stops at 5 minutes at the latest; a phrase of 120 s is inserted before listening stops.
4. The Results screen fills in, and its file list shows no sound or text.

**Part 2: on the iPhone.** Any model with iOS 17 or newer.

Before starting:

- Turn on Developer Mode on the phone. Install the app that is tested and Port check by cable from Xcode as release builds. TestFlight is not needed.
- **Unplug the cable and open NepType from the Home Screen.** While Xcode is attached, iOS does not suspend the app, so the background steps would pass wrongly.
- Add the NepType keyboard, allow Full Access and allow the microphone. Keep the session length at 1 hour, the default.
- Have ready: a third-party chat app, a second phone to call from, headphones, music, and a web page with two text boxes. Messages and chats need no sending; delete the drafts afterwards.
- Sentences to read: "म भोलि office जान्छु।", "आज meeting छ, म ढिलो आउँछु।", "घर पुगेपछि फोन गर्छु।" Small spelling mistakes in the result do not matter here.

| # | Do this | Pass | Fail |
| --- | --- | --- | --- |
| 1 | Tap the microphone key in Messages, Notes, Safari and the chat app. End the session in NepType between tries | NepType opens from all four | It does not open from one of them. **Stop and report** |
| 2 | In Notes, tap the key, go back as NepType says, and say the three sentences with a pause after each. Then tap Done and dictate twice more | Listening starts by itself on return; each sentence appears on its own without a tap; the next two dictations do not open NepType | You must tap again to start, a sentence is missing, or NepType opens again |
| 3 | Look at the start time (Results screen, or "With the finished app" above). Then, with the session on, open Port check | Start took 1 s or less, and status and text arrived; live words are not needed, and are shown only if core gives them; Port check says "Cannot reach" | Nothing arrived, or Port check reached NepType. **Stop and report: there is no fallback through a file** |
| 4 | Dictate one sentence in Messages, Safari and the chat app | The text appears in each | It is missing in one |
| 5 | Say a sentence, wait until it is being written, and at once say another | Both arrive whole | The start of the second is cut off |
| 6 | Use another app for 20 minutes without dictating, then dictate | It listens without opening NepType | NepType opens, or nothing happens |
| 7 | On the web page, type different text in the two boxes. Then start dictating in the first box and tap the second box while speaking | Listening stops and nothing appears in the second box | Text lands in the second box |
| 8 | Four times, start dictating, say a sentence, and then: get a call; start Siri; lock the phone; connect or unplug headphones. Then turn the passcode off, start a session, lock the phone without dictating, look at it after 6 minutes, and turn the passcode on again | Each time the session ends without a crash and the orange dot is gone within 5 s. After the call, Siri and headphones the words appear if the keyboard is still on screen. For the lock, only note whether the words come back after unlocking. Without a passcode the session has ended by then too | A crash, the dot stays on, or words are lost with the keyboard still on screen |
| 9 | Play music and dictate, first on the phone's speaker, then in a new session started with Bluetooth headphones connected | The music keeps playing, both dictations give text, and the headphones do not drop to call quality | The music stops, no text comes, or the headphones sound like a call |
| 10 | Play steady noise beside the phone and tap the key. Wait up to 5 minutes | Listening stops by 5 minutes. If it was the 5-minute stop, the dot is also gone within 5 s | It listens for longer, or the dot stays on |
| 11 | Read aloud for 2 minutes without pausing | The text is inserted, listening stops, and the next tap listens without opening NepType | The text is lost, or NepType opens |
| 12 | In Notes, dictate 20 times. Include one phrase of about 15 s and one of about 30 s. Then turn "Voice typing" off, type a little, and look at the values (Results screen, or "With the finished app" above) | The keyboard never disappears and was not restarted; every speed and memory value is within the limits table | The keyboard disappears or restarts, or a value is over its limit |
| 13 | Charge to at least 80%, unplug, and set Auto-Lock to Never. Note the battery percentage, start a session and use another app for a full hour without dictating. Note the percentage after 15 minutes and just before the hour is over. Then use the same app for an hour with no session and note it again. Put Auto-Lock back | With the session it fell by 2 points or less in 15 minutes and 8 or less in the hour, and the session ended and the orange dot went off by itself at 1 hour | It fell by more, the session ended early, or the dot stayed on |
| 14 | Last, look at the file list (Results screen, or "With the finished app" above) | No sound and no dictated text | Any such file |

Every step must pass. If step 1 or 3 fails, stop at once and report. If another step fails, note what happened and finish the others. In both cases voice typing stays out of the public iPhone release until the maintainer has decided whether to change a limit that only iOS has, change the design or stop. Core's limits for memory, load and final text are never replaced by what was measured here.

Also note, with no pass or fail: where the first phrase goes when step 7 is done with two empty boxes (Open Question 5); what happens with Full Access off, and whether the keyboard can then still read a value the app left in the App Group; whether iOS shows a link back to the first app; whether recording could go on after the call; whether the music got into the text; memory after the session ended; how long iOS let the app finish, if the trial apps are used.

### Experiment results

**Postponed, not passed** (2026-12-28). Part 2 has not been run. Part 1 is done, except two rows of the Results screen that only a phone can fill, and it passes no step of part 2.

| | |
| --- | --- |
| Simulator dry run | 2026-12-27, iPhone SE (2nd generation), iOS 27.3, recorded public Nepali speech in place of the microphone. See below |
| iPhone model | to fill in |
| iOS version (17 or newer) | to fill in |
| Date | to fill in |
| Steps 1 to 14, pass or fail | to fill in |
| Measured speed, memory and battery, for this model only | to fill in |
| Notes | to fill in |
| Approved by the maintainer | no |

**Simulator dry run, 2026-12-27.** A dry run only: it shows mistakes in the trial build and passes no step of part 2. The real microphone was not used, because opening it in the simulator crashed the app, for a reason not found; the phone is the first test of that path. All of it was tried in Safari only.

Three checks (the 120 s phrase, the Results screen, Port check on the final build) were first skipped by the maintainer, because simulators on the Mac no longer got past the Apple logo. Later that day the simulator started again, for a reason not known, and the maintainer asked for them to be run. The results are in the table.

| Part 1 | Result |
| --- | --- |
| 1. The whole flow with the real keyboard extension | Worked, on the final trial build |
| 2. Three phrases, Undo of each, Cancel while speaking and while recognising, a sentence straight after a pause | Worked, on the final trial build. For Cancel while recognising, the result was held back 4 s |
| 3. Noise and a 5-minute dictation | Worked: steady noise stopped after 4 s as no speech, repeated speech stopped at 300 s, and that ended the session |
| 3. A phrase of 120 s | Worked, on the final trial build: 120 s of speech without a pause stopped at the limit and went in as one phrase of 888 characters, before the message. The first try failed in the test tool, which did not see that the app had opened. How many words were right was not checked |
| 4. The Results screen fills in | Worked, except two rows: "App memory after the session" and "iOS let the app go on" are written when iOS ends the app's background time, and the simulator had not done so after 56 s |
| 4. No sound or text in the files | Worked: the Results screen counted no file with sound and none with the 120 s phrase, and a separate search of the files on disk found no dictated word that was looked for and no sound |

Also tried: Done in the middle of a phrase and 8 s of silence worked. Port check reached the trial app on the final build. The simulator does not separate apps as a phone does, so this says nothing about step 3.

What the dry run found, for the design:

- **Another box on the same web page (step 7) fails in Safari on the simulator.** When the person taps the second box, iOS tells the keyboard nothing: no callback, the same document, the same traits, and the first box's text is still reported. In the trial the next phrase landed in the second box. On 2026-12-28 ten ways to make iOS report the field again were tried, on the same simulator: only cursor moves did. A move that iOS refuses, far past the end, does so without moving the cursor; the product uses it ("Inserting the text"). Two empty boxes still look the same.
- **The document identifier does not survive the trip to the app and back** in Safari on the simulator. The trial also accepts a field with the same traits and the same text around the cursor, compared in the keyboard's memory only. The product uses the same rule.
- **iOS can have no document identifier** as the keyboard appears, for up to 0.8 s here. Reading the property from Swift then crashes the keyboard, and starting to listen in that gap looks like a change of field. The product must read it safely and wait for it.
- Setting `hasDictationKey` makes iOS call `textDidChange`; doing so from there every time loops without end.
- **Memory in the keyboard: no clear extra from voice typing, measured fairly.** The Results screen first showed 16.2 MB more while listening than with voice typing off (65.8 and 49.6 MB), against a limit of 3 MB. The trial keyboard loaded the engine at the first dictation only, and the "off" value was taken before that. Loading the engine alone adds 24 to 26 MB, and NepType's own keyboard always has it loaded. The trial now loads it in both states, by the calls typing makes, and takes the highest of a reading every 2 s in both. In runs with the same steps and a new keyboard process each: 48.9, 53.9, 54.0 and 53.8 MB while listening, 53.8, 53.4 and 53.1 MB with voice typing off. A 5-minute dictation stayed at 53.6 to 53.9 MB. Equal runs differed by up to 5 MB, more than the limit, so the simulator cannot show that the limit is met; the limit stays at 3 MB and the phone decides. The earlier 65.8 MB did not come back and was not explained.
- **The keyboard can start listening too early.** When the app is already in memory without a session, it is ready within 0.4 s, before the old keyboard has gone from the screen. That keyboard starts the dictation, is closed, and has used up the hand-off note, so nothing starts by itself when the person comes back. With the app left open, every trip in a check made for it failed this way. Fixed in the trial: the keyboard that opened the app does not start; it waits until it is shown again, as the requirement "Hand-off and return" says, or until iOS reports the host app in front again. After that all 8 trips that came back started by themselves; in 7 of them the app had been ready too early. The product needs the same rule and a test for it.
- App memory rose by 95.8 MB, close to the 100 MB limit. The slowest text after a phrase took 6.9 s, against 1.5 s, and most took under 0.5 s; other work was running on the Mac. Simulator values count for nothing here, but both are worth watching on the phone.
- Core's `partial` always returns empty text today, so no live words can arrive. Step 3 passes without them; whether that is good enough for the release is Open Question 6.

## Risks / Trade-offs

- [App Review rejects opening the app from the keyboard (4.4.1) or the background microphone (2.5.4)] → The experiment is installed by cable, so it shows whether iOS allows both, not whether Apple's reviewers do. The first answer from Apple comes with the first TestFlight build for outside testers; review notes and a demo video; several shipping apps do the same. The maintainer accepts the 4.4.1 risk for the experiment and decides again before the App Store submission. If it is not accepted then, or Apple rejects it, the fallback is voice typing only inside the app, which is a different change.
- [Apple closes the responder-chain `open` in a later iOS] → The keyboard already tells the person to open NepType by hand when the open fails; the session works the same once the app is in front.
- [The device's microphone stays on between dictations] → Allowed by core's rule and accepted by the maintainer. The session ends after 1 hour without dictation (5 or 15 minutes can be chosen; always 5 without a passcode, where iOS tells of no lock), on lock, after an error and at the 5-minute cap, the Live Activity and the keyboard both show it and can end it, buffers are dropped outside a dictation, and the policy says so plainly.
- [Speaker sound or near-silence produces invented words] → Core's silence gating; the Undo pill; Cancel.
- [The swipe back is clumsy and people give up] → One clear instruction with a picture; the keyboard starts listening by itself on return. Wispr's own reviews show this is the weak point of the design and it cannot be removed on current iOS.
- [The app is suspended or killed mid-session] → Nothing saved is trusted; every tap asks the app and an unanswered request leads to the hand-off.
- [The message port cannot be reached from the keyboard on some iOS version] → Experiment step 3. Without it the work stops and is reported; a file is ruled out.
- [Held text is lost when iOS stops the app] → Accepted: it is the price of storing nothing. The keyboard then offers nothing; it cannot know that anything was held.
- [A 2.0 s pause ends a phrase while the person is still thinking] → Listening continues, so the rest becomes the next phrase; the pause length is the maintainer's decision in core.
- [In continuous dictation a phrase lands in the wrong place because the host moved the cursor] → The check against the phrase inserted last; the experiment tries a web page with two inputs.
- [The app download grows by the size of the model and the voice library] → Accepted by the decision to bundle the model.
- [Practice works, and then the first real use asks for Full Access and a swipe back] → The success page names Full Access and offers Settings. The app switch is explained when it happens, by the keyboard and the voice screen. The approved page does not mention it.
- [Someone goes on to Settings from the success page and does not find the switch] → The approved text does not say "tap Keyboards" first, as the haptic feedback page does. The Full Access steps with the recording come at first use if it is still off.
- [VoiceOver speaks into an open microphone] → The page announces nothing by itself while it listens; checked by hand.
- [A third extension target for the Live Activity] → It holds one view and no shared engine code.
- [iOS 27 system dictation makes this unnecessary] → It does not write Nepali with English words kept in Latin letters, which is why this model was chosen. Revisit if Apple opens it to other keyboards.

## Migration Plan

1. Do the simulator dry run, build the product, then the maintainer runs the experiment on their iPhone in the shared test of all platforms; record results here; the maintainer approves before the public release.
2. Build with the switch off by default. The first TestFlight build has it off and no voice page in setup; testers turn it on in the app's settings. Whether that stays so is an open question. The public release has it on by default.
3. Before the App Store submission, the maintainer decides again on the guideline 4.4.1 risk.
4. Release together with the other platforms, with voice typing in the app and on by default, and with the updated privacy policy and App Store answers in the same version. The release notes name the iPhone model that speed and memory were measured on. Only a test build (TestFlight) may go out before they are measured, and its notes say so.

Rollback: turn the default off in a point release, or remove the key and the page; typing is untouched. The `audio` background mode and the model leave with the feature.

## Decided by the maintainer (2026-12-24)

Passed on by the core session and recorded in core's design where shared.

1. Copy Wispr Flow's older, app-based session flow, not the web view method.
2. The guideline 4.4.1 risk is accepted for the experiment and decided again before the App Store submission. The fallback is voice typing only inside the app.
3. The device's microphone may stay open between dictations inside a voice session. The session closes after an `error` and at the 5-minute cap; it stays open after a normal stop, 8 s of silence, `no_speech` and `limit`.
4. Locking the phone ends the session.
5. Session lengths: 1 hour (default), 5 minutes, 15 minutes. No "Never". The default was 5 minutes until the maintainer changed it later the same day.
6. The Live Activity is in the first version.
7. "Voice typing" is off in the first TestFlight build and on by default at release. Decision 20 confirms the release; the TestFlight build is open again.
8. Transcripts are never saved to a file. If the experiment finds no in-memory channel, stop and report.
9. A phrase whose field is gone is held in memory for 5 minutes behind "Insert dictation".
10. English mode shows a one-time hint about Apple's dictation.
11. `ended_by` has the value `interrupted`.
12. Restore for the latest phrase only is enough.
13. Release order: Mac, Android, Windows, iPhone, Linux. Replaced by decision 20: all platforms together. iOS adds only its own policy statements and corrections.
14. A voice event may show about when someone dictated, and the policy says so.
15. Testing is on a simulator of a low-end phone (iPhone SE, 2nd generation). The experiment on a real iPhone stays the gate for product code (replaced by decision 22), on at least one iPhone of any model with iOS 17 or newer.
16. The maintainer runs that experiment on their own iPhone, with the build installed by cable from Xcode. Speed and memory measured there count for that model only.
17. The model is bundled with the app, with no separate download and no screen for one. An optional download was considered and dropped.
18. Setup has one voice page where the person can practise, which can be skipped. Its design is approved, as is the card with the switch and "Practice voice typing" in the app's settings.
19. The settings card also has the row "Start voice typing".

Decided on 2026-12-27 or later, passed on by the session that leads the voice typing work:

20. Public iPhone releases have voice typing in them, on by default, and voice typing ships on all platforms together. The maintainer's words: "yes, include voice typing in Android public releases by default too and iphone and mac too", and before that "voice typing will ship together on all platforms". This drops the earlier condition that testers confirm it before the default is on.
21. **A reading, not the maintainer's own words:** 70% of the English words right is a goal on the iPhone, as on the Mac, and no longer holds back a public release. The question they answered named Android only; their "and iphone and mac too" is read as covering this as well. What a public iPhone release needs instead is copied from the Mac's rule, in this change's `voice-quality` delta. The Windows change edits the same requirement: whichever is archived second keeps the other's text.

22. Build the product now and do the real-phone test together with the other platforms. The maintainer's words, passed on by the same session on 2026-12-28, after it had told them that the feature was not built and the trial came first: "build for iphone also and we will make final builds for all platforms together and test it altogether." This replaces the gate in decision 15. It is no yes to Apple signing items, an install on their phone, TestFlight or a submission.
23. On a device without a passcode the microphone turns off after 5 minutes without dictation, whatever length was chosen, because iOS does not tell the app of a lock there.
24. On an iPhone with a home button the voice screen says to tap the link at the top left, not to swipe along the bottom edge.

The maintainer said yes to 23 and 24 on 2026-12-28: "yes, make both changes". The sentence that replaces the choice (23) and the keyboard's "Come back here" (24) follow from them and were not shown to the maintainer first.

If the real-phone test fails, the maintainer decides what happens to the iPhone version and whether the other platforms wait for it.

## Open Questions

1. **Two microphones.** Should iOS's own microphone below the keyboard be turned off while NepType's microphone key is shown? The spec says yes, so there is one microphone at a time. The cost: Apple's dictation is then reached only in English mode or from Apple's keyboard.
2. **Place of the key on iPhones without a home button.** A, far right with Return moved one place left, or B, between emoji and Space? The spec says B, which is recommended. If A is chosen, the key's place, the listening row, the success page's picture and task 6.1 change with it. iPhones with a home button use Apple's place in either case.

3. **First TestFlight build.** Does it still start with "Voice typing" off, now that the public release has it on? Not decided. The spec keeps it off until then.
4. **Guideline 4.4.1.** The maintainer's second decision on opening the app from the keyboard is still to come, before the App Store submission. Decision 20 does not answer it.
5. **Two empty boxes on one web page.** If the person starts to dictate in an empty box and taps another empty box before the first phrase is in, the phrase goes into the second box, where the cursor is, because iOS does not tell the keyboard. A later switch is noticed whenever the text differs, unless the tap falls in the same moment a phrase goes in. Is that acceptable, or should listening in an empty web box work differently? The spec states the exception until the maintainer decides. The same holds after the trip to NepType and back: another empty box with the same traits looks like the first one, so listening starts there, where the person sees it, and Cancel ends it. The phone test notes what happens with two empty boxes, with no pass or fail.
6. **Live words.** Core's `partial` gives no text today, so the panel shows no words while the person speaks, only the level and "Writing…". Is that acceptable for the release? The panel shows live words if core gives them later. The phone test passes without them.

The iPhone's model and iOS version are filled in under "Experiment results" when it is run.
