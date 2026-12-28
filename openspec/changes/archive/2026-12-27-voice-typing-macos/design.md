# Design

## Context

The Mac keyboard is an InputMethodKit input source. `Sources/NepTypeInput/main.swift` holds `NepTypeInputController: IMKInputController`, one `IMKServer` and a shared `IMKCandidates` panel. It builds as "NepType Input.app" (an `LSUIElement` app, bundle name **NepType Nepali**, identifier `local.anup.inputmethod.NepType`), is nested in `NepType.app/Contents/Resources/Input Methods/` and copied to `~/Library/Input Methods/` by `InputMethodInstaller.swift`. There is one controller per client app, but one process.

What the code does today that this design builds on:

- `handle(_:client:)` receives key-down events only. Option-Z and Option-Shift-Z are taken there before anything else (`mods == .option`, matched on `charactersIgnoringModifiers`).
- `menu()` builds the input menu (modes, Report a wrong word, Nepali digits, Remember my language).
- `KeyHintStrip` shows a borderless, non-activating `NSPanel` near the caret, and hides itself when the app reports no caret rectangle.
- After a full stop, `keyAfterStop` lets Tab swap `।` and `.` for 5 seconds while the caret has not moved, using `replace(_:at:with:in:)`, which checks that the app really replaced the range.
- `CompositionOwner` and `activationBlocked` stop the controller from writing into a client it cannot prove it owns.
- Behavior checks are self-checks in the binary (`--mode-menu-check`, `--preference-persistence-check`, `--server-check`) using `DocumentProbe` as a fake `IMKTextInput`. No script or workflow runs them today (observed: no reference outside `main.swift`).
- There is no secure-input code: macOS itself switches away from third-party input sources in password fields.
- Neither Mac app has analytics or makes network requests for typing (observed: no analytics code in `Sources/`).

Build and release: SwiftPM (`Package.swift`), macOS 13+. `scripts/build-apple-engine.sh macosx` builds the Rust engine for both Mac architectures and joins them. `scripts/build-input-source.sh` writes the input method's `Info.plist` inline, copies `neptype.pack` and `translit.model` into its `Resources` and signs ad hoc. `scripts/package-mac.sh` builds arm64 and x86_64, joins them with `lipo`, checks both slices need at most macOS 13.0, signs with Developer ID and hardened runtime, passes no entitlements, notarizes the input method, the app and the DMG, and signs the DMG for Sparkle. The feed serves the whole DMG (about 118 MB).

Decided before this change and not reopened here: the model and runtime the core pins, bundling the model, the split of work between `voice-typing-core` and the platform changes, and the maintainer's decisions of 2026-12-24 recorded in the core's design (Beta label, replaceable model, continuous dictation timings, no NepType voice in English mode, content-free analytics, no voice on unsupported architectures for now).

### What this change takes from voice-typing-core

`voice-typing-core` is implemented and archived. Its contract is in the main specs `openspec/specs/voice-*`; the reasons, and the core decisions and tasks cited below, are in `openspec/changes/archive/2026-12-25-voice-typing-core/`. Checked again before implementation (task 1.1).

- The voice library is `neptype_voice` (header `shared/include/neptype_voice.h`). No platform links the runtime's own archive or includes its header.
- The Mac has no stub target (core "Targets" and Decision 3). The arm64 slice links the runtime's static archive. The x86_64 slice uses `libcactus.dylib` from the pinned `macosx_11_0_x86_64` wheel, staged by the core in `build/voice-runtime/` and bundled in the app. The platform gives that file's absolute path to `neptype_voice_set_runtime_library` when it starts and never links against or loads the library itself; the voice library opens it with `dlopen` inside load and looks its functions up by name. On macOS the file's SHA-256 is checked on the staged file at build time, because signing rewrites it; the shipped copy is covered by the app's code signature. `set_runtime_library` only checks that the file exists and returns `-8` if it does not; on arm64 it does nothing and returns 0. A missing or unloadable file makes load return `-8`, and nothing else is affected. The core has inspected the dylib (minimum macOS 11.0, depends only on the system libc++ and libSystem, same C API) and has run it in a signed bundle under Rosetta (core task 9.4, passed). Frontends link `neptype_voice` on both architectures without conditional code.
- Calls used here: `neptype_voice_supported`, `neptype_voice_model_id`, `neptype_voice_set_runtime_library`, `neptype_voice_last_error_code`, `neptype_voice_load_path`, `neptype_voice_loaded`, `neptype_voice_session_start(sample_rate)` with 16000, 44100 or 48000, `neptype_voice_session_feed_f32` (one thread at a time), `neptype_voice_session_partial` (JSON with `state`, `committed`, `pending`; display only; polled at most 5 times a second), `neptype_voice_session_finish` (blocks; JSON with `status` `ok`, `no_speech`, `limit`, `cancelled` or `error`, an error `code` and raw `text`), `neptype_voice_session_cancel` (may be called from another thread while `finish` waits; `finish` then returns `cancelled`), `neptype_voice_session_destroy`.
- Feed returns a state: 2 means a 2.0 s pause after speech, 3 means the 120 s limit for one phrase (the session accepts no more audio and the platform calls finish). Error codes include `-4` (model file missing or not the pinned model) and `-8` (runtime library missing or not loadable).
- **Continuous dictation is built from sessions.** On state 2 the platform calls finish, inserts that phrase as its own edit, and starts a new session at once with the microphone still open; audio captured in between goes to the new session. Sessions are strictly one after another.
- **The microphone always turns itself off:** on a second press or a cancel; after 8 s of fed audio in a session with no speech (the platform counts); when a session finishes as `no_speech`, `limit` or `error` (a `limit` phrase is inserted first); when the field or app changes; and 5 minutes after the dictation started.
- **Cancel** leaves the document, selection and undo history as they were when the current session started; phrases from earlier sessions stay.
- The text to insert comes from the typing engine: `neptype_engine_voice_text(engine, raw, before, after, mode, flags)` returns `output` (spacing included) and, when it changed any word, candidate 0: the same insert text built from the unchanged transcript. Flag bit 2 (value 4) writes digits as ०–९ in All Nepali mode; the platform passes its effective Nepali digits setting there, and digits stay 0–9 in Nepali + EN. Flag bit 0 (value 1) is "English words in English", bit 1 (value 2) is "Numbers as digits". Their rules are in `openspec/specs/voice-text-normalization` (merged on 2026-12-26). The platform stores both settings, on by default, and passes them. When the call returns NULL for a transcript that is not blank, the platform inserts the transcript itself.
- Rules: nothing reaches the document before finish; each phrase is one edit; a word being composed is committed before the session starts; stale results are re-read or dropped; candidate 0 is offered as a one-tap restore; audio and transcripts never go to a file, log, crash report, clipboard or analytics; no network permission is added; NepType's voice control is offered only when `supported()` is 1, the model file is present and `neptype_voice_set_runtime_library` did not fail; never in a secure or literal field (password, email, URL, number, code) or a field the platform cannot classify as ordinary text, except that a desktop input method may offer it in a field of unknown kind when it starts only from a deliberate shortcut, button or menu choice; and not in English mode. If load later fails it is hidden until the app restarts. A platform that cannot read field kinds at all says so and states what it does instead (M1).
- **Beta.** Wherever voice typing is introduced or switched on it is called "Beta" (Nepali "बिटा").
- **Model neutrality.** Frontends package "the staged model file" under the fixed name `voice-model.bin`; no frontend code or spec names the model, its size or its hash. `scripts/fetch-voice-runtime.py` stages the model as `build/voice-runtime/voice-model.bin`, the licence and notice files in `build/voice-runtime/licenses/` and the Intel runtime library as `build/voice-runtime/x86_64-apple-darwin/libcactus.dylib`, each checked against the manifest; the library checks the file against the pinned values at load.
- **Analytics.** One content-free `voice_dictation` event per dictation (one microphone-on period), only where the platform already has analytics and consent. Its schema is `shared/voice/analytics-schema.json`.
- **Shared wording.** The Beta label strings and the texts of the practice screen and the settings entry are in `shared/voice/strings.json`, which platform changes read or copy. So are the labels of the two voice settings (`settings_loanwords`, `settings_digits`). A platform fills in only the placeholders core Decision 13 lists.
- **One practice screen** in the app's first-run guide, and an entry in the app's settings with the Beta label, an on/off switch and "Practice voice typing" (core Decision 13). Fixed states: start, getting ready, listening, writing, success, nothing heard, microphone off, unavailable, failed. A practice is one phrase in Nepali + EN, its text is thrown away, going on works in every state, and the screen is left out where voice typing is unsupported. Either the app or the input method may do the listening.
- **Typing ends a dictation on desktops.** A key that types a character turns the microphone off; the phrase in progress is finished and inserted, and the typed characters are entered after it, in order. No typed character may be lost.
- **Privacy policy, in two parts.** The first platform to ship a mic key (the Mac) carries the voice typing section. The first one whose app sends the `voice_dictation` event (planned: Android) carries the analytics sentences and the rewording of the existing ones.
- **Release order:** Mac, Android, Windows, iPhone, Linux.
- Budgets, measured on a named reference device: load at most 4 s off the UI thread; final text at most 1.5 s for 15 s of speech; at most 100 MB extra resident memory in a session. Memory may not come back after unload.
- The core provides a fixture runner and the link-time, offline and no-files checks a platform also passes with its packaged library.

### What the Mac cannot meet, adds or leaves unsettled

The maintainer's answers are under "Decided by the maintainer".

- **M1. Field kinds: unknown on the Mac, covered by the core's desktop exception.** InputMethodKit gives an input method no field kind at all: not a content type, not a keyboard type, not a role. Reading it through the Accessibility API would need the person to grant NepType control of their Mac, which this change will not ask for. The core allows a desktop input method to offer voice typing in a field of unknown kind if it starts only from a deliberate action and secure fields stay blocked. The Mac meets that: (a) secure fields are covered through macOS secure event input, the one field property an input method can read (Decision 6); (b) there is no always-visible key, and voice typing starts only from Option-V, the menu item or the practice screen's own button; (c) nothing is written until a phrase is finished, each phrase is one insert, and Esc discards the phrase in progress; (d) it does not guess a field's kind from the app or the surrounding text. An app that shows a password field without turning on secure input may therefore receive dictated text; the core accepts that risk.
- **M2. Analytics: none.** The Mac input method and app have no analytics and no network use today. This change adds none, so no `voice_dictation` event is sent from the Mac. The model identifier is still exposed for bug reports (Decision 10).
- **M3. System dictation in English mode: no hand-over.** No public API is known that lets an input method start macOS Dictation (unverified). The Mac change points to it in words and does not start it (Decision 1).
- **M4. Extra reasons the microphone turns off.** The contract lists five (a second press or cancel, 8 s without speech, a session ending as `no_speech`, `limit` or `error`, a field or app change, 5 minutes). Esc is the contract's cancel. A key that types a character is the core's desktop rule. This change adds: a key that types nothing (Return, arrows, Delete, shortcuts) when the input method receives it, secure input turning on, no input device remaining, a `finish` that has not returned after 15 seconds, and a change of typing mode (Decision 2).
- **M5. One undo step per phrase is the host's decision.** Each phrase is a separate `insertText`. Whether an app's undo keeps consecutive phrases as separate steps, or joins them the way it joins typed characters, is unverified and differs by app (manual check 7.4).
- **M6. Swift adapters.** The core leaves the Swift adapter for `neptype_engine_voice_text` to the platform changes. Both this change and `voice-typing-ios` use `Sources/NepaliCore`. This change adds the adapter if it is not there yet; whichever lands second reuses it.
- **M7. Building the Mac voice library.** Settled by the core: `scripts/build-apple-voice.sh macosx` writes the universal `build/voice-apple/macosx/libneptype_voice.a`. It fetches with `--no-model`, so this change runs the fetch script itself for the model and copies the staged files into the bundle (Decisions 8 and 10).
- **M8. Minimum macOS.** The x86_64 `libcactus.dylib` declares macOS 11.0 (measured), below NepType's 13.0. The arm64 archive's declared versions say nothing useful: 374 of its objects are marked 11.0 and one 27.2, and the joined library says 13.0 only because `ld -r -platform_version macos 13.0` stamps it. What counts is which system functions it needs, and the core checks that with `scripts/check-voice-library.py apple macosx`. That it starts on a real macOS 13 is untested (manual check 7.11). If it needs more than 13.0, the maintainer has decided to raise the minimum for voice typing only (Decision 9).
- **M9. No partial text.** `committed` and `pending` may stay empty for a whole session. The panel must be useful with no text at all.
- **M10. Runtime library path: settled by the core.** An earlier draft asked how the voice library finds the dylib, that a missing dylib must not stop the input method, and how the manifest hash survives signing. The core answered all three (`neptype_voice_set_runtime_library`, opening inside load and never by the linker, hash checked on the staged file at build time on macOS). Decisions 8 and 9 follow that. What stays unverified until built: that `dlopen` of the bundled, Developer ID signed dylib succeeds under hardened runtime with library validation on (task 1.5 and manual check 7.12). Core task 9.4 showed it with an ad hoc signature.
- **M11. The practice screen spans two processes.** The approved screen has its own microphone button and shows each state, but on the Mac the model and the microphone permission are in the input method, a different process from the app. The app therefore has to tell the input method to start and be told the state (Decision 16). Consequences the core should know:
  - The screen comes at the end of Keyboard setup, not in the first-launch alert, because nothing can listen before the keyboard is installed. Someone who never sets up the keyboard never sees it.
  - The level bars follow whether speech is heard, not its loudness: the input method sends no level.
  - The Mac app's interface is English only, so it shows the English texts. The sentence to say is Nepali.
- **M12. A move between two fields of one app may go unnoticed.** The input method learns of a focus change only when macOS calls it. Whether it is called when the person moves between two fields of one window or one web page is unverified. Where it is not, the Mac cannot tell a new field from a click elsewhere in the same field: the microphone stays on, and the next phrase and any held characters go in at the caret as it is then, which can be the second field. This misses the core's rule that they never go into another field. Nothing goes into another app. The probe of task 1.3 did not settle it, so it is checked with the finished feature (manual check 7.5, Decision 14). If a common app gives no call, the change returns to the spec and the maintainer decides whether to accept it, before the pull request is merged.

## Goals / Non-Goals

**Goals:**

- Speak into any text field while NepType is the selected input source and in a Nepali mode, on Apple silicon and Intel Macs running macOS 13 or later, phrase by phrase without pressing a key between phrases.
- Never write into a document before a phrase is finished; one insert per phrase.
- Never open the microphone without a deliberate action, never under secure input, and never keep audio.
- Keep one universal download. On a Mac where voice typing cannot run, everything else works exactly as today.
- Keep typing unaffected: no voice work on the key path, no model in memory until voice typing is used.
- Name the model nowhere, so a model change needs no Mac change.
- Let a new user try voice typing once during setup, skip it at any moment, and give the microphone permission to the process that needs it.

**Non-Goals:**

- Voice typing in the typing pad (Decision 11). The practice screen in the same app is not the pad (Decision 16).
- Voice typing in English mode (Decision 1).
- A global shortcut that works while another input source is selected.
- Analytics of any kind on the Mac (M2).
- Sparkle delta updates or a separate model download.
- Anything the core owns: the model, the library, the C ABI, gating, resampling, the words produced, post-processing, the word rules behind the two flags, the analytics schema and third-party notices. The privacy policy edit is carried by whichever platform change ships a mic key first (Decision 15).

## Decisions

### 1. Trigger: Option-V inside the input method, plus an input menu item, in Nepali modes

Option-V turns voice typing on and off. It is handled in `handle(_:client:)` next to Option-Z, with the same match (`mods == .option`, no Shift, `charactersIgnoringModifiers` is `v`). The input menu gains **Voice typing (Beta, Option-V)**, which calls the same code.

`handle` also receives auto-repeat key-downs. A repeat of Option-V (`isARepeat`) is consumed and ignored, so holding the keys cannot turn the microphone on and off at the repeat rate; the same holds for a repeat of Esc. Option-V pressed while a dictation is ending (microphone already closed, a phrase still being written) is consumed and does nothing: a new dictation can start only when the previous one has fully ended, which includes a late `finish` having returned (Decision 7).

Why this and not the alternatives:

- **A system-wide hot key** (Carbon `RegisterEventHotKey` or an event tap) would fire when another input source is selected and there is no client to insert into, and an event tap needs Accessibility or Input Monitoring permission. The input method already receives every key while it is selected, which is exactly when voice typing can insert text.
- **Hold-to-talk** needs key-up events, which `handle(_:client:)` is not given today, and it does not fit continuous dictation.
- **Menu item only** takes two clicks in the menu bar every time. It stays as the discoverable route and for people who cannot use the shortcut.

Collisions checked:

- macOS Dictation: its shortcut choices are double presses of a modifier (Fn/Globe, Control, Command), the microphone key (F5 on recent keyboards), or a custom combination the person sets. None is Option-V by default. If a person has set Dictation to Option-V themselves, which one wins is unverified (manual check 7.10).
- NepType input method: Option-Z and Option-Shift-Z. No overlap.
- NepType typing pad: ⌘⇧Space, ⌘1–9, ⌘Z, ⌘⇧Z, ⌘⇧C, ⌘⇧O, ⌘⌥[ and ⌘⌥]. All use Command; no overlap.
- Option-V types `√` on the U.S. layout. Taking it follows the Option-Z precedent (`Ω`). It is taken only where and when voice typing is offered, so English mode, and a Mac where voice typing is unavailable, lose nothing.

Option-Shift-V is not taken and keeps typing `◊`.

**English mode.** NepType's voice typing is not offered in English mode: Option-V is not handled (it types `√` as today) and the menu shows a disabled line, **Voice typing (Beta) works in the Nepali modes. For English, use macOS Dictation (a macOS feature).** Can the input method hand over to macOS Dictation? As far as is known there is no public API for an input method to start it, so this change does not try (unverified). macOS Dictation has its own shortcut and is expected to keep working while NepType is the selected input source (unverified; manual check 7.10). The wording makes clear it is the system's feature; NepType says nothing about whether it is offline.

If the mode changes to English while voice typing is on, the microphone turns off as for any other key (Decision 2).

### 2. One process-wide dictation, made of sessions

`VoiceTyping` is a single object for the process (like `SharedPanel`), because the library allows one session per process and there is one microphone. A **dictation** runs from the microphone opening to it closing and contains one or more library **sessions**, one per phrase. States:

- **Idle.**
- **Listening:** microphone open. Either a session is receiving audio, or a phrase is being written (its `finish` is running on the voice queue) while new audio is held for the next session.
- **Stopping:** microphone closed, the last `finish` is running.
- **Notice:** a short message in the panel, gone after 4 seconds or on the next key.

The dictation is bound to the client that started it, the same way `CompositionOwner` binds a composition.

Start, in this order; the first failing step ends the attempt:

1. Voice typing is offered: the build has it (Decision 18), `neptype_voice_supported()` is 1, the model file is in the bundle, `neptype_voice_set_runtime_library` returned 0 at start, no load has failed in this process, the person has not switched voice typing off (Decision 17) and the mode is not English (Decisions 1 and 8). If not, Option-V is not handled at all.
2. `activationBlocked` is false and the sender is an `IMKTextInput`.
3. Secure input is off (Decision 6). If it is on, the attempt ends with a notice and no microphone.
4. The word being typed is finished the way Return finishes it (the highlighted choice is committed; no newline is added).
5. Microphone permission is granted (Decision 5).
6. An input device exists; capture starts and the panel shows Listening.
7. If the model is not loaded, it loads on the voice queue while capture already runs (Decision 7). Then the first session starts.

What happens while the microphone is on:

| Event | Result |
| --- | --- |
| Feed returns state 2 (2.0 s pause after speech) | **Phrase:** finish that session, insert its text as one edit, start the next session at once. The microphone stays open |
| Feed returns state 3 (120 s in one phrase) | Finish that session, insert its text as one edit, then microphone off. Notice `Voice typing off` |
| A session finishes as `no_speech` (or `ok` with empty text) | Nothing inserted for it; microphone off. Notice `Didn't hear anything` if this dictation inserted nothing, else `Voice typing off` |
| 5 minutes have passed since the microphone turned on | Microphone off as for Option-V: the phrase in progress is finished and inserted. Notice `Voice typing off after 5 minutes` |
| A session has run 8 s with no speech | Microphone off. Notice `Didn't hear anything` if this dictation inserted nothing, else `Voice typing off` |
| Option-V, or the menu item | Microphone off; the phrase in progress is finished and inserted |
| Tab, while a `Tab: as heard` offer is active (Decision 4) | The swap happens; listening continues |
| Any other key-down except Esc | Microphone off as for Option-V, and the key is held (below) |
| Esc | Microphone off; the phrase in progress is discarded. Phrases already inserted stay |
| The typing mode is changed (Option-Z, Option-Shift-Z or the input menu) | Microphone off as for Option-V; outstanding phrases are written with the mode the dictation had; then the mode changes |
| Client deactivates, another client activates, the input source changes, a key arrives from another client | Microphone off; the phrase in progress is discarded; notice `Voice typing stopped` |
| Secure input turns on | Same, with notice `Voice typing is off while secure input is on` |
| Voice typing is switched off in the app's settings (Decision 17) | Microphone off as for Option-V. Noticed within a second |
| No input device remains | Microphone off; the phrase in progress is finished and inserted |
| The microphone cannot be opened at start (Decision 7) | No dictation; notice `Couldn't open the microphone. Check your Mac's sound settings, then try again.` |
| The audio configuration changes but an input device remains | Capture restarts in the new format; the dictation continues (Decision 7). No audio buffer within 3 s after that counts as a lost device |
| A `finish` has not returned after 15 seconds | Microphone off, that session cancelled, notice `Voice typing couldn't finish` |
| The library reports an error (feed below 0, `finish` status `error`, session start fails) | Microphone off, nothing more inserted, notice `Voice typing couldn't finish` |

**A phrase, step by step.** When feed returns 2, the capture thread stops feeding that session and starts appending buffers to an in-memory held queue. The voice queue calls `finish`, hands the result to the main actor for insertion (Decision 4), destroys the session, starts a new one at the capture rate and feeds the held queue to it in order; live feeding resumes when the queue is empty. There is one feeder at a time and sessions never overlap. Nothing captured between the two sessions is dropped.

**When the dictation ends itself.** If that `finish` returns `no_speech`, `limit` or `error`, or feed returned 3, no new session is started: a `limit` text is inserted, capture stops and the held queue is discarded (it holds at most the moment between the result and the microphone closing). This is the core's rule for noisy rooms, where the gate may keep hearing "speech".

**Turning off with work outstanding.** When the microphone is turned off by Option-V, the menu, another key or loss of the device, everything captured is still transcribed: the phrase being written is inserted, then any held audio becomes one last session that is finished and inserted. Only then does the dictation end and are held keys replayed.

**The 8-second rule.** Counted the way the core counts it: a session ends the dictation when 8 s of audio has been fed to it with the feed state at 0 (waiting for speech) throughout. The count is in fed samples, not wall time, and includes held audio fed after a model load or a phrase hand-over, so it gives the same answer as the core's fixture runner and is exact with the fake audio source. It stops a forgotten open microphone.
**The 5-minute cap.** Counted once, from the moment capture starts for the dictation, on a monotonic clock. It is not restarted by phrases. When it fires the dictation stops the way Option-V stops it, so what was being said is still written.

**Keys while the microphone is on.** The core forbids inserting partial text, and `handle` must answer at once, so a key cannot wait for a phrase inside `handle`. Passing a key straight to the app would put it before the words being spoken, and Return would send a message without them. So:

- Esc and Option-V are consumed and act as in the table. Option-Z and Option-Shift-Z are consumed, end the dictation and change the mode after the last phrase is written. They are not held keys, but they keep their place among them: characters typed before the mode key are entered in the old mode, and those typed after it in the new one. A mode chosen from the menu takes its place in the same way.
- Tab is consumed and swaps when an as-heard offer is active; otherwise it is "any other key".
- Any other key-down turns the microphone off and is consumed and **held**.
- When the dictation has ended, held keys that type text (printable characters, no Command or Control) are replayed in order through the normal key path, after all dictated text. A replayed key the controller does not handle is inserted as its characters, which is what the app would have done.
- **No typed character is lost.** Every held character is entered, whatever other keys were pressed between. That includes characters typed with Option (such as `“`), which are inserted as their characters.
- Held keys that type nothing cannot be replayed faithfully, and applying them before the dictated text would be wrong. They are treated like this:
  - **Delete** without modifiers removes the last held character, as it would have on screen. With no held character left it does nothing; it never deletes dictated or earlier text.
  - **Return, keypad Enter and Tab** (without an active offer) are not applied, so nothing is sent early. Between held characters they become one space, so that two words typed around them are not joined.
  - **Everything else** (arrows, dead keys, Command and Control shortcuts) is not applied. Whether a letter typed after a dead key arrives with its accent is unverified; the letter itself is kept.
- Whenever a held key was not applied, the panel shows the notice `Some keys pressed during voice typing were not applied` after the text is in. A Delete that removed a held character does not count.
- If the dictation ends without an insert (nothing heard, an error, a late result, Esc), the held characters are still entered.
- **Focus change with characters held.** The phrase in progress is discarded as always, but the held characters are written into the field they were typed in, from `deactivateServer`, before the binding ends, and the word is then finished the way the controller finishes a word on deactivation today. They are never written into another client. Deactivation today writes the unfinished word as the Roman letters typed, so `ma` arrives as `ma`. If the app has already closed the field or quit, or the controller cannot verify that the client is the same one (its blocked-activation state), there is nowhere safe to write them; those are the only cases in which they are lost. That a host accepts this write during deactivation with several held characters is unverified (manual check 7.5).
- This covers only key-downs that macOS delivers to the input method. Keys the system or the app takes first (Command-Tab, and possibly menu shortcuts such as Command-V; which ones is unverified, manual check 7.15) never reach `handle`. Command-Tab ends the dictation through deactivation. A menu shortcut the app handles itself acts on the document while listening continues, and the next phrase goes in at the caret as it is then.

Turning the microphone off on a typing key is the core's rule for all desktops; doing the same for keys that type nothing is a Mac addition (M4).

A focus change discards the phrase in progress. The alternative, inserting into whichever client is active later, can put text in the wrong app. Nothing is copied to the clipboard as a fallback (the core forbids it).

### 3. The panel shows the words; the document is not touched until a phrase ends

The core allows partial text in the keyboard's own UI or as marked text "where the platform change decides that is safe". This change uses the panel only.

Why not marked text: marked text replaces a selection as soon as it is set, so Esc would have to restore the person's selected text; some apps ignore replacement ranges (the controller already carries guards for this); and a focus change with marked text outstanding leads to the `activationBlocked` state. With the panel, Esc and every failure leave the document, selection and undo history exactly as the last inserted phrase left them, by construction.

The panel is a borderless, non-activating `NSPanel` like `KeyHintStrip`, placed under the caret rectangle (re-read after each phrase), or at the bottom centre of the main screen when the app reports none. It never takes key focus. A timer polls `neptype_voice_session_partial` 4 times a second while a session is receiving audio. Contents while the microphone is on:

- A microphone symbol, a small `Beta` tag, and `⌥V Done · Esc Cancel`.
- `Listening…` until any text arrives for the current phrase; then `committed` in the normal text colour followed by `pending` dimmed, showing the last two lines (older text is cut from the front).
- While a phrase is being written the text line reads `Writing…`; the microphone symbol stays on because the microphone is still open.
- If no partial text ever arrives (M9), the line stays on `Listening…` and the microphone symbol shows the feed state (waiting for speech or speech in progress), so the person can see they are heard.

In Stopping the panel shows `Writing…` without the microphone symbol. A notice shows its message only.

The candidate panel and `ShortcutHints` are hidden while the voice panel is up. macOS also shows its own orange microphone indicator while the microphone is open; that is the system's and is not replaced.

VoiceOver: the panel posts an announcement when the microphone turns on and when it turns off, since the panel never takes focus.

No start or stop sound in this change.

### 4. Insertion: engine call, then one `insertText` per phrase in the bound client

When a session's `finish` returns text (`ok` or `limit`), on the main actor:

1. Check the client is still the bound one, secure input is off and `activationBlocked` is false. If not, discard the result and end the dictation. "Still bound" is tested without a sender, because this runs outside any InputMethodKit callback: the dictation keeps a counter that `deactivateServer`, `activateServer`, a key from a different sender and the blocked-activation path each advance, and the result is inserted only if the counter is what it was at start and the controller's `client()` is not nil. The insert goes to `client()` as read at that moment.
2. Read the text around the caret from the client (up to 64 characters before and after the selection, through `IMKTextInput`). Reading at this moment satisfies the core's stale-result rule, and it means the second phrase sees the first as its context, so the engine's spacing joins them correctly. Some hosts return no text or no selection (the controller already guards for them). There the first phrase of a dictation gets empty context, and each later phrase of the same dictation gets the previous phrase's inserted text as `before`, so phrases are still spaced from each other; the first phrase may then lack a leading space, which is accepted.
3. Call the engine's voice text function with the raw transcript, that context, the controller's current mode (0 Nepali + EN or 2 All Nepali; never 1) and the flags (Decision 12).
4. Insert `output` with a single `client.insertText(output, replacementRange: NSRange(location: NSNotFound, length: 0))`. If the engine returned NULL although the transcript is not blank, insert the transcript itself, unchanged, in the same single insert, and offer no `Tab: as heard`. The adapter reports NULL as its own result, so it cannot be mistaken for empty output.

That is the call the controller uses for every commit, so it replaces the current selection as typing does and the caret ends after the inserted text. **Unverified:** today every `insertText` in this controller runs inside `handle`, `commitComposition` or a menu action. An insert that arrives from another queue, with no callback in progress, is new here, and `DocumentProbe` cannot show whether a real host accepts it. The probe of task 1.3 showed it in TextEdit and in a text view of a separate test app. Safari, Chrome, Mail and Slack were not tried; manual check 7.4 covers them before the pull request is merged. If a common app ignores or misplaces such an insert, the design returns to spec review. The text goes where the caret is at that moment: if the person clicked elsewhere in the same field while speaking, it goes there.

Each phrase is its own insert. Whether the app then treats each phrase as its own undo step is the app's decision (M5): an app that joins consecutive typed inserts into one undo step may join phrases too. It is checked manually in the apps listed in tasks and reported; this change cannot force it.

After each insert the controller clears the per-word state (`stop`, `joined`, the engine session) and sets the same new-word boundary Return sets (`newWordAfterReturn`), so a letter typed next starts a new word and does not re-open or join the dictated one, also when the engine's output ends without a space. Dictated text is not recorded in `typedRoman` or `lastWord`: "Report a wrong word…" never offers dictated text.

**As heard.** When the engine result carries candidate 0, `Tab: as heard` is shown for 5 seconds in the voice panel: as a second line while the microphone is on, and as the panel's only line after it has turned off. It is not shown in the hint strip, which is hidden while the voice panel is up and hides itself when the app reports no caret rectangle. Where the host's text cannot be read, the checked `replace` cannot verify what it would swap, so no offer is shown there. An app that shares nothing may also say that it is empty, so when there is no text before the caret the offer is shown only if the app reports the caret right after the inserted phrase. Candidate 0 is the engine's insert text built from the unchanged transcript, spacing included; it is not the raw `finish` text, which has no spacing. Tab replaces the inserted phrase with candidate 0, and Tab again swaps back, with the same conditions and the same checked `replace` the full-stop swap uses today: within 5 seconds, caret still right after the inserted phrase, no modifier. The offer is for the latest phrase only and ends when the next phrase is inserted, on any other key, or when the client is deactivated. It works while the microphone is still on (Tab does not turn it off then) and after it has turned off.

### 5. Microphone permission belongs to the input method

- `scripts/build-input-source.sh` adds `NSMicrophoneUsageDescription` to the input method's `Info.plist`: `NepType voice typing (Beta) turns your speech into Nepali text on this Mac. Audio never leaves your Mac and is not saved.` The main app's `Info.plist` gets no such key.
- The input method is signed with `com.apple.security.device.audio-input` (Decision 9). Under hardened runtime, without it, macOS refuses the microphone without showing a prompt.
- On start the controller reads `AVCaptureDevice.authorizationStatus(for: .audio)`:
  - **Not determined:** call `requestAccess`. The system prompt appears. When it is answered, voice typing does **not** start by itself: the prompt can move focus, and recording should begin only from a deliberate key. On Allow the panel shows `Voice typing (Beta) is ready. Press Option-V to start.`
  - **Denied or restricted:** no recording. The panel shows `NepType can't use the microphone. Allow "NepType Nepali" in System Settings → Privacy & Security → Microphone.` The menu item becomes **Allow microphone for voice typing (Beta)…** and opens that settings pane (`x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone`).
  - **Authorized:** continue.
- Typing is unaffected in every case. NepType never asks at launch, at install or when the input source is selected.
- The practice screen asks through the same code, when the person clicks its microphone button (Decision 16). The request comes from the input method, so one answer covers the practice screen and voice typing in every app. After Allow or Don't Allow the screen shows the start or microphone-off state in place of the panel's notice.

Which process the prompt names: the input method is its own app bundle with its own identifier and is started by the system, not by the app being typed into, so the prompt and the System Settings entry are expected to name **NepType Nepali**, with the usage text above. In the probe (task 1.3, ad hoc signature) the prompt did appear for an `LSUIElement` input method and capture then worked. **Unverified:** the name it shows (manual check 7.2), and the same with a Developer ID signature under hardened runtime, checked before a release has voice typing on (task 1.5). If macOS attributes the request to the client app instead, or shows no prompt for an `LSUIElement` input method, this design does not work as written and the change returns to the spec stage. The core allows capture in a helper process; that would be the direction, but it is not designed here.

Local ad hoc builds: the ad hoc signature changes with every build, so macOS may ask again after each rebuild. That is a developer inconvenience only.

Permission is granted per bundle identifier and signing identity. This change does not rename `local.anup.inputmethod.NepType`; renaming it later would reset the grant.

No network entitlement or other entitlement is added.

### 6. Secure input, and what the Mac cannot know about a field

Before starting and before every insert, the controller reads `IsSecureEventInputEnabled()` (Carbon; `NepTypeInput` gains the import). When it is true, voice typing records and inserts nothing: no microphone, no Listening panel, no text. Because Option-V is still consumed, the panel shows the notice `Voice typing is off while secure input is on`, so the key is never a silent dead key. Secure input is system-wide: another app can hold it while the person types elsewhere, and the notice tells them why. While the microphone is on or a `finish` is outstanding it is read once a second, and a change to true ends the dictation with the same notice.

In practice macOS already switches a password field to a Roman layout, so Option-V usually never reaches NepType there. The explicit check covers the menu item and apps that turn secure keyboard entry on for a whole window (Terminal's Secure Keyboard Entry, password managers).

The core blocks voice typing in fields known to be secure or literal and lets a desktop input method offer it in fields of unknown kind, on a deliberate action only. On the Mac every field that is not under secure input is of unknown kind (M1).

The check is behind a small protocol so the self-check can drive it.

### 7. Capture and hand-off

- `AVAudioEngine`, input node, a tap in the hardware format, with a buffer of about 100 ms (inside the contract's 20 ms to 1 s). System voice processing is left at its default (not switched on).
- Each buffer is mixed down to one channel of 32-bit float.
- **Sample rate.** When the hardware rate is 16000, 44100 or 48000 Hz the sessions start at that rate and the library resamples, so the same recording gives the same text on every platform. For any other hardware rate (for example 24000 or 96000 Hz), an `AVAudioConverter` converts to 16000 Hz before feeding. The mixdown and conversion are one function from a buffer to samples, testable with generated audio and no microphone.
- **Configuration changes.** Opening the microphone on a Bluetooth headset switches it to call mode, which may make `AVAudioEngine` report a configuration change right after start (unverified; not seen with the built-in microphone, AirPods in manual check 7.9). A configuration change therefore does not end the dictation: the tap is reinstalled in the new format and audio continues, converted to the rate the current session was started with. The microphone turns off only when no input device remains.
- `feed` is called from the capture thread, as the contract allows (it only copies), and from one thread at a time: while held audio is being flushed into a new session, new capture buffers are appended to the same held queue, and live feeding resumes only when the queue is empty, so order is kept. The same held queue serves the gap between phrases and the first model load.
- `load` and `finish` run on one serial voice queue; results hop to the main actor, where the engine's voice text call and the insert happen. `cancel` is called from the main actor and may arrive while `finish` waits on the voice queue, which the contract allows. Nothing on the key path waits for audio or for the library.
- **One owner for the session.** Only the library wrapper holds the session pointer. Every `feed`, `partial`, `cancel` and `finish` enters the wrapper under a short lock that counts the calls in progress, makes the library call outside the lock, and leaves. Destroying happens on the voice queue, after `finish` has returned: it first closes the entry, so later calls get "no session" and never reach the library, waits until the count is zero, and then calls `neptype_voice_session_destroy`. The lock is never held across `finish`, so `cancel` from the main actor always gets through. A returned string is freed by the call that received it.
- **A `finish` that runs late.** After the 15 s limit and `cancel`, the library call may still be running. The session is destroyed only when it returns, and until then no new dictation or practice starts: Option-V and the menu item open no microphone and show the notice `Voice typing is still stopping. Try again in a moment.`, and a practice shows failed. If it never returns, voice typing stays that way until the input method restarts; typing is unaffected.
- The microphone is open only while the dictation is Listening. Every way of turning it off stops the engine and removes the tap before anything else, so the system indicator goes out at once.
- Audio exists only in memory. Nothing is written to disk, logs, crash reports, the clipboard or `UserDefaults`. Transcribed text is not logged.
- **Model load.** The model loads on first use, on the voice queue, from the path of `voice-model.bin` in the input method's own bundle. A session cannot start until the model is loaded, so audio captured during the load (budget 4 s) goes to the held queue and is fed in order once the first session starts. The person can start speaking as soon as the panel says Listening. If the person turns the microphone off before the load completes, Stopping waits for the load, feeds the held audio and then finishes.
- If load fails (missing file, not the pinned model, error code), the microphone closes, held audio is dropped and the panel shows `Voice typing isn't available. Reinstall NepType.`
- **Unload.** The model stays loaded after first use. The contract does not promise that unloading returns memory, and reloading costs up to 4 s.
- No input device: `No microphone found.`
- **A microphone that cannot be opened.** If an input device exists but capture cannot start (another app holds it, the sound system fails), or no audio buffer arrives within 3 s (an estimate; the built-in microphone took at most 0.32 s in the probe, AirPods are in manual check 7.9), the attempt ends: the engine is stopped, nothing is inserted, no session starts, and the notice is `Couldn't open the microphone. Check your Mac's sound settings, then try again.` The word finished in step 4 stays. If capture cannot be restarted after a configuration change, or gives no audio buffer within 3 s after it although there was sound before, that counts as losing the device: what was heard is written. In a practice the same failure is `mic_busy` or `no_sound` where macOS says which, otherwise `failed`.

**Reference device** for the core's budgets on Apple silicon (memory 100 MB, load 4 s, final text 1.5 s for 15 s of speech): a MacBook Pro with an M3 Pro and 18 GB, the Mac the maintainer has. The budgets are unverified on the Mac until measured on it (manual check 7.8).

**Slower Macs are not measured.** This Mac is faster and has more memory than many Macs NepType runs on, such as an M1 MacBook Air with 8 GB. Meeting the budgets on it says nothing certain about those Macs, so the pull request and the release notes name the Mac that was measured and say that slower ones were not.

Intel Macs get the same budgets, with one rule for the speed budget, decided by the maintainer: if 15 s of speech takes over 3 s to appear on a real Intel Mac, voice typing is turned off on Intel; between 1.5 s and 3 s it ships as Beta and the release notes say it is slower there; at 1.5 s or less it meets the budget. This is a release decision from a measurement, not a check on each person's Mac. It is held in one build value for the x86_64 slice; when it is off, Intel Macs show the "isn't available on this Mac" line of Decision 8 and the dylib is not bundled. No Intel Mac is available, so there is no Intel reference device and the rule cannot be applied yet. A hosted Intel Mac that shares its processor took 0.8 s and 1.8 s in two runs of the core's check: once over the 1.5 s goal, both under the 3 s cutoff. That is information only, not a measurement for this rule. The x86_64 slice is run under Rosetta on the reference Mac to show that it works (manual check 7.12); by the core's rule that never counts as a measurement of speed or memory. Until someone measures a real Intel Mac, the Intel budgets are unverified, voice typing ships on Intel as Beta, and the release notes say that speed and memory were not measured on a real Intel Mac.

Bluetooth headsets switch to their lower-quality call mode while the microphone is open. That is system behavior and is accepted.

### 8. Intel Macs: the x86_64 slice uses the bundled runtime library

`voice-typing-core` now treats Intel Macs as a supported target (its "Targets" table and Decision 3), so this change offers voice typing on both architectures. An earlier draft of this change left Intel Macs without voice typing; that is withdrawn.

**Findings (web research for this change on 2026-12-24, nothing downloaded or built by this change; the core has since inspected the wheel itself):**

- The public `cactus-compute/cactus` repository contains no engine source and no build scripts. The maintainers say so in its issues 118 and 189: the engine source is private and only binaries are published, under Apache-2.0. **Building the runtime from source for x86_64 is not possible.**
- The Hugging Face release (4.2.2) has a `macos-arm64` static library and no `macos-x86_64` folder.
- A prebuilt x86_64 macOS **dynamic** library is in a Python wheel of the same release (`cactus_runtime-4.2.2-py3-none-macosx_11_0_x86_64.whl`, about 873 KB). The core reports: `libcactus.dylib`, minimum macOS 11.0, depends only on the system libc++ and libSystem, exports the same C API. The vendor's supported-devices page lists Python on macOS as Apple silicon only, which contradicts the wheel list.
- **Verified since (core task 9.4 and its CI):** the dylib loads from a signed bundle under Rosetta and transcribes within 0.15 points of arm64's word error rate. It names itself `@rpath/libcactus.dylib`, arrives unsigned and depends only on the system libc++ and libSystem. **Not verified:** loading under hardened runtime with a Developer ID signature (task 1.5), and the budgets on a real Intel Mac.

**Where the dylib sits.** `NepType Input.app/Contents/Frameworks/libcactus.dylib`, one copy, in the nested input method only. `NepType.app` itself does not carry it. The file is x86_64 only; the arm64 slice of the input method never refers to it. It is copied from `build/voice-runtime/x86_64-apple-darwin/libcactus.dylib`, right after the fetch script has checked it against the core's manifest.

**How it is loaded.** As the core's contract says (M10):

1. When the input method starts, on both architectures and with no conditional code, it calls `neptype_voice_set_runtime_library` once with the absolute path `<its own bundle>/Contents/Frameworks/libcactus.dylib`, built from `Bundle.main.privateFrameworksURL`. The call only checks that the file exists and is readable; it loads nothing, so start-up and typing cost a file check and no more. On arm64 the call does nothing and returns 0. On x86_64 it returns `-8` when the file is missing, and voice typing is then not offered.
2. The input method never links against the dylib and never opens it. `Package.swift` gets no linker flag for the dylib, neither slice of `NepTypeInput` has a load command for it, and no `LC_RPATH` is added. So a missing, damaged or refused dylib cannot stop the input method from starting or typing.
3. The voice library opens it inside `neptype_voice_load_path`, on first use of voice typing, off the main thread. A file that cannot be opened makes load return `-8`: the panel shows the reinstall message and voice typing is not offered again until the input method restarts.
4. The path is always inside the running bundle. Nothing in the input method reads the path from a setting, an environment variable or the working directory.

Unverified until built: `dlopen` of a dylib signed with NepType's Developer ID from a hardened-runtime input method with library validation on (expected to pass because the Team ID matches) (task 1.5). With an ad hoc signature it opens (core task 9.4). A binary that `swift build` or `swift test` produces outside a bundle has no `Contents/Frameworks` and is not where the self-check runs (Decision 14).


**How the universal build stays universal:**

- The existing `scripts/build-apple-voice.sh macosx` builds the voice library for both Mac architectures and joins it into `build/voice-apple/macosx/libneptype_voice.a`. Each slice is one object in which only the `neptype_voice_` functions are visible. The crate's own `voice/target/release/libneptype_voice.a` must not be linked: its Rust symbols collide with the engine's.
- `shared/include/module.modulemap` gains a second module, `CNepTypeVoice`, for `neptype_voice.h`. When `NEPTYPE_VOICE=1`, `Package.swift` links `NepTypeInput` with the library named by `NEPTYPE_VOICE_LIBRARY`, by default `build/voice-apple/macosx/libneptype_voice.a`, and with `-lc++`. No other library or framework is needed for it (task 1.2). Decision 18 says what is compiled in each case; nothing in Swift depends on the architecture.
- Plain `swift build` and `swift test` leave voice typing out and need only the engine library, as today. `scripts/build.sh` builds every product of the package, so with voice typing on it builds the voice library before its first `swift build`. The input method cannot run its self-checks outside a bundle (it creates its `IMKServer` from the bundle identifier first), so `--voice-check` is run on a built `NepType Input.app` (Decision 14). Linux is unaffected.
- Verified (task 1.2): one Swift program that imports both C modules links with both static libraries and `-lc++` for arm64 and x86_64 at 13.0 without symbol collisions, and both slices load the model.
- `package-mac.sh` keeps building each architecture and joining with `lipo`. With voice typing on, both slices of `NepTypeInput` link the voice library.
- An Apple silicon Mac always runs the arm64 slice of the input method, so it never loads the dylib.

**When a build has voice typing but does not offer it.** Option-V is not handled (it types `√` as today) and the menu shows one disabled line saying why:

- **Voice typing (Beta) isn't available on this Mac** when the voice library reports it is not supported, or on Intel when voice typing is turned off there for speed (Decision 7).
- **Voice typing (Beta) needs macOS N or later** when the voice minimum has been raised above the macOS in use, with the version filled in (Decision 9).
- **Voice typing (Beta) isn't available. Reinstall NepType.** when the library is supported but the model file is missing, `neptype_voice_set_runtime_library` failed at start (x86_64 only), or a load in this process has failed.
- The English-mode line of Decision 1.
- **Voice typing (Beta) is off. Turn it on in NepType → Typing Settings.** when the person has switched it off (Decision 17). Where another line above also applies, that one is shown instead, because the switch would not help.

If the first load fails (`-4` for the model, `-8` for the runtime library, or any other code), the panel shows the reinstall message once and voice typing is not offered again until the input method restarts. The code is kept in memory and shown with the disabled menu line, so a bug report can quote it; it is not logged or sent. It is taken from the value `neptype_voice_load_path` returned and from `code` in the `finish` JSON. `neptype_voice_last_error_code()` is per thread and valid only until that thread's next call, and a serial dispatch queue does not pin a thread, so it is read only directly after a `session_start` that returned NULL, in the same block.

The model file is in the bundle once and serves both architectures. If voice typing is turned off on Intel for speed, Intel users download a model they cannot use; two separate downloads would avoid that but would double the release, notarization and Sparkle feed work, so that is rejected.

### 9. Signing and notarization

This applies to a build with voice typing. Without it the release is signed as today, and Decision 18 says what is checked instead.

- New file `platforms/mac/NepTypeInput.entitlements` with exactly one key: `com.apple.security.device.audio-input` = true. It holds no secret.
- `package-mac.sh` signs the input method with `--options runtime --timestamp --entitlements platforms/mac/NepTypeInput.entitlements`. The main app, Sparkle and the DMG are signed as today, with no entitlements. The app is signed without `--deep`, so the nested input method keeps its own signature and entitlement (as it keeps its stapled ticket today).
- Before submitting to the notary, the script checks and stops on any failure:
  - the input method's entitlements are exactly that one key;
  - the main app has no `audio-input` entitlement;
  - the input method's `Info.plist` has a non-empty `NSMicrophoneUsageDescription`;
  - `voice-model.bin` is in the input method's `Resources` and its SHA-256 equals the value in the core's manifest, read from the manifest at release time and written nowhere else;
  - the licence and notice files the core stages are in `Resources/Licenses/`;
  - `scripts/check-voice-library.py apple macosx` passes on the voice library that was linked;
  - `Contents/Frameworks/libcactus.dylib` is in the input method, is x86_64, declares a minimum macOS no higher than the voice minimum, depends only on system libraries, and carries a valid signature with the same Team ID as the input method;
  - the main app bundle outside the nested input method holds no copy of the dylib;
  - on the release Mac, running the built input method with `--voice-check --require-model` once as arm64 and once as x86_64 (`arch -x86_64`, under Rosetta) loads the bundled model through the real library in each slice, prints `neptype_voice_model_id()` and exits 0, and the two identifiers are equal.
- `audio-input` is an ordinary hardened-runtime entitlement: it needs no provisioning profile, and the notary service is expected to accept it (confirmed by the first notarized build, manual check 7.1).
- `build-input-source.sh` passes the same entitlements file to its ad hoc signature so local and release bundles are built the same way.
- The voice library itself is static. The one new piece of nested code is the x86_64 `libcactus.dylib`. `build-input-source.sh` has the fetch script check the staged file against the core's manifest, copies it into `Contents/Frameworks` and signs it ad hoc. The release script then signs that copy again with the same Developer ID identity, `--options runtime --timestamp` and no entitlements, before it signs the input method (inside out, as nested code must be). Signing replaces any signature the file came with and changes its hash, which is why the hash is compared before signing (M10). Hardened runtime's library validation stays on: no `disable-library-validation` entitlement is added, and the dylib passes because it carries the same Team ID.
- Notarization of a bundle that holds an x86_64-only dylib beside a universal executable is expected to pass and is unverified until the first notarized build (manual check 7.1).
- The existing check that both slices need at most macOS 13.0 stays, but it reads a value that comes from the build triple. The versions stamped on the objects of the voice library cannot be used either (M8). So the static library is checked by what it imports: `scripts/check-voice-library.py apple macosx` fails when either slice needs a system function that nobody has checked on the oldest systems. CI already runs it when the library changes, and `package-mac.sh` runs it before notarization. For the x86_64 dylib, which is copied as it is, `build-input-source.sh` stops when its declared minimum (11.0 today) is above the **voice minimum**: one build value, 13.0 today, also written into the input method's `Info.plist`.
- **If the library needs a newer macOS**, the maintainer has decided to raise the minimum for voice typing only. The voice minimum is then raised on purpose, the app and input method keep 13.0, and on an older macOS voice typing is not offered and the menu says which version it needs. This works as it stands for the x86_64 dylib, which is opened only on first use. For arm64 the runtime is linked into the input method itself: if that code needs a system symbol that macOS 13 lacks, the input method could fail to start there and typing would break. So before the voice minimum is raised, the built input method must be shown to start and type on macOS 13. If it does not, the arm64 runtime has to be opened at run time too (the release has a `macosx_11_0_arm64` wheel, not inspected), which is the core's change to make.
- With voice typing on, `package-mac.sh` stops at the start with a clear message when run on an Intel Mac, or on an Apple silicon Mac without Rosetta: the model-load check runs both slices, and only Apple silicon with Rosetta can run both. Rosetta is installed by the maintainer, never by the script.
- No signing key, certificate or profile is created, exported or committed by this change. The Sparkle key and Developer ID stay where they are.

### 10. Where the model lives, its name, download size and updates

- `build-input-source.sh` runs `scripts/fetch-voice-runtime.py --target aarch64-apple-darwin --target x86_64-apple-darwin`, which also stages the model (`build-apple-voice.sh` fetches without it). It then copies `build/voice-runtime/voice-model.bin` once to `NepType Input.app/Contents/Resources/voice-model.bin`, next to `neptype.pack`, and every file in `build/voice-runtime/licenses/` to `Resources/Licenses/`. The running input method reads `voice-model.bin` from its own bundle. `NepType.app` does not carry a second copy.
- **No Mac file names the model.** Swift code, scripts, the entitlements file, `Info.plist` and this change's spec refer only to `voice-model.bin`, to "the staged model" and to values read from the core's manifest at build time. Replacing the model is then a core change with no Mac change.
- **Model identifier.** `neptype_voice_model_id()` is shown as the tooltip of the voice menu item, so a person filing a bug can read it, and is written to `release.json`. It is not sent anywhere from the Mac (M2). Whether the system shows tooltips on an input method's menu is unverified (manual check 7.16); if it does not, the identifier and any load error code are shown as one disabled menu line under the voice items instead.
- The file is stored as it is (uncompressed, read-only inside the signed bundle), as the contract requires. The DMG's own compression does not change the installed file.
- It is covered by the input method's code signature, like the dictionary pack. `InputMethodInstaller` already verifies the signature and copies the whole bundle, and already replaces an installed copy when the version differs, so an app update brings the model with it. One version can be built with voice typing and without it, so a copy whose `NepTypeVoiceArchitectures` differs is replaced too.
- Sizes (estimates, not measured): the DMG grows by the size of the staged model, assuming it does not compress, which with the model pinned today takes it from about 118 MB to about 148 MB; each binary slice grows by the voice library, and the input method gains the x86_64 runtime library, about 1 MB (the wheel is about 873 KB). On disk the model exists twice after setup (nested in the app and in `~/Library/Input Methods/`), as the dictionary pack already does.
- The core allows the voice library and runtime at most 6 MB per architecture, without the model. On the Mac that is, for arm64, the growth of that slice of `NepTypeInput`, and for x86_64 the growth of its slice plus `libcactus.dylib`. The release build measures both against a build without the voice library and stops above 6 MB (task 2.9).
- Sparkle serves the whole DMG, so every update download grows by the same amount even when the model has not changed. Accepted for now; delta updates are out of scope.

### 11. The typing pad does not get voice typing here

The pad (`Sources/NepaliKeyboard`) is a separate app with its own text view and composer. The core gives typing pads their own route (the composer's `voice` action with `caret` and `selectionEnd`, `voiceRestore` in its response, and the `{"op":"voiceRestore"}` action), none of which this change uses, so the pad would need its own capture, its own microphone prompt for a second app identity, and the voice library linked into a second binary. The stated goal is voice typing in the system keyboard. The pad can follow as its own change once the input method version has been used. The maintainer has agreed to a later change.
The practice screen (Decision 16) is a window of the same app, but it only drives the input method: the app still has no capture, prompt or voice library of its own.

### 12. Two settings, both on by default

The engine call takes `flags`, and the platform stores the settings. The input method stores two booleans in its `UserDefaults` and shows them in the input menu as checkable items under the voice item, in the manner of the Nepali digits item:

- **Voice: English words in English** (`voiceEnglishWords`, flag bit 0, value 1)
- **Voice: numbers as digits** (`voiceNumbersAsDigits`, flag bit 1, value 2)

Both read as on when absent. A third bit comes from a setting the input method already has: **Nepali digits (१२३)**. Its effective value for the current mode (`NepaliDigitsPreference.shared.enabled(in:)`, which is false outside All Nepali) is passed as flag bit 2 (value 4), so dictated digits follow the same choice as typed digits. No new menu item is added for it. So the flags are 3 by default in Nepali + EN and 7 by default in All Nepali.

The two labels come from `shared/voice/strings.json`, shown after `Voice: `. The normalization spec also gives them Nepali labels (`अङ्ग्रेजी शब्द अङ्ग्रेजीमै`, `सङ्ख्या अङ्कमा`). The Mac input menu is English only today, so the menu shows the English labels; the Nepali labels are used wherever Mac text is written in Nepali (release notes). All three bits are passed on every engine call in both Nepali modes; what each does in which mode is the engine's business (`voice-text-normalization`). The items are shown wherever the voice item is shown. No other voice preference is added.

### 13. Beta label

Voice typing is called Beta everywhere the Mac introduces it or switches it on:

- the input menu item `Voice typing (Beta, Option-V)`, its denied form and every disabled form;
- the `Beta` tag in the panel while the microphone is on;
- the first-use notice `Voice typing (Beta) is ready. Press Option-V to start.`;
- the practice screen, in every state except success, and the Voice typing entry in Typing Settings;
- the microphone usage description shown in the system prompt;
- the Mac release notes for the release that adds it (GitHub release text and the Sparkle feed item), in English as "Beta" and in Nepali as "बिटा" where the text is Nepali.

The input method's interface is English today, so "बिटा" appears only in Nepali-language release text. The label is removed only by a later change.

### 14. Tests at the lowest useful level

- **The probes of task 1.3, and what was left for the finished feature.** They were planned as one gate before the controller integration, the real microphone and every screen. Those that ran passed; their results are in task 1.3. The inserts and field changes in Safari, Chrome, Mail and Slack, AirPods, the name in the prompt, the menu tooltip and a real click on the practice button were not probed. On 2026-12-26 the maintainer decided to build first and check these with the finished feature. They are manual checks 7.2, 7.4, 7.5, 7.9, 7.16 and 7.18, done before the pull request is merged. If one fails, the design returns to spec review, and part of the controller integration may have to be redone. The tooltip is the exception: its fallback is in Decision 10.
- The dictation is written against four small protocols: the voice library (the C ABI), the audio source, the permission reader and the secure-input reader. Production uses the real ones; the tests use fakes and a fake clock. The dictation logic is in the target `VoiceDictation`, so its own tests run in a plain `swift test`.
- A new `--voice-check` self-check in the input method binary, in the style of `--mode-menu-check`, drives the controller with `DocumentProbe` and the fakes and prints one line per check. It needs no microphone, no model and no permission, so it runs in CI and covers the supported case, the unsupported case, the missing runtime library file and a load that returns the runtime error (the fake library can report supported 0 and can fail to load).
- `--voice-check --require-model` additionally loads the bundled model through the real library and prints the model identifier. It runs on the release Mac for both slices (Decision 9), not in CI.
- The mixdown and conversion function is checked with generated buffers at 48000, 44100, 16000 and 96000 Hz.
- The Swift adapter for the engine's voice text call gets tests in `Tests/NepaliCoreTests`, run by `swift test`.
- A glue test feeds one of the core's recorded fixtures through the production library wrapper (no microphone), once per architecture (the x86_64 slice under Rosetta or on an Intel Mac, from inside a built bundle so the dylib is found), and compares the raw text with the core fixture runner's result for the same clip.
- A script test fails if any Mac source or script contains the model's name, size or hash (OpenSpec files are outside it, as in the core's own check) (the values are read from the core's manifest, so the test needs no list of its own).
- The practice screen's states are driven in the app's existing smoke test with a fake input method, and the input method's side in `--voice-check` with a fake app client. A test records every message both sides send and fails if one holds anything but a known word and the number.
- **Nothing is stored.** A check runs a dictation and a practice with a known transcript and known audio, then searches the preferences of both processes, the app's draft and support folders, the clipboard and the captured log output, and fails if the text, the audio or a start mark is in any of them.
- **Races.** A test drives the library wrapper from three threads with a fake library that fails on any call after `destroy` or during a second session, built with the thread sanitizer.
- The core's link-time, offline and no-files checks are run against the voice library as linked for the Mac.
- `--voice-check` runs on a built bundle, `build/NepType Input.app`, in the Mac job of `.github/workflows/shared-engine.yml` (which already runs `scripts/build.sh`, and now also runs when a voice input changes, task 2.10) and in `scripts/verify-local.sh` (which gains that build step if it has none). It cannot run on the bare binary that `swift test` leaves behind: the input method force-unwraps `Bundle.main.bundleIdentifier` to create its `IMKServer` before the existing checks run.
- `--voice-check --require-model` is handled before the `IMKServer` is created and exits there. It needs no controller, and on the release Mac the maintainer's installed input method is usually already running under the same connection name.
- What needs a real microphone, a real permission prompt, real apps and a notarized build is manual and listed in tasks.

### 15. Privacy policy and shared wording

The Mac is the first platform to ship voice typing, so this change carries the first part of the core's policy edit: a voice typing section in `landing-page/legal-pages.mjs`, in English and Nepali. It says that speech is turned into text on the device, that audio is not stored and is not sent anywhere, that the speech model ships with the app, that the microphone is used only while voice typing is active, and that voice typing is a beta feature. It names the Mac, because no other platform has the feature yet; later platforms add their names.

The Mac sends no voice event, so this change adds no analytics sentence and rewords none of the existing ones. The first app that sends the event (planned: Android) does that. **When it is published:** with the first Mac release that has voice typing on, not on merge. The section is written now but `landing-page/legal-pages.mjs` leaves it out while one constant beside it, `macVoicePublished`, is false. As a step of that release, one commit sets it to true and changes the policy's "Updated" line, and the website is deployed just before the download is made public (the core wants the section there before the release; a merge alone never deploys the site). When the release is then listed in `landing-page/mac-release.json`, `voiceTyping` is copied there from `release.json`, which always has it, as true or false. This change adds `"voiceTyping": false` for the release listed today. A website test fails when the field is missing or is not true or false, and when it is true while the section is hidden, so the update feed cannot offer voice typing without the policy. Later releases leave the constant true. The existing section "The Mac and Windows apps", which says the desktop typing pads work "without accounts or telemetry", stays as it is and stays true.

The maintainer approves the final text in the pull request. The website's tests are extended for the new section.

The Beta label and the texts of the practice screen and the settings entry are taken from `shared/voice/strings.json` at build time or copied from it, with a script test that fails when the Mac's wording differs after the placeholders are filled in (task 6.8).

**About text.** `aboutAction` in `Sources/NepaliKeyboard/main.swift` says "No network requests" although the app checks for updates, and "System-wide input-method integration is not included" although the app installs the input method. Neither error comes from voice typing; the core gives the first to this change, and the second is in the same text. The new wording:

> A Nepali typing pad and keyboard for the Mac. Version …
>
> Typing and voice typing (Beta) work on this Mac. NepType never sends what you type or say. If you report a wrong word, you see the report and send it yourself. The app uses the internet only to check for and download updates. No accounts, analytics or global keyboard monitoring.
>
> Keyboard setup adds NepType to the input menu, so you can type in other apps.

"and voice typing (Beta)" and "or say" are left out where voice typing cannot run and in a build without it. The first paragraph of `README.md` has the same network error; it changes only with the maintainer's approval of that file by name (task 8.6). The "no model downloads" statements stay true.

### 16. The practice screen: the app shows it, the input method listens

**Where it fits.** The Mac app has two separate setup steps today: the "Get started with NepType" alert on first launch (`guideAction`, shown once through `neptypePadGuideSeen`), and Keyboard setup, which the person opens (`keyboardSetupAction`). Together they are the Mac's first-run guide. The practice screen is the last step of Keyboard setup: it opens after the "NepType keyboard is on" (or "added") alert is closed.

- It is not in the "Get started" alert, because no input method is installed at that point. That alert says nothing about voice typing, and neither do the Keyboard setup alerts.
- When Keyboard setup ends as `.selected` or `.enabled`, the screen opens at once. When it ends as `.pending` or `.needsSignIn`, macOS cannot use the keyboard yet: the screen is remembered (`neptypeVoicePracticePending`, cleared when it is shown) and opens once, the next time the person opens the app with the keyboard ready. It does not open at a quiet start at login.
- It opens by itself once. `neptypeVoicePracticeSeen`, set when it is shown, governs only that; it never stops a screen the person asked for. An app update never opens it. People who set the keyboard up earlier find it in Typing Settings.
- From Typing Settings, **Practice voice typing** opens the same window. If the keyboard is not installed or not enabled, it opens Keyboard setup first, which then ends in the practice screen even if it has been seen before.
- The other ends of Keyboard setup: **Open Keyboard Settings** in the first alert means the person adds the keyboard by hand, so the screen is remembered as for `.pending`. **Done** in the first alert, or a failed installation, means the keyboard was not added: no screen opens, nothing is remembered, and a request that came from Typing Settings is dropped. A second run of Keyboard setup from the pad opens no screen that has been seen.

It is an ordinary, non-modal window in the app's own dark style. `NSAlert.runModal`, which the other steps use, is unsuitable: the screen changes state, and whether an input method can write into a modal alert is unverified. The iPhone's Full Access line and its settings button do not apply. The layout and its status are under **Size** below.

**Why the input method listens.**

| | App listens | Input method listens (chosen) |
| --- | --- | --- |
| Microphone permission | macOS grants it per app, so the app's grant would not cover the input method and the person would be asked twice | Asked once, by the process that needs it |
| Voice library, model, entitlement | A second binary with the library, and the app's own entitlement | Nothing new in the app |
| What is practised | A copy of the feature | The real path, insertion included |
| Before the keyboard is installed | Works | Does not; hence the position after Keyboard setup |

**The text box.** "Your words appear here" is a plain text view in the practice window and keeps keyboard focus. The input method inserts the phrase into it with the same `insertText` as in any app.

- **It never passes a key to the input method.** The window handles every key itself: Option-V is a click on the microphone button, Esc cancels, and during a try any other key stops it as `stop` does and types nothing. With no try running, Tab moves between the controls, Space and Return work the one that has focus, and other keys do nothing. So typed text can never arrive as an insert, and a dictated `insertText` need not be told apart from a typed one.
- It accepts one insert per try, and only while a try is running. Marked text, paste, drop and services are refused. An insert the person makes by another deliberate route during a try (the Character Viewer, macOS Dictation) cannot be told apart and would be shown as the result; it goes nowhere else.
- Spelling correction and text replacement are off, so it shows exactly what the engine returned. It is emptied at each try and when the window closes. It has no undo history, is excluded from window restoration, and has nothing to do with the pad's text, its draft or its composer.

**Messages.** The app and the input method talk through macOS distributed notifications, delivered immediately. Neither is sandboxed, so no entitlement is needed (the probe of task 1.3 got an answer 0.3 s after the start, launch excluded).

- App to input method: `start`, `stop`, `end`, and `check`, which asks only for the permission and load state.
- Input method to app: one state word (`ready`, `asking`, `starting`, `listening`, `hearing`, `writing`, `text`, `nothing`, `denied`, `unavailable`, `failed`, `cancelled`), or one word for a cause the person can put right (`no_mic`, `mic_lost`, `mic_busy`, `no_sound`, `low_memory`, `secure`).
- Each message carries the number of the try, random and new at each click, so late messages from an earlier try are ignored.
- **Any program in the login session can read or send such messages. So they never carry audio, transcript, text or an error code, and none of them can open the microphone.** A forged `stop` or `end` can only close it. A forged state word can only make the screen show a wrong state; success also needs the insert.

**The proof of the click.** A `start` message is only a hint to look. The microphone opens for a practice only when all of this holds, read by the input method itself:

1. **The box holds a start mark.** At the click the app puts into the empty box a fixed prefix, the number of the try and a 128-bit random value. The mark is not drawn and is hidden from VoiceOver. The input method reads the active client's whole text through `IMKTextInput`; it must be exactly one mark. It takes the number of the try from the mark, not from the message, and accepts each mark once. The random value is never in a notification or a log.
2. **The client is the NepType app.** Its bundle identifier is the one the build wrote into the input method's `Info.plist` (it is `com.neptype.mac` in a release and `local.anup.neptype.prototype` in a local build), and the app in front has that identifier and is signed with the input method's own Team ID. Without the signature check a program that claims NepType's identifier could show its own box with a mark in it. An ad hoc local build has no Team ID, so there only the identifier is checked.

Another program cannot write into the box unless the person has given it control of their Mac (Accessibility), and then it could click the button as well. If the pad is the active client, or the window is open with no click, there is no mark and nothing starts. The app removes the mark at the first answer, on leaving, on losing focus and after 5 seconds.

Practice mode belongs to that one try. Any dictation that did not start from an accepted mark is an ordinary one and always shows the voice panel, whatever messages were sent. So listening without the panel happens only after a click, with the practice screen showing it.

Verified: a program without entitlements can read the identifier and Team ID of the app in front with `SecCode`. Also shown by the probe (task 1.3): the input method read the box's whole text from a notification callback. If the mark cannot be read in the finished feature, the option to try next is that the app hands an Option-V key event to the box's own input context at the click, so that the start arrives through `handle` like any key; that is not tested either, and choosing it returns to the spec.

**One try.**

1. Click on the microphone button, or Option-V. The app puts focus in the text box. If NepType Nepali is not the current input source, the app notes the current one, selects NepType Nepali, and selects the noted one again when the window closes. Today `InputMethodInstaller.activate` only installs, enables and selects in one go, so this change adds a function that only selects. The control is busy (getting ready). Before this first click the app sends nothing at all.
2. The app writes the mark and sends `start` with the number of the try, again every 0.25 s until the first answer, for at most 5 s. So a `start` sent while the input method is still being launched or selected is not lost. The input method ignores a `start` while the box is not yet its active client, and a repeat for a try it has already accepted. It answers an accepted one at once with `asking`, `starting` or a result. It checks the same start conditions as always, except that English mode does not stop it, and there is no word to finish. If permission is undecided, macOS asks; afterwards the screen is in the start or microphone-off state and the person clicks again, as Decision 5 requires.
3. Listening is shown once capture runs. As in any dictation, capture runs while the model loads and what is said meanwhile is kept, so on a slow first load the person can speak at once and the wait shows as writing.
4. The first phrase ends the practice: on the 2.0 s pause, a second click, Option-V, another key or any limit, the microphone turns off, and no new session starts.
5. The engine gets Nepali + EN (mode 0) with empty context and the stored voice settings. The mode of the controller, the mode kept for the app and the saved Nepali mode are neither used nor changed.
6. Success is shown when `text` has arrived and the box holds the insert.

The floating voice panel, its notices and the `Tab: as heard` offer are not used in practice: the screen shows the state. The macOS microphone indicator appears as always. Esc cancels the try (`end`) and returns to start. Any other key stops it, and its character is dropped, because the box takes none.

**How each state reaches the screen.** The app decides nothing about the dictation; it shows a state when the word for it arrives.

| Screen state | Set by |
| --- | --- |
| Start | The app when the window opens, on Try again, and on `ready` or `cancelled` |
| Getting ready | The app itself at the click, before any answer; kept on `asking` (the macOS prompt is open) and `starting` |
| Listening | `listening`, sent only after the first captured audio buffer has arrived; `hearing` moves the level bars while speech is heard |
| Writing | `writing`, sent when the microphone has closed and the text is not there yet, also while a first load is still running |
| Success | `text`, together with the insert in the box |
| Nothing heard | `nothing` |
| Microphone off | `denied` |
| Unavailable | `unavailable` |
| Failed | `failed` or a cause word, or the app itself when an answer or the insert does not arrive in time |

**What each result shows:**

| Input method reports | Screen |
| --- | --- |
| `no_speech`, or 8 s without speech | Nothing heard, with the computer tip; the control tries again |
| Permission denied or restricted | Microphone off; **Open System Settings** opens Privacy & Security → Microphone. When the window becomes active again the app sends `check`, and shows start on `ready` |
| Load failed, now or earlier in this process | Unavailable; no other try until the input method restarts |
| Microphone lost while listening | As in any dictation, the phrase is finished: success when it has text, otherwise failed with the `mic_lost` title and tip |
| No microphone, microphone in use, no sound system, too little memory, secure input held by another app | Failed, with the shared title and tip for that cause; the control tries again. Which of these macOS lets the input method tell apart is unverified; one it cannot tell is sent as `failed` |
| macOS does not switch to the keyboard (seen by the app) | Failed, with the shared keyboard title and tip |
| An error after loading, or a result over 15 s late | Failed, `That didn't work`; the control tries again |
| Model still loading 15 s after listening ended | Failed; the load goes on, and the next try uses it |
| No answer within 5 s, or `text` without an insert within 2 s | Failed; the control tries again |
| Focus lost or another app in front | Cancelled; the screen returns to start |

macOS may ask to quit **NepType Nepali** when its microphone access is changed in System Settings (unverified; manual check 7.18). The app then sends `check` every 0.25 s, for at most 5 s each time the window becomes active, until the restarted input method answers; if none comes it shows start, and the next click finds out.

**Wording.** From the shared list, with the Mac's parts: device `Mac`; press `Click`; settings and microphone path `System Settings`; microphone app and keyboard `NepType Nepali`; how to start `Select NepType Nepali, then press Option-V and speak.` The Mac app has no Nepali interface, so it shows the English texts. In success the button is **Next** in setup and **Done** when the screen was opened from Typing Settings. In the unavailable state the line "Click the microphone and speak." is left out, because there is no microphone button.

**Size.** The window is 480 × 468 points with its 32-point title bar, so its content is 480 × 436, and it can be made as narrow as 420; both fit every state with three lines of recognised text. Longer text scrolls inside the box. The mockup is the canvas "NepType voice typing: Mac". **Status: approved by the maintainer as drawn.**

**Leaving.** **Not now** and closing the window work in every state before success, **Next** or **Done** after it. The app sends `end` and takes focus out of the box; the input method cancels and closes the microphone. Losing the client does the same, so a lost message or a crash of the app cannot leave the microphone on. If the person never clicked the button, nothing was sent, asked, loaded or selected.

**Where it is left out.** The app does not link the voice library, so it cannot ask `neptype_voice_supported()`. The build writes into the input method's `Info.plist` which architectures have voice typing (not Intel when it is turned off there for speed) beside the voice minimum. The app reads both, checks that `voice-model.bin` and, on Intel, `libcactus.dylib` are in the bundle it carries, and otherwise shows neither the screen nor the settings entry.

### 17. The on/off switch

The approved settings have a **Voice typing** entry with the Beta label, a switch and **Practice voice typing**. The Mac app has no settings window; the entry goes in the Typing Settings popover (`showModeInfo`), opened from the pad or with **Typing Settings…** in the app menu. This replaces the earlier decision to ship without an off switch.

- One Boolean in the preferences domain both processes already share (`app.neptype.shared`, as `MacNepaliDigits` uses). On when absent.
- The input method reads it when Option-V is pressed, when the menu opens and once a second while the microphone is on.
- Off: Option-V is not handled and types `√`, the menu shows the disabled line of Decision 8 and hides the two voice settings, and **Practice voice typing** is hidden. Setup does not show the practice screen either.
- Switching it off during a dictation ends it the way Option-V does, so what was being said is still written.
- The two voice settings of Decision 12 stay in the input menu.

### 18. Voice typing is a build choice, and releases have it by default

The maintainer decided that public Mac releases have voice typing, as Beta, and that they test each build before it is public. For the Mac the 70% mark is therefore a goal (`openspec/specs/voice-quality`); what a public Mac release needs instead is in that spec. A release can still leave voice typing out, for example if a fault is found late. So one value decides: `NEPTYPE_VOICE`, `1` for on and `0` for off.

- **Defaults.** `Package.swift` reads only `1` as on, so plain SwiftPM commands leave it out. `scripts/build.sh`, `scripts/build-input-source.sh` (local builds and CI) and `scripts/package-mac.sh` (releases) turn it on when the value is unset; `package-mac.sh` passes the value on to the other two. The scripts stop on any other value, and `package-mac.sh` prints which form it builds.
- **What is compiled.** The dictation logic, the practice messages and the on/off value are in a Swift target, `VoiceDictation`, with no C dependency. SwiftPM always builds and tests it on a Mac. Only with voice typing on do the two apps depend on it, get the Swift condition `NEPTYPE_VOICE`, and does `NepTypeInput` link the voice library. The adapter to the C library, the capture and the hook-up in both apps are inside `#if NEPTYPE_VOICE`. No stub library is needed.
- **A build without it** has no model, runtime library, linked voice code, voice licence files, microphone entitlement or usage text, no voice keys in `Info.plist`, no menu line (not even a disabled one), no practice screen, no Typing Settings entry and no mention in the About text. Option-V types its usual character.
- **Release checks** follow the value. On: the checks of Decision 9. Off: the script stops if the bundle holds any of the above files, keys or entitlements. `release.json` always records `voiceTyping`, as true or false.
- **Before a release is public** (task 8.7, the maintainer's step): their go-ahead after testing that exact signed build, the accuracy check no worse than the baseline with nothing written from silence or noise, the Developer ID checks (task 1.5 and group 7), and the approved release notes and policy text. The pinned runtime comes with its own Apache-2.0 licence, which the input method carries beside the model's licence and notice; the release script stops if one is missing.

## Risks / Trade-offs

- [The permission prompt is attributed to the client app, or does not appear for an `LSUIElement` input method] → The prompt appeared on a throwaway ad hoc signed build (task 1.3); the name is manual check 7.2 and a Developer ID signature task 1.5. If it fails, stop and return to the spec.
- [The voice library needs a macOS newer than 13.0] → Caught by the core's import check (Decision 9) and tried on macOS 13 in manual check 7.11. The minimum is then raised for voice typing only, after showing that the input method still starts on macOS 13 (Decision 9).
- [An untested build with voice typing reaches the public] → Merging and building publish nothing. The maintainer tests the signed build first, a rebuild needs a new test (`openspec/specs/voice-quality`), and the website cannot list the release while the privacy section is hidden (Decision 15).
- [English words are often wrong on the Mac] → It is labelled Beta, the words as heard are one key away, and the measured score is reported even below the goal.
- [The hardened runtime treats the microphone or the dylib differently from an ad hoc build] → Ad hoc results are not counted for it; task 1.5 and the Developer ID checks of group 7 come before a release has voice typing on.
- [Model load or transcription makes typing stutter] → All voice work is off the main thread and nothing loads until first use. A manual check types right after a dictation and during the first load.
- [Memory: up to 100 MB stays in a process that lives all day once voice typing has been used] → Stated; measured on the reference Mac.
- [Phrases are joined into one undo step by some apps, or joined with typing before them] → Host-controlled (M5); manual checks record what each app does; the pull request reports it.
- [A phrase arrives after the person moved the caret] → It goes in at the caret as it is then, with context re-read; this is how typing behaves.
- [A key that types nothing, pressed while speaking, is not applied] → Deliberate (Decision 2), with a notice. Every typed character is kept.
- [Characters typed just before the field goes away are lost] → Only when there is no field left, or it cannot be verified (Decision 2).
- [Choosing the menu item to turn voice typing off may itself deactivate the client and discard the phrase in progress] → Unverified; manual check 7.16. If it does, the menu item only starts voice typing and the panel's keys end it.
- [Losing Option-V (`√`) in Nepali modes] → Same trade as Option-Z. Option-Shift-V is left alone. Accepted by the maintainer, and the switch in Typing Settings gives it back.
- [Words or characters land in a second field of the same app, when macOS does not report the move] → Unverified and not preventable without a call from macOS (M12). Manual check 7.5, before the merge; the maintainer decides if a common app is affected.
- [Spoken words lost on a focus change] → Deliberate (Decision 2). Only the phrase in progress is lost; the panel says voice typing stopped.
- [No usage numbers from the Mac] → Accepted (M2); the Mac has no analytics and this change does not introduce any.
- [The Intel route has not run under hardened runtime] → It passed in an ad hoc signed bundle under Rosetta (core task 9.4); task 1.5 repeats it with a Developer ID signature.
- [A third-party dylib is loaded inside the input method] → Pinned by hash in the core's manifest, signed with NepType's own identity, library validation left on, loaded only from the bundle, never fetched at run time; the release script checks its architecture, minimum macOS, dependencies and signature before notarization.
- [A missing or refused dylib could stop the input method from starting] → It cannot: the input method has no load command for it and the voice library opens it only on first use (Decision 8). A script test checks both slices for a load command, `--voice-check` covers a failed `set_runtime_library` with a fake, and manual check 7.12 removes the real file.
- [Voice typing can be started in an email, URL or code field, or in a password field whose app does not turn on secure input] → Accepted by the core and the maintainer for desktops, because it starts only on a deliberate action (M1).
- [A noisy room keeps the microphone on] → The core's rules end the dictation after a `limit` or `no_speech` session and in any case after 5 minutes.
- [Speed and memory on Intel Macs are unknown, and no Intel Mac is available] → Ships there as Beta with release notes that say so. The 3-second rule applies once someone measures a real Intel Mac (Decision 7).
- [Slower Apple silicon Macs may miss the budgets] → Not measured; the pull request and release notes say so (Decision 7).
- [The release script needs Rosetta to check the x86_64 slice, and a later macOS may no longer offer it] → Unverified which version. The script stops with a message instead of skipping the check, so releases would have to be built on a macOS that still has Rosetta.
- [The core contract changes again] → Task 1.1 re-reads the main specs; the list of what this change takes from it is explicit.
- [Messages between the app and the input method do not arrive, or an insert into the app's own window fails] → Both worked in the probe (task 1.3). If they fail in use, the screen shows failed and setup still goes on.
- [Another program reads or forges a practice message] → Messages hold no text or audio, and no message can open the microphone: that needs a one-time mark that the app puts in the box at the click, in the genuine app (Decision 16). The probe refused a start from a third program with TextEdit as the client (task 1.3); the pad as the client and the open window with no click are covered by `--voice-check` (task 6.9).
- [Practice changes the person's input source] → Only after a click on the microphone, and it is changed back on leaving.
- [Many people skip Keyboard setup or must sign out first, and never see the screen] → It opens once later when the keyboard is ready, and stays in Typing Settings.

## Migration Plan

- Merging publishes nothing. The next release made with `package-mac.sh` has voice typing, labelled Beta, unless it is run with `NEPTYPE_VOICE=0` (Decision 18). Existing users get it through Sparkle; `InputMethodInstaller` refreshes the installed input method because its version changes.
- Nothing is migrated. Three new preferences (the switch and the two voice settings) are read as on when absent.
- An update does not open the practice screen by itself.
- The first time a person presses Option-V in a Nepali mode they see the microphone prompt.
- Rollback: make the next release with `NEPTYPE_VOICE=0`. Option-V then types `√` again and nothing in the app or the input menu mentions voice typing. A granted microphone permission stays in System Settings and is harmless.

## Decided by the maintainer (2026-12-24)

- Option-V is the shortcut. Losing `√` in the Nepali modes is accepted. The first answer was to ship without an off switch; the settings design approved later the same day has one (Decision 17).
- The model ships with the app, with no separate download.
- Setup has one voice screen, for practising, which can be skipped. Its states, wording and Mac layout are approved, the layout as drawn in the mockup (Decision 16).
- A typing key turns the microphone off and its characters are entered after the last phrase. No typed character may be lost.
- Voice typing may be used in fields of unknown kind, from the shortcut or the menu item only. Secure input stays blocked. (The practice screen approved later adds its own microphone button, which writes only into that screen.)
- No analytics on the Mac.
- Some apps may join phrases into one undo step.
- The typing pad gets voice typing in a later change.
- The larger update download is accepted, including for Intel users.
- If the voice library needs a macOS newer than 13.0, the minimum is raised for voice typing only.
- The model stays loaded after first use.
- In English mode a line of text pointing to macOS Dictation is enough.
- On Intel, voice typing is turned off only if 15 s of speech takes over 3 s to appear. Between 1.5 s and 3 s it ships as Beta and the release notes say so.
- A dictation ends after 5 minutes, and what was being said is inserted.
- The Mac ships first and carries the voice typing section of the privacy policy, without the analytics sentences.
- The Apple silicon reference device is a MacBook Pro with an M3 Pro and 18 GB. Slower Macs are not measured.
- No Intel Mac is available. The Intel build is run under Rosetta to prove it works and ships as Beta, with release notes that say speed and memory were not measured on a real Intel Mac.

## Open Questions

None for the maintainer. Facts still to be checked are marked unverified where they appear and have a task.
