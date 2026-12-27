# Design

## Context

This is the Android part of on-device voice typing. The parent change
`voice-typing-core` owns the model, the Cactus runtime, the voice library
`neptype_voice` and its C ABI, the voice gate, the engine's transcript processing and the
insertion and privacy rules. This design was written against the "Platform contract"
section of the parent's design (now archived at
`openspec/changes/archive/2026-12-25-voice-typing-core/design.md`), including its Decision 11
(replaceable model), Decision 12 (analytics) and "Decided by the maintainer", as they
stood on 2026-12-24 after the parent's second spec review, and against the change
`voice-text-normalization`.

What the Android code looks like today (read for this change):

- The keyboard is `ime/NepTypeInputMethodService.kt`, a direct-boot aware input method
  service. Its settings live in device-protected preferences.
- The top bar is already built from one immutable state: `BarInputs` →
  `BarStateComposer.compose` → `BarState` → `BarLayout` slots that drawing, touch and
  TalkBack share (`BarState.kt`, `BarLayout.kt`). The change `android-keyboard-top-bar`
  that specifies it is archived, and its spec is
  `openspec/specs/android-keyboard-top-bar/spec.md`. The bar has a left mode chip, a content area and a reserved 44dp right
  action area holding overflow or Settings. An emoji can already take a trailing slot of
  the content area.
- A literal field (`requiresLiteralInput`: password, email, URL, number, any non-text
  class, `TYPE_NULL`, and the app's own Roman box) gets a static `English` label and no
  controls.
- The emoji and settings panels cover the bar and the keys (`barCovered`).
- The bottom row is `?123`, comma, optional globe, emoji, Space, full stop, Return.
- The manifest has `INTERNET`, `ACCESS_NETWORK_STATE` and `VIBRATE` only. `AnalyticsTest` scans the
  `ime` and `core` sources for network and analytics words.
- Native code: `scripts/build-android-engine.py` builds `libNepTypeEngine.so` per ABI
  into `app/build/generated/shared-jni`; CMake builds `libneptype_jni.so` from
  `shared/cpp/neptype_jni.cpp`; `core/SharedEngine.java` is the Java side.
- The dictionary is an install-time asset pack, stored uncompressed and mapped by file
  descriptor in `NepTypeApplication.onCreate`.
- minSdk 28, targetSdk 36, ABIs `arm64-v8a`, `armeabi-v7a`, `x86_64`. The README gives
  the arm64 download as about 141 MB against a 200 MB Play limit.

Facts from the parent change that shape this design:

- Cactus is closed source, process-global and has no unload call. The parent states
  there is "no verified way to give that memory back short of ending the process", with
  a budget of 100 MB of extra resident memory during a session.
- The voice library is a stub on `x86_64` (`neptype_voice_supported() == 0`).
- `feed` returns a state: waiting for speech, speech in progress, end of speech (2.0 s
  of silence after speech), length limit (120 s). `finish` returns a status and the raw
  transcript. Partial text is display-only.
- Dictation is continuous and built from sessions: at end of speech the platform
  finishes, inserts that phrase as its own edit and starts the next session with the
  microphone still open. The microphone goes off on a second tap or a cancel, after 8 s
  of a session with no speech, after a session that finishes as `no_speech`, `limit` or
  `error` (a `limit` phrase is inserted first), when the field or app changes, and in
  any case 5 minutes after the dictation started.
- The text to insert comes from
  `neptype_engine_voice_text(raw, before, after, mode, flags)`; its first candidate is
  the unchanged transcript when the two differ. Flag bit 0 is "English words in
  English", bit 1 "Numbers as digits"; their rules are the separate change
  `voice-text-normalization` and the engine ignores the bits until it lands. Bit 2
  (value 4) writes digits as ०–९ in All Nepali mode; the platform passes its effective
  Nepali digits setting there.
- NepType's mic key is not shown in English mode.
- Voice typing is labelled "Beta" (Nepali "बिटा") wherever it is introduced, described
  or switched on.
- The model is a replaceable part: frontends package the staged file as
  `voice-model.bin` and never name the model, its size or its hash.
  `neptype_voice_model_id()` gives its identifier.
- One content-free `voice_dictation` event per dictation (one microphone-on period),
  under the consent the platform already has. Its fields and values are in
  `shared/voice/analytics-schema.json`; the Beta label words are in
  `shared/voice/strings.json`.
- `cancel` may be called from another thread while `finish` waits.
- `finish` JSON carries an error `code`; `neptype_voice_last_error_code()` gives the
  code of the last failure.
- `neptype_voice_set_runtime_library` exists for targets that ship a Cactus shared
  library. Android is not one of them (see Decision 4).
- The mic key is hidden after a load failure at least until the process that loads the
  model restarts, and is never shown in a
  field the platform cannot classify as ordinary text.
- The privacy policy edit comes in two parts: the voice typing section with the first
  platform to ship a mic key (planned: the Mac), and the analytics sentences with the
  first app that sends the event (planned: Android).
- The engine ABI is 4 now, and the JNI adapter already accepts 3 or later.
- Model load is budgeted at 4 s and must be lazy.

## Goals / Non-Goals

**Goals:**

- A mic key in the place Gboard has it, that does not move while people type, and a bar
  that is unchanged wherever the key is not shown.
- A permission flow that works from an input method service, including the state where
  Android no longer shows its dialog.
- Voice memory that really goes away after use, and a keyboard that survives a fault in
  closed-source native code.
- The same privacy position as typing, enforced where Android can enforce it.
- Stay under the Play download limit the README cites.

**Non-Goals:**

- Anything the parent owns: model, runtime, C ABI, gate thresholds, utterance length,
  end-of-speech silence, transcript processing, loanword mapping, number rules, what the
  privacy policy must say, third-party notices.
- Voice typing in the app's typing pad (the parent's composer `voice` action makes it
  possible later).
- Spoken punctuation, voice commands, hands-free start, Bluetooth headset routing.
- System dictation in English mode (see Decision 2).
- A voice library for `x86_64`.

## Decisions

### 1. The mic key is a fixed slot at the right end of the bar

The maintainer asked for the key "wherever gboard has it's microphone icon". What Gboard
does was checked on 2026-12-24 with Gboard 14.2.09 on an Android 15 emulator, in portrait:

| Gboard state | Far right of its bar | How checked |
| --- | --- | --- |
| Idle, 360dp and 320dp wide | microphone | screenshot at 360dp, control list at both |
| Suggestions while typing, after Space, and with the caret on a word | microphone, same place | screenshots at 360dp |
| Suggestions while typing, 320dp wide | microphone, same place as idle there | screenshot and control list |
| Password field | the bar is replaced by a number row; no microphone | control list only, because Android blocks screenshots there |

Gboard's settings icon is in the middle of its idle bar and goes away while suggestions
show. Newer Gboard versions, sideways, tablets and Gboard with a Nepali layout were not
checked. Google's help page only says "at the top of your keyboard".

So `BarInputs` gains one fact, `micAvailable`, and `BarState` gains `mic: Boolean`: true
when voice typing is available, the field is not literal and the bar is not covered.
Unlike `settingsAvailable` it does not depend on composing. `BarLayout` adds
`BarSlot.Mic` (key `mic`, label "Voice typing, Beta", which is what TalkBack speaks,
action `BarAction.MicTap`), a 44dp full-height slot ending at `width - sideInset`. With
`mic` true the existing right area is computed 44dp further left and everything else in
`compute` follows from its left edge; with `mic` false nothing changes.

| Bar state (normal field, `ने+EN` or `ने`) | Between chip and controls | Left of the mic | Far right |
| --- | --- | --- | --- |
| Idle | empty | gear | mic |
| Paste chip | chip, centred between mode chip and gear | gear | mic |
| Full-stop choices, manual restore choices | up to three cells | gear | mic |
| Auto-correct or voice restore chip | chip | gear | mic |
| Emoji only | emoji | gear | mic |
| Caret-word alternatives, English suggestions, one choice | cells | gear | mic |
| The same with more than one choice | cells, emoji if it fits | suggestions arrow | mic |
| Composing or pending correction, more than one choice | cells, emoji if it fits | suggestions arrow | mic |
| Composing, one choice | one cell, emoji in the third | empty, reserved | mic |
| All-suggestions panel open | as above | arrow, pointing up | mic |

| Bar state without the mic | What it looks like |
| --- | --- |
| `EN` mode | today's bar: chip, content, gear or arrow at the far right |
| Voice typing switched off, unsupported, locked phone or any other reason of Decision 2 | today's bar, in every mode |
| Password and other literal fields | only the centred `English` label, no gear and no mic |
| Emoji, settings or voice panel open | bar not drawn |

The gear therefore has two places: beside the mic when there is one, at the far right when
there is not. The gear's update dot moves with it. Keeping the gear 44dp in and leaving a
gap in `EN` mode was the other way; it would change the bar for people who never use voice
typing.

**Widths.** The `ने+EN` chip ends 80.5dp from the left (measured on the emulator at
360dp), the insets are 6.5dp and the two slots 44dp each. The rest is arithmetic, to be
confirmed by the layout tests:

| Bar width | Word cell today | today with emoji | with mic | with mic and emoji |
| --- | --- | --- | --- | --- |
| 320dp | 63dp | 48dp | 48dp | 34dp, so emoji left out |
| 360dp | 76dp | 62dp | 62dp | 47dp, so emoji left out |
| 411dp | 93dp | 79dp | 79dp | 64dp |

Every state fits the mic on every width down to 320dp, so it never steps aside. What gives
way instead is the emoji beside three words, on bars narrower than about 387dp. It gives
way before the words because it is an extra: the emoji key is still in the bottom row, and
an emoji beside one or two words is not affected. At 320dp a word gets 48dp, which is what
it gets there today when an emoji shows. The 56dp value is a starting point to confirm
with screenshots. Sideways the bar is lower (36dp) but far wider, so nothing gives way.

**A half-typed word.** The parent needs a pending word settled before a session starts.
The mic tap does what `insertEmoji` does before it inserts: `hideAllSuggestions()`,
`commitOwnedEnglishForInsertion()`, then `commitAccepted` with an empty boundary, which
checks ownership first and writes `acceptedText`. No space is added; the engine's voice text call decides
the spacing from the text before the caret. It happens at the tap and not when listening
starts, because the permission activity takes the focus and would end the composition in
the middle anyway. `VoiceController` then only ever starts with nothing composing.

**The top bar spec.** What `android-keyboard-top-bar` says about the right action area (what it holds, when it stays
reserved) stays true; only its position moves, which that spec does not fix. Two of its
requirements are edited by this change's delta for it:

- "Single top bar state and regions" lists three areas; the mic slot is a fourth, shown
  only when voice typing is available.
- "Emoji uses trailing space when cells are full" has no exception for narrow bars; this
  change adds one while the mic is shown.

Alternatives considered:

- *Mic left of the gear, and hidden while composing.* This was the earlier version. Dropped
  at the maintainer's request: Gboard's is at the end and does not go away while typing.
- *Drop the gear while the mic shows.* Rejected: it is the only way from the keyboard to
  its settings.
- *Drop the third word instead of the emoji on narrow phones.* Possible, since the arrow
  still lists every word, but words are used more than the emoji.
- *Long-press on comma or Space.* Rejected: undiscoverable, and Space already has slide
  and hold gestures.

### 2. One pure availability function

`VoiceAvailability.of(facts)` returns `Available` or the first reason that applies, in
the order of the spec's list. The service gathers the facts:

| Fact | Source |
| --- | --- |
| setting | device-protected preference `voice_typing`, default true |
| turned on in this build | the build constant `VOICE_TYPING_ENABLED` (reason 2): true in debug builds, and in a release only when it is built with `-PneptypeVoice` |
| real library for this ABI | a build constant generated from the ABIs the parent's manifest covers, checked against the running ABI |
| model asset present | `assets.openFd("voice-model.bin")` succeeded once in this process |
| microphone | `PackageManager.FEATURE_MICROPHONE` |
| low memory device | `isLowRamDevice()` or `MemoryInfo.totalMem` under 2.5 GiB |
| unlocked since start | `UserManager.isUserUnlocked` |
| screen locked | `KeyguardManager.isKeyguardLocked` |
| literal field | existing `literalField` |
| host opt-out | `EditorInfo.privateImeOptions` |
| typing mode | `session.language` is English |
| load failed | a flag in memory, set when the voice process reports unsupported or a load error; cleared only by a new keyboard process |

The parent's contract says the mic key is shown only when `neptype_voice_supported()`
is 1. The keyboard's process must not load the voice library (Decision 4), so it uses
the build constant instead, and the voice process checks `neptype_voice_supported()`
when it first starts. A disagreement is a build fault and is handled like a load
failure: the dictation ends with "Voice typing isn't available right now" and the mic
key is hidden for the life of the keyboard process. A test asserts the constant equals
the parent's target table.

Load failure. The parent hides voice typing at least until the process that loads the model
restarts. This change's own, stricter choice is until the keyboard process restarts (after
a reboot, an app update, a force stop or Android reclaiming it). The flag is kept in
memory, not in preferences, so a fault that an update fixes does not keep the key away.

Fields the keyboard cannot classify. `requiresLiteralInput` already treats as literal
every field that is not the text class, every `TYPE_NULL` field, and the password,
email and URL variations of the text class. So "ordinary text" on Android means: text
class, with a variation that is none of those. Android passes a keyboard no autofill
hint or other purpose for a field, so a one-time code box that an app declares as plain
text cannot be told apart and gets the mic key. Most code boxes declare the number
class and get none. The parent counts such a field as
ordinary text, because a field's kind is what the system reports.

Locked screen and before first unlock: a recording started from the lock screen is a
privacy surprise, the permission activity cannot show there, and before the first
unlock only credential fields exist. Hiding the key in both is the simple rule.

No-personalised-learning fields keep the mic key: voice typing learns nothing and
stores nothing in any field, so there is nothing extra to switch off. The spec requires
that no learning store changes.

English mode and the system's dictation. The parent hides NepType's mic key in English
mode and lets a platform offer the operating system's own dictation there. Android can
do it: `InputMethodManager.getShortcutInputMethodsAndSubtypes()` lists an enabled voice
input method (on most phones Google's voice typing), and
`InputMethodService.switchInputMethod` hands over to it. This change does **not** offer
it. Reasons: it is unverified on current phones (whether Google's voice input method is
still installed and listed there on Android 14 to 16, and on phones without Google
apps); the hand-over leaves NepType for another keyboard whose way back is that
keyboard's business; and it needs a visibly different key so nobody takes an online
service for NepType's offline one. In English mode the bar simply has no mic key. It is
listed under Open Questions as a possible follow-up.

`nm` and `com.google.android.inputmethod.latin.noMicrophoneKey` are the options AOSP
and Gboard honour for "no microphone key"; apps that already set them for those
keyboards get the same result here.

### 3. Permission through a small activity

An input method service has no activity to host Android's permission dialog. Flow:

1. Mic tap → `checkSelfPermission(RECORD_AUDIO)`. Granted → session. Not granted →
   voice panel in the Permission state. The explanation is shown first, in the
   keyboard, so the system dialog is never a surprise.
2. "Allow microphone" → `startActivity` for `app/MicPermissionActivity` with
   `FLAG_ACTIVITY_NEW_TASK`. The activity is not exported, has a translucent dialog
   theme and `excludeFromRecents`, and its own task affinity so it does not bring the
   typing pad forward. It calls `requestPermissions` and finishes itself in
   `onRequestPermissionsResult`. It does not use `noHistory`, which can finish an
   activity before the permission answer reaches it.
3. Back in the host app the field regains focus and the keyboard returns with the bar.
   Listening does not start by itself: the app in front may not be the one the user
   expects after a system dialog, and a fresh tap is unambiguous.
4. If Android answers "denied" without having shown its dialog, the activity shows its own two-button message and "Open Settings" starts
   `ACTION_APPLICATION_DETAILS_SETTINGS` for the package. Android starts its permission
   screen either way and does not say whether it asked, so the activity takes it from
   `shouldShowRequestPermissionRationale` being false before and after the request, with
   either a "denied" of any kind seen earlier in this process or an answer within a second.
   A dialog closed with Back looks the same as a slow phone that did not ask, so the first
   such answer counts as closed and the next one as not asked. The cost is that a person who
   closes the dialog twice is sent to Settings, where the permission can be given too. The
   memory needs no clearing: after a real refusal Android's own flag is true.

Nothing about denials is stored: the next tap checks the permission again.
That also covers "Only this time", a later revocation, and the permission auto-reset
Android applies to unused apps.

Alternatives considered:

- *Ask when a setup page is shown.* Rejected: asking for the microphone before the user
  has shown any interest is the pattern Play's guidance warns against, and most users may
  never dictate. The practice screen keeps to this: showing it asks for nothing, and only
  tapping its microphone does (Decision 14).
- *Send the user to the main app.* Rejected: it loses their place in the app they were
  typing in.

Unverified, and a device check: that the service may start this activity from its
visible window on Android 10 to 16 (background activity start rules exempt apps with a
visible window, which the keyboard has while shown); and how long "Only this time"
lasts for a keyboard, which is never the foreground activity. If the activity cannot be
started on some version, the fallback is a panel message that names the Settings path.

### 4. The voice library runs in an isolated service process

```
keyboard process (NepTypeInputMethodService)        voice process (:voice, isolated)
  VoiceController (state machine, pure)               VoiceService (bound, not exported)
  VoiceCapture (AudioRecord, worker thread)             VoiceBinding (JNI) → libneptype_voice
    │  model fd + offset + length  ───────binder──────►  load_fd
    │  PCM, 16-bit, 100 ms chunks  ───────pipe────────►  session_start, feed_i16
    │  finish / cancel             ───────binder──────►  session_finish / cancel
    ◄─ model id, feed state, partial text, result ─binder─ (partial polled 4 times a second)
  SharedEngine.voiceText(raw, before, after, mode, flags)
  one batch edit on the InputConnection
```

`VoiceService` is declared `android:process=":voice"`, `android:isolatedProcess="true"`,
`android:exported="false"`.

Why a separate process:

- **Memory.** The keyboard process lives for days. Cactus has no unload, so a model
  loaded there would hold up to 100 MB for good after the first dictation, in a process
  Android will not reclaim because the keyboard is always important. Ending a process is
  the one way the parent names to get the memory back.
- **Faults.** Cactus is a closed-source prebuilt archive. A crash or an out-of-memory
  abort in the keyboard process makes the keyboard vanish mid-sentence. In its own
  process it becomes a message in the voice panel.
- **Cancel.** Cactus cannot be interrupted. Ending the process is a real cancel, and the
  next session never meets the parent's "busy" error.

The spec requires the isolated process and its lack of network access. If the fallback
listed under the alternatives is ever needed, the spec is changed first, not worked
around.

Why isolated:

- An isolated process has no permissions at all. The app holds `INTERNET` for the app
  screens; this makes "voice never uses the network" something Android enforces for the
  one piece of code nobody can read, on top of the parent's symbol checks.
- It has no access to the app's storage, so it cannot leave audio or text behind.

Why capture stays in the keyboard process:

- An isolated process cannot hold `RECORD_AUDIO`.
- Android lets the current input method record while it is shown; the service that is
  the input method is the safest place to rely on that (unverified detail: whether the
  allowance is per process or per app; this design does not depend on the answer).
- The level indicator needs the samples anyway.

The pipe is `ParcelFileDescriptor.createPipe()`. Audio goes from one process of the app
to another through memory only; nothing is written to storage. The capture thread only
appends to a queue in the keyboard process (at most the parent's 120 s limit, 3.8 MB);
a second thread writes the queue to the pipe. So a reader that is not there yet, or is
slow, never blocks a recorder read, and audio captured before the voice process has a
session is written first, in order.

`NepTypeApplication.onCreate` runs in the voice process too. There it must return
before mapping the dictionary or scheduling `KeyboardDaysJob` (check
`Application.getProcessName()`), so the voice process costs only its own memory.

Phrases. The voice process owns the phrase loop, because only it sees the feed state
without delay. Its reader thread feeds the pipe into the session; on feed state 2 or 3
it tells the keyboard it is finishing (the 60 s result wait starts there), calls
`finish` on that same thread (so it reads no audio meanwhile), sends the result (status,
`code`, text, `audio_ms`, `speech_ms`, the dictation's number and a `last` mark) to the
keyboard and destroys the session. After feed state 2 with status `ok` it starts the next session and goes back to
reading. After feed state 3, or a status of `no_speech`, `limit` or `error`, it starts
no session and stops reading: the dictation is over and the keyboard turns the
microphone off.
Audio captured during `finish` waits in the pipe and in the keyboard's queue and is the
first audio the next session gets, which is the parent's "not dropped" rule. Done and
Cancel arrive on a binder thread: Done closes the write end of the pipe so the reader
drains it and finishes; Cancel calls `neptype_voice_session_cancel` from the binder
thread, which the parent allows while `finish` waits.

Who may destroy. Only the reader thread starts, feeds, polls, finishes and destroys
sessions. The session pointer is guarded by a lock. The reader takes the lock to publish a
new session and to clear the pointer before it destroys the session, and never holds it
while it waits in `finish` or on the pipe. A binder thread holds the lock while it marks the
dictation cancelled and, if the pointer is set, calls `cancel`. So a cancel can never reach
a session that is being destroyed. The reader checks the cancelled mark under the same lock
before it publishes another session, and destroys a cancelled one itself.

If the queue would pass 120 s of
audio because a finish is not returning, the dictation ends as the 60 s result-wait
problem does.

The last result. Done can come while phrase N is still being finished and session N+1
is about to start, so two results may follow one Done. The voice process marks a result
`last` when no session follows it: after the pipe has ended and been drained, after
feed state 3, and after a status of `no_speech`, `limit` or `error`. The keyboard stays
in Writing, inserting each result in order, until the `last` one. A failure to start
session N+1 after the pipe has ended is not a problem to show: the voice process sends
an empty `last` result instead. Each dictation has a number that the keyboard gives the
voice process with the pipe; a result with an older number is dropped, which covers a
new dictation started in the same field (same `inputGeneration`). When the keyboard
ends a dictation itself without wanting a result (Cancel, the 8 s rule, a field change)
it tells the voice process to cancel before it closes the pipe, which wakes the reader; the
reader destroys the session before it takes the next dictation,
so the next dictation never meets the parent's busy error.

When it first starts, the voice process reports `neptype_voice_supported()` and
`neptype_voice_model_id()`; the keyboard keeps the identifier in memory for the
dictation notes (Decision 12). When the process never reported
it, the note uses a build constant that Gradle generates from the parent's manifest, which
the parent allows. No committed Android file contains the identifier.

Runtime library. The parent's target table gives Android the static archive for both
arm ABIs, linked into `libneptype_voice.so`. Android therefore ships no Cactus shared
library, never calls `neptype_voice_set_runtime_library`, and can never see error `-8`.
The contract's new runtime-library rule does not touch this change.

Lifetime: the keyboard binds at the first mic tap that passes the permission check,
keeps the binding for 60 s after a dictation, then unbinds; the service exits its process
when unbound. The keyboard also unbinds on `onLowMemory`, and on `onTrimMemory` at any
level other than `TRIM_MEMORY_UI_HIDDEN` (which only means the keyboard was hidden),
when no session is running, and in `onDestroy`. A binder death during a session is the "voice process
crashes" scenario.

Alternatives considered:

- *In the keyboard process on a worker thread.* Simplest, no IPC. Rejected for the
  memory and fault reasons above.
- *A normal (not isolated) second process that also records.* Audio would never cross a
  process boundary and the IPC would be smaller. Rejected because it gives up the
  enforced no-network and no-storage properties. It is the fallback if device checks
  show Cactus needs something isolation forbids (the parent found unexplained
  `fopen`/`fwrite` imports).
- *A foreground service.* Not needed while the keyboard is shown, adds a notification
  and a manifest service type, and cannot be started from the background on current
  Android.

### 5. Capture

`AudioRecord` with `VOICE_RECOGNITION`, 16,000 Hz, mono, 16-bit, buffer of at least
twice `getMinBufferSize`, read 1,600 samples (100 ms) at a time on a dedicated thread.
16 kHz is what the model wants, so the parent's resampler is bypassed; Android resamples
in the audio server when the hardware rate differs. `VOICE_RECOGNITION` is the source
Android defines for speech recognition and the one the "current input method may
record" allowance is written for (unverified on every version; device check). No
`AcousticEchoCanceler`, `NoiseSuppressor` or `AutomaticGainControl` is attached: the
parent asks for the system default.

Audio focus: `AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE` with speech-content attributes,
requested before `startRecording` and abandoned when Listening ends. A refused request
(a call in progress) is the "Microphone is busy right now" problem. Losing focus, a
negative `read` result, or `AudioRecordingConfiguration.isClientSilenced` (API 29 and
later, through `AudioManager.AudioRecordingCallback`) finish the session so what was
said is kept. On API 28 a silenced recording simply yields silence and ends as "Didn't
hear anything".

Android 12 and later show the system microphone indicator while the recorder is open.
The global microphone switch in Quick Settings makes the recorder deliver silence; the
session then ends as "Didn't hear anything" (Android may also show its own prompt).

The panel sets `keepScreenOn` while Listening.

### 6. Session state machine

A pure Kotlin `VoiceController` with injected clock, capture, voice link and editor, so
every transition is a JVM test.

| State | Event | Next |
| --- | --- | --- |
| Idle | mic tap while a word is composed | word finished first (Decision 1), then one of the rows below |
| Idle | mic tap, permission missing | Permission |
| Idle | mic tap, memory low | Problem ("Not enough memory right now") |
| Idle | mic tap, permission granted | Getting ready (request focus, start recorder, bind) |
| Permission | "Allow microphone" | Idle, permission activity started |
| Permission | "Not now" | Idle |
| Getting ready | recorder recording | Listening |
| Getting ready | focus refused / recorder failed | Problem |
| Getting ready | focus lost before the recorder runs | Problem ("Microphone is busy right now"), recorder released |
| Listening | phrase result ok after feed state 2 | insert as one edit, stay Listening, next session already running |
| Listening | phrase result limit (feed state 3) | insert as one edit, microphone off, Idle |
| Listening | phrase result no speech after feed state 2 | microphone off; Idle if a phrase was inserted earlier, else Problem ("Didn't hear anything") |
| Listening | 5 minutes since the recorder started | Writing (last phrase), microphone off |
| Listening | Done, focus lost, read error, silenced | Writing (last phrase), microphone off |
| Listening | 8 s of a session's audio fed and its feed state never left 0 | microphone off, session cancelled, later results dropped; Problem ("Didn't hear anything") if nothing was inserted, else Idle |
| Listening, Getting ready, Writing | Cancel | Idle; current session cancelled, earlier phrases stay |
| Listening, Getting ready, Writing | keyboard hidden, field or app changed, screen off, service destroyed | Idle; current session discarded |
| Writing | result ok / limit not marked last | insert, stay Writing |
| Writing | last result ok / limit, engine output non-empty | insert, Idle (restore offered if candidate 0) |
| Writing | last result no speech, or engine output empty | Idle if a phrase was inserted earlier, else Problem ("Didn't hear anything") |
| any | result error, voice process died or could not be bound, 60 s without a result | Problem ("Couldn't write that. Try again."), earlier phrases stay |
| any | voice process reports unsupported or a load error | Problem ("Voice typing isn't available right now"), mic key hidden until the keyboard process restarts |
| Problem | Close, or 4 s with no screen reader | Idle |

The mic key is hidden behind the panel while the microphone is on, so the parent's
"taps the key again" is the panel's Done button: it keeps what was said. Cancel throws
away only the phrase in progress.

Sessions carry the service's `inputGeneration`; a result whose generation is not the
current one is dropped, the same guard compositions use today. Rotation ends the input
view and therefore cancels; restoring a live session across a configuration change is
not worth the risk of inserting into the wrong place.

`inputGeneration` does not change when an app restarts the input, and browsers report a move
between two fields of a page as a restart. Ending on every restart would lose words in apps
that restart after each commit. So a restart ends the dictation when the field's
description (package, id, name, input type, private options, hint) differs from the one at
the tap, or when the text around the caret (up to 1,000 characters each side, spaces
ignored, in memory only while the dictation runs) is not what the dictation left there.
Within the 400 ms after an own edit the app may not show the edit yet, so the text is
compared at the next tick, or at the next phrase if that is sooner. With no text to compare
(an empty field, or an app that shows none) only a restart inside those 400 ms is accepted.
Two limits remain: two fields with the same description and the same text cannot be told
apart, and a message sent from the app while the microphone is on ends the dictation if the
app restarts the emptied field. A literal field is refused again at the insertion.

The 8 s no-speech wait is the parent's number; this change counts it per session in
audio the voice library has been fed (the parent's `audio_ms`), not wall time, so a slow
model load cannot end a dictation in which the user spoke. The 5-minute cap is the
parent's too; the keyboard counts it on the clock from the moment the recorder starts,
which is the elapsed time the panel shows, so the person can see it coming. It ends the
dictation the way Done does, so the phrase in progress is kept. The 60 s result wait is
this change's own. Phrase length (120 s) and the 2.0 s pause are the parent's. The 60 s
result wait is set from the parent's speed budget with a wide margin for the slowest
supported phone; it is unverified and is revisited with the device measurements.

### 7. Voice panel

A view the size of the keyboard, shown like the emoji and settings panels and reported
to the bar as `barCovered`. Covering the keys removes the question of what a key press
means while a transcript is on its way. Layout: title and elapsed time at the top, the
level indicator in the middle, partial text under it (two lines, end-aligned to the
newest words), buttons along the bottom: Cancel at the left, Done as the filled button
at the right. Strings are English like the rest of the keyboard's own UI. The
permission explanation, which is where a user first meets the feature, carries a small
"Beta" tag beside its title; the settings switch and the Help and setup lines carry it
too. The panel stays open from phrase to phrase; inserted phrases appear in the app
above it, which is the user's confirmation that the phrase was taken.

Partial text is shown only here. The parent allows composing text in the host "where
the platform change decides that is safe"; on Android, composing text is visible to the
host app as it changes and some editors commit it on focus changes, so it would break
"cancel leaves the document exactly as it was".

Start and end give a haptic tick under the existing key-haptics setting. A problem
message closes by itself after 4 s only when no screen reader is on. TalkBack is not
asked to announce "Listening": the announcement itself would be recorded. Whether
TalkBack's reading of the panel title leaks into the transcript is a device check.

### 8. Insertion and restore

On each phrase result with status ok or limit, on the main thread: read `before(48)`
and `after(48)` as `updateBar` does today, call the engine's voice text call with the
typing mode (0 or 2; the key does not exist in English mode) and the flags built from
the two switches (1 for "English words in English", 2 for "Numbers as digits") plus 4
when the service's existing `nepaliDigits(session.language)` is true (the saved "Nepali
digits" choice or the mode's default, and only ever in `ने` mode), then
`beginBatchEdit` / `commitText(output, 1)` / `endBatchEdit`. If the engine gives no result at
all for a transcript that is not blank, the transcript itself is written and no restore is
offered, so nothing said is lost (`openspec/specs/voice-text/spec.md`).
With a selection, `commitText` replaces it. Always re-reading the text around the caret
at this moment meets the parent's stale-result rule without tracking what changed.

Each phrase is its own batch edit, so a host app with undo removes one phrase per undo.

When the last phrase's result has a first candidate, the keyboard remembers the inserted
text, the candidate and the caret position in memory and, once the panel has closed,
shows the bar's restore chip (`BarContent.Restore`, the chip Auto-correct English uses,
not the two-cell `manualRestore` row) while the caret stays directly after the
insertion. The chip's text and spoken label are the fixed words "Restore what you
said": today's chip is labelled with the typed word, and a whole transcript there would
be cut off on screen and read aloud by TalkBack. The chip is centred on the whole bar, so
with the mic key shown it has about 113dp for text at 360dp and 73dp at 320dp (arithmetic),
too little for those words; there it shows "Restore" and is still spoken in full.
`BarContent.Restore` therefore gains a
label of its own, and the tap is a new action (`BarAction.VoiceRestore`), not
`restoreTypedLetters`, which re-enters composition. The action deletes the inserted
text and commits the candidate in one batch edit.

One precedence detail is new. In the bar's order (composing, full stop, caret word,
English suggestions, then the restores) caret-word alternatives and English suggestions
rank above restore. Today that never hides a restore, because a tapped word is followed by a
space. A voice insertion can end in a word (the engine adds no space when one already
follows the caret), and then alternatives for the last word would hide the transcript
the parent says must stay available; in `ने+EN` mode with Auto-correct English on, a
Latin last word would bring English suggestions the same way. So while a voice restore
is on offer the service passes no `caretWord`, no `english` and no emoji-only input for
that text. The composer's order is unchanged.

Earlier phrases of a dictation get no restore: the panel covers the bar while the
microphone is on, and by the time it closes the caret is past them. The parent accepts
this for a platform whose listening UI covers the bar. The
two switches are the way to stop a rule that keeps getting a word wrong.

`SharedEngine.java` and `shared/cpp/neptype_jni.cpp` gain the binding for
`neptype_engine_voice_text`. That file's ABI check already accepts
version 3 and later; this change does not touch it. `shared/tests/run.sh` covers it for parity like the other
calls.

### 9. Packaging

- **Voice library.** A new `scripts/build-android-voice.py` (the counterpart of
  `build-android-engine.py`) builds the parent's `voice/` crate for each ABI into
  `app/build/generated/voice-jni/<abi>/libneptype_voice.so`: real for the two arm ABIs,
  the stub for `x86_64`. CMake builds `libneptype_voice_jni.so` from a new
  `shared/cpp/neptype_voice_jni.cpp` and fails with a message naming the script when the
  library is missing, as it does for the engine today. NDK 28 aligns shared libraries
  for 16 KB pages by default; a build check confirms it because Play requires it for
  apps targeting Android 15 and later.
- **Model.** A new install-time asset pack module `voicemodel`, added to `assetPacks`.
  A Gradle task copies the staged model from `build/voice-runtime/` (fetched and
  hash-checked by the parent's `scripts/fetch-voice-runtime.py`) into its ignored
  `src/main/assets`. The parent stages it under the fixed name `voice-model.bin`, and the
  copy keeps that name, so no Android build file names the model.
  `androidResources { noCompress += 'voice-model.bin' }` keeps it uncompressed so
  `openFd` works. Debug builds add the same directory to `sourceSets.debug.assets`, as
  for the dictionary. The keyboard opens the asset and passes the descriptor, offset and
  length across the binder; the voice library maps it and verifies its hash (parent).
- **Licences.** The model's `LICENSE` and `NOTICE` and the Cactus `LICENSE` are staged
  into the app's assets with the existing notices; the text is the parent's.
- **R8.** Keep rules for the JNI binding class and the service.

Why a separate pack and not the base module or the dictionary pack: the base download
stays small, the staging pattern already exists, and the two files have different
sources, hashes and update rhythms.

Asset packs are not split by ABI, so an `x86_64` device also downloads the model it
cannot use. The parent's rule is to leave the model out of packages that serve
only unsupported architectures; a bundle serves all three ABIs, so it stays in.
Unverified: whether Play's device targeting could withhold the pack from `x86_64`
devices. Not pursued in this change.

### 10. Size

| Part | Today (arm64 download) | With voice typing (estimate) |
| --- | --- | --- |
| App | about 15 MB | about 17 MB (voice library and JNI, at most 6 MB before compression by the parent's budget) |
| Dictionary pack | about 126 MB | about 126 MB |
| Voice model pack | none | about 30 MB with the model pinned today, less whatever it compresses for download (unverified) |
| Total | about 141 MB | about 173 MB; at most about 177 MB if nothing compresses |

That leaves at least about 23 MB under the 200 MB limit the README cites. A later, larger
model, or a larger dictionary, changes this number without changing Android code, so the
size check runs on every CI build of the release bundle and fails at 200 MB or more. The limit itself is
taken from the README and not re-checked against Play's current rules for install-time
asset packs. The spec requires the measured number, not this estimate.

### 11. Memory and the minimum device

The keyboard already maps a 287 MB dictionary (file-backed, reclaimable). Voice adds,
during a session: a second process (its own runtime, roughly 20 to 30 MB, unverified),
the model mapping (file-backed) and Cactus working memory (authors: 64 MB
peak; parent budget: 100 MB). All of it is released when the voice process ends.

Rule: no voice typing when `isLowRamDevice()` is true or `totalMem` is under 2.5 GiB,
which excludes Android Go and 2 GB phones and keeps 3 GB phones. The threshold is a
judgement, not a measurement; it is adjusted once a real 3 GB phone has been tried. `MemoryInfo.lowMemory` at the tap refuses one session
without hiding the key.

Test device. The maintainer tests Android on an emulator: Android 15 (API 35), an
`arm64-v8a` image, a 720x1280 screen at 320 dpi (360dp wide) and 3 GB of memory, on an
Apple silicon Mac, so it runs the real arm64 library. By the parent's rule an emulator
run shows that the feature works and is never a measurement of speed or memory.

Reference device for the parent's budgets (100 MB extra memory during a session, 4 s
model load, 1.5 s to final text for 15 s of speech): the Samsung Galaxy F62, because the
model's authors measured on it. **Unmeasured**: nobody on the project has one, so all three
budgets are unverified on Android. The parent allows shipping as Beta in that state when
the release notes say that speed and memory were not measured on real hardware, and the
spec requires that sentence. If another real arm64 phone
turns up first, it becomes the reference device and the pull request names it.
On Android "extra memory" is the voice process's total, since the keyboard process loads nothing. The 2.5 GiB floor also stays a judgement until then.

### 12. Privacy statements

- Manifest: add `RECORD_AUDIO` and `<uses-feature android:name="android.hardware.microphone" android:required="false" />`.
  Without the second line Play would hide NepType from devices with no microphone,
  which type perfectly well. The comment there says the
  keyboard "only notes which days it was used", which becomes untrue; it gains the voice
  typing ranges and keeps saying that the keyboard never uses the network.
- Setup guide and Help wording: as in the spec. The privacy lines mention speech only where
  voice typing is offered, as the parent allows. On other devices, and while
  `VOICE_TYPING_ENABLED` is false, today's lines stay, so a build that lands before the
  feature is turned on shows nothing of it.
- `AnalyticsTest.keyboardCodeNeverUsesTheNetworkOrAnalytics` gains the `voice` package
  and a second deny list for voice files: `FileOutputStream`, `openFileOutput`,
  `MediaRecorder`, `MediaMuxer`, `android.util.Log`, `ClipboardManager`, `SharedPreferences`
  (the setting is read through the service's existing preferences, outside voice files).
  `core/VoiceDictationNotes` is scanned with the keyboard's ordinary deny list, like
  `KeyboardDays`; it is the one voice-related file allowed to use preferences.
- Play Console data safety, proposed answers: no audio data type is collected or shared,
  because Play's form defines "collected" as sent off the device and audio is processed
  only on it. The `voice_dictation` event is app-interaction data of the kind the form
  already declares for the app's existing analytics; the maintainer confirms that entry
  still describes it. Unverified against Play's current help text. The listing and the
  release notes call the feature "Beta" ("बिटा" in the Nepali listing) and gain one
  sentence about offline voice typing.
- Privacy policy. The edit comes in two parts. The voice typing section goes with the
  first platform that ships a mic key, planned to be the Mac, which has no analytics. The
  analytics part goes with the first app that sends the event, planned to be Android, so
  this change's implementation pull request edits `landing-page/legal-pages.mjs` in both
  languages and extends the website tests. The parent's Decision 9 has draft English and
  Nepali wording for the four statements that change and for the new sentence about
  ranges. This change starts from that draft and does not repeat it; the maintainer
  approves the final text.

  The published voice typing section may name only the Mac by then, so the same edit names
  Android there, in both languages.

  Two adjustments to the draft are needed for the Android release:
  - "Turning analytics off deletes dates that have not been sent" is not in the draft. On
    Android it also deletes the waiting voice typing ranges, so it should say dates and
    ranges (Nepali: मिति र दायरा).
  - The sentences about noting and sending ranges sit in a paragraph about iPhone, iPad
    and Android together. The iPhone ships voice typing later, so at the Android release
    they must name Android ("On Android, for voice typing, it also notes…"). The iPhone
    change widens them.
- Dictation notes. Android has analytics today, in the app only, behind Help's "Share
  anonymous usage analytics" switch; the keyboard never calls it and a test enforces
  that. The existing way for the keyboard to contribute is `KeyboardDays`: the keyboard
  writes content-free facts to device-protected preferences, the app's analytics code
  sends and removes them, and the app's switch turns the note off and deletes what
  waits. `voice_dictation` follows the same route with a new `core/VoiceDictationNotes`:
  one compact record per dictation holding only the parent's Decision 12 fields as
  bucket names, at most 200 waiting, sent by the app as `voice_dictation` events (with
  its usual `platform` and `app_version`) on app open and from the existing
  `KeyboardDaysJob`. The name avoids the word the source scan forbids in keyboard code.
  The notes read the switch from the flag `KeyboardDays` already keeps in device storage, not
  from a new one that would start as "on": the app sets that flag when the person opts out,
  so an opt-out made before the update counts at once, without the app being opened.
  The event's time is the time it is sent, not the time of the dictation, and the record
  has no timestamp. A unit test builds the event from each kind of record and runs it
  through the parent's schema check, so a value outside
  `shared/voice/analytics-schema.json` fails the build.
- A record is written when the outcome window closes, not when the microphone turns
  off, because `outcome` is not known before. If the keyboard process ends inside the
  window the record is lost; that undercounts slightly and stores nothing extra.
- `ended_by`. The parent's list is person, silence, no_speech, limit, time_cap,
  field_change, interrupted, error. Android maps Done and Cancel to `person`; keyboard hidden,
  rotation and service destroyed to `field_change`; and lost audio focus (a call, an
  alarm), a silenced recording, a recorder read error and the screen turning off or
  locking to `interrupted`, with `error_code` none. When the screen goes off the keyboard
  is hidden too; whichever event the keyboard sees, a screen that is off or locked at
  that moment counts as `interrupted`.
- `error_code` is the `code` of the finish result, or the load or session-start error
  the voice process reported; failures that never reached the library (process death, a
  failed bind, the 60 s wait) have none. A result that cannot be inserted because the
  field has no input connection ends the dictation as `field_change`.
- `outcome` and `edited_share`. The parent now measures a whole dictation, from the
  microphone turning off until the field changes, the next dictation starts or 60 s
  pass. The keyboard keeps, in memory only and only for that window, the text it
  inserted and where. That works while the phrases went in one after another at the
  caret, which is the normal case since the panel covers the keys; if the person moved
  the caret in the app between phrases the inserted text is no longer one run and the
  outcome is `unknown`. The keyboard cannot read a field after focus has left it, so it
  takes a reading (the text before and after the caret, each for the run's length plus
  64 characters, not the 48 `updateBar` reads) when
  the microphone turns off and again on each selection update and each of its own edits
  inside the window, and works the outcome out from the last reading it got. A tap on
  the restore chip swaps the run for the transcript and is not counted as a removal. If
  the run was not wholly inside the last reading (typing after it pushes the text before it out
of the reading, so a part of that text of at least 8 characters, counting the run itself when it is
unchanged, is enough to find the place), or the field asks for no personalised learning, the outcome
  is `unknown`. `none` wins over `unknown`: when nothing was inserted there is nothing to read. `edited_share` is the share of inserted characters missing from the run
  in the last reading. A host undo cannot be told from a deletion on Android, so
  `undone` is never reported; it shows up as `deleted`.
- `rules_enabled` is the two switches as passed in the flags. `transcript_restored` can
  only be about the last phrase (Decision 8). `first_use_load` is measured by the
  keyboard from bind to the voice process reporting the model loaded. `wait` is the
  slowest finish-to-result time of the dictation's phrases.

### 13. Tests, device checks and screenshots

For the practice screen:

| Test | Covers |
| --- | --- |
| `VoicePracticeTest` | every state and control with a fake voice link and permission answers: granted, denied, closed, granted in Settings; pause and Stop; no speech; empty text; slow load shows Getting ready and keeps early speech; load failure, also when opened later; process death; leaving in each state cancels; one phrase only; always Nepali + EN; no note, event, draft or saved state |
| `VoiceWordingTest` | every practice and Help card text against `shared/voice/strings.json` with the filled-in parts, on phone and tablet widths, keyboard on and off |
| `SetupStagesTest` | the voice page's place, page count 7 or 6, back and next around it, left out for each reason, opened alone from Help without marking setup as closed; the typing practice field in `SetupActivity` sets `privateImeOptions` to `nm` |
| `AnalyticsTest` additions | `app/VoicePractice` is scanned with the voice deny list and mentions no analytics |


JVM unit tests (`gradle testDebugUnitTest`):

| Test | Covers |
| --- | --- |
| `VoiceAvailabilityTest` | every reason alone, the order when several apply, permission not a reason, English mode hidden and both Nepali modes shown |
| `BarStateTest` additions (it holds the `BarLayout` tests too) | mic flag for every content state, composing included; identical mic bounds in all of them; gear, arrow or empty space directly left of it; all other bounds equal to today's when the mic is off; the emoji left out at 320 and 360dp and kept at 411dp; paste chip shortening; no overlapping slots; hit-testing; TalkBack label; literal and covered bars |
| `VoiceControllerTest` | every row of the state machine with a fake clock, capture, link and editor: permission paths, queued audio fed first, Done before ready, several phrases in one dictation, audio during a finish reaching the next session, 8 s wait with and without earlier phrases, microphone off after a limit result and after a no-speech result, the 5-minute cap, 60 s wait, cancel in each state keeping earlier phrases, stale generation dropped, process death, load failure hiding the key, focus refused and lost, low memory |
| `VoiceControllerTest` (continued) | Done while a pause-ended phrase is finishing, with and without speech in between; a new dictation right after a silence end; a result with an old dictation number dropped |
| `VoiceTypingTest`, order of a mic tap | a composed word, a pending correction, an Auto-correct English owned word, a paged choice and a word the app has changed are finished before the controller sees the tap; no space added; also when the permission is missing |
| `VoiceTypingTest`, insertion | mode numbers, flags 0 to 3 from the two switches plus value 4 (bit 2) from the Nepali digits setting in `ने` mode only, re-read of before/after, one batch edit per phrase, selection, empty result, restore for the last phrase only and only with a candidate, restore tap, no learning store touched |
| `VoiceDictationNotesTest` | one record per dictation, none when the microphone never turned on, `ended_by` for every row of the spec's table, every value accepted by the parent's schema check, bucket edges, 200-record cap, switch off deletes and stops, no text in a record, outcome none / kept / edited / deleted / unknown and `edited_share` buckets |
| `VoiceWordingTest` | the settings switch, permission explanation, mic key name, setup row and Help line carry "Beta", spelled as in `shared/voice/strings.json`; no Android source, resource or build file contains the model's name or hash (read from the parent's manifest at test time) |
| `VoiceCaptureConfigTest` | sample rate, channel, encoding, source and chunk size constants |
| `AnalyticsTest` additions | voice sources scanned; deny lists |
| `ManifestTest` | permissions, optional microphone feature, service isolated and not exported, permission activity not exported and out of recents |

Build checks (script, run in CI where the libraries are available):

- voice library present for each ABI; `x86_64` is the stub and the arm ABIs are real,
  using the parent's fixture runner or a symbol check; no `libcactus` file packaged;
- the runtime's licence and the model's licence and notice packaged unmodified;
- model entry stored uncompressed in the asset pack;
- 16 KB alignment of the 64-bit voice libraries;
- the parent's import check, with its whole deny list, on both arm voice libraries. The
  parent's design leaves the dynamic-loading entry out for every built voice library, its
  spec only where a Cactus shared library is used; Android follows the spec. Unverified:
  Rust's standard library may itself import `dlsym` on Android. If it does, the parent
  decides on the exception, not this change;
- the model packaged once at the manifest's size, and voice library plus JNI library at
  most 6 MB uncompressed for each arm ABI. Adding up the new files needs no second build
  without voice typing;
- `bundletool get-size total` for arm64 under 200 MB.

`bash shared/tests/run.sh` covers the new engine binding.

Device checks (by hand, recorded in the pull request). Three emulators, all
`arm64-v8a`, Android 15:

| Emulator | Memory | Used for |
| --- | --- | --- |
| new, 720x1280 | 3 GB | voice typing itself: every check below unless it says otherwise |
| `neptype_small_phone` (exists), 720x1280 | 1 GB | check 5: voice typing hidden; small screenshots of that state |
| `neptype_pixel_7_pro` (exists), 1440x3120 | 1.5 GB set, but it reports 4 GB | voice typing offered, as it should be with that memory. A copy with 3 GB gives the large-screen screenshots |

First confirm that the 3 GB emulator reports at least 2.5 GiB as `totalMem`; Android
reports less than the configured size, and voice typing would otherwise be hidden there
too. Sound comes from the Mac's microphone or from fixture audio played into it.

1. Record from the keyboard with the permission granted "While using the app" and "Only
   this time"; the system microphone indicator appears and goes.
2. Permission flow: allow, deny once, deny twice, grant in Settings, revoke in Settings.
3. The permission activity starts from the keyboard in a messaging app, a browser and
   a full-screen app, and returns to the same field.
4. A 15 s sentence end to end. Times seen here are not recorded as measurements.
   Before that, run the parent's fixture runner, built for `arm64-v8a`, from the
   emulator's shell on the parent's recorded clips and compare its transcripts and word
   error rate with the macOS arm64 results. A rate more than 1.0 point away is explained
   before release. This checks function and accuracy, not speed.
5. Low memory: on the emulator that reports less than 2.5 GiB (`neptype_small_phone`) there is no mic key and no voice switch,
   Help shows the "not available" line, and typing works. On the 3 GB one, ten sessions
   in a row; the voice process goes away after each idle minute.
6. Budgets: not run on an emulator. Needs a real phone: model load time, time from Done
   to text for 15 s of speech, peak memory of the voice process, keyboard process memory
   before and after.
7. Isolation: voice typing works in the isolated process; aeroplane mode; no files
   appear in app storage after sessions; a debug-only hook makes the voice process try
   to open a socket and Android refuses it.
8. Continuous dictation: five phrases with pauses, speaking straight through a phrase
   boundary, one undo per phrase in an app with undo, stop by silence, steady noise until
   the 5-minute cap. Interruptions: a call simulated from the emulator's controls, alarm,
   music playing, another app recording, Quick Settings microphone switch off, screen
   off, rotation, switching apps, Back.
9. Mic key place: idle, typing, caret on a word, paste chip and full-stop choices at 320,
   360 and 411dp wide, beside Gboard on the same emulator; tapping it in the middle of a
   word. Fields: password, email, URL, number, search, multi-line chat, incognito browser
   field, a field with `nm`.
10. Lock screen reply and the first-unlock password screen: no mic key.
11. `x86_64`: an Apple silicon Mac cannot run an `x86_64` image, so this is covered by
    `VoiceAvailabilityTest` and the stub check in the build. Running the app there is
    untested unless someone has an Intel or AMD computer.
12. TalkBack, if the image has it or it can be installed: mic key, each panel state,
    announcements, and whether TalkBack speech ends up in the transcript.
13. Light and dark theme, portrait and sideways, number row on and off.
14. Install the release bundle with `bundletool` so the install-time packs are split as
    from Play, then use voice typing with the network off from the start.
15. Practice screen, on a small and a large emulator: all states, with the keyboard on
   and not selected, permission allowed, denied twice and granted in Settings, leaving
   while listening by every way out, TalkBack, largest text size, light and dark.
16. Help card: the switch and the keyboard's settings panel follow each other; "Practice
   voice typing" opens the screen and returns.

What stays untested without a real phone, and is said so in the pull request:

- Speed, memory and behaviour under memory pressure (check 6).
- `armeabi-v7a`. Apple silicon has no 32-bit mode, so no emulator on this Mac can run it
  (from general knowledge, not tried). It is covered only by building it and by the
  symbol and alignment checks; no dictation has run on it. If it crashes there, the
  isolated process turns that into a problem message and typing goes on.
- Phone makers' own systems: how they treat the microphone, background processes and
  the permission activity.
- Other Android versions. The rules for permission and microphone use differ on Android
  9 to 11 and 16; emulators for Android 9 and 16 with arm64 images are recommended for
  checks 1 to 3 and are not part of the maintainer's answer.
- An install from Play itself.

Screenshots for the pull request, on a small phone (360dp wide or less) and a large
one, light and dark: idle bar with mic key, bar while typing with three words and with an
emoji, bar in `EN` mode, in a password field and with voice typing off, each panel state including the "Beta" tag, the three settings
switches, the permission activity's "Microphone is off" message, the settings panel
with the new switch, the setup privacy page, Help on an unsupported device. Sample text
only. Committed to the `pr-screenshots` branch under `pr<number>/` as `CLAUDE.md` says.

### 14. The practice screen in setup

The states come from the design the maintainer approved, drawn for the iPhone, and from
the parent's Decision 13, which adds getting ready, writing and failed. The words are the
parent's shared list. The
Android mockup, "NepType voice typing: Android", shows every state in the existing setup
style: messages take the place of the empty text box, so the microphone does not move, and
"Try again" is the link under "Next". The pull request shows the built screens.

**The app listens, not the keyboard.** The parent lets each platform choose.

- The keyboard may be off or not selected: the person can switch keyboards after page 2,
  and Help opens the screen at any time. A field for the keyboard would then get another
  keyboard, which has no mic key or its own.
- The approved design is a large button on the page. The keyboard would cover half of it
  with its own voice panel.
- It costs little: the voice process, `VoiceCapture` and `VoiceController` exist, the
  app's process is the keyboard's process, and an activity in front may record without
  the "current input method" allowance.

What it does not teach is where the key is; the "Use it in any app" card does that.

**Parts.** `app/VoicePractice` holds the page's state and drives the same
`VoiceController` with three differences: a one-phrase dictation, an editor that only
passes text to the page, and no dictation note. The keyboard and the page share one voice
link per process, so only one dictation exists at a time: starting one ends the other as
Cancel does. The page has no text field, so the keyboard is hidden while it is shown.

**One phrase.** In the keyboard a pause starts the next phrase and the microphone stays
on. Here the first phrase ends the practice, as the parent says. The start call to the
voice process gets a one-phrase mark, and the first result is always the last.

**Place in the flow.** Today's guide is six pages: turn on, practice, modes, choices,
report, privacy. The new stage `VOICE` goes between report and privacy, as page 6 of 7 in
the approved design. Privacy stays last because it ends the guide and its words then
cover what was just tried. `PAGES` becomes the class `Pages`, worked out when the guide opens. The
guide decides that once, so the count cannot change under the person. The start at page 3
for people who left early still works, and shows them the screen too.

**The existing `setup-guide` spec.** It lists the pages whose body stays at the top. This
page joins that list, because a balanced body would move the microphone button every time
the state changes its height. This change carries the edit for both apps, as the parent
says, because Android ships before the iPhone. Two changes editing one requirement would
overwrite each other, so the iPhone change must not carry it too.

**The typing practice field.** Page 2 has a plain text field, where the keyboard would show
its mic key and so introduce voice typing a second time. The field sets
`privateImeOptions = "nm"`, which reason 8 already covers, so the keyboard needs no special
case for its own app.

**Opened from Help.** Practice opened from Help must not record anything about setup, such as
that the person closed it unfinished or finished it, because it is not setup.

**Permission.** `SetupActivity` is an activity, so it calls `requestPermissions` itself;
`MicPermissionActivity` stays for the keyboard. Listening starts right after the grant,
unlike in the keyboard: the same screen is in front and the person has just tapped "Tap to
speak". An empty permission result means the dialog was closed without an answer. A
denial here counts toward Android's limit, after which it no longer asks; the keyboard's
own "Microphone is off for NepType" message covers that.

**First load.** The recorder starts at the tap and the audio waits for the model, as in the
keyboard, so a person who speaks too early loses nothing. The screen still says Getting
ready until the model is loaded and the voice process has a session, because the parent
wants Listening only when speech is really taken in. After the first load a try goes to
Listening almost at once.

**Words.** The app writes its texts in code, in English only, and has no `values-ne`
resources, so it takes the English texts and leaves the Nepali ones unused. The shared
list has its own texts for a busy microphone and for low memory; every other failure shows "That didn’t work". `mic_lost_*` is not used: when a headset with a
microphone is pulled out, Android moves the recording to the phone's own microphone (from
general knowledge, a device check), and a recorder that does fail finishes the dictation so
what was said is kept. `no_mic_*` and `no_sound_*` have no case here either. The keyboard's panel keeps its own messages.

Differences from the approved design, all because of Android:

| Design (iPhone) | Android |
| --- | --- |
| mic key in the bottom row of the picture | mic key at the far right end of the top bar, the gear to its left |
| Full Access line and "Open Settings" on success | not there; "Next" is the main button |
| "Open Settings" goes to the app's settings | opens the app details page; the text names the way on, "Settings > Permissions > Microphone". Android has no documented way to open that switch itself (from general knowledge, not re-checked) |
| "Try again" under the recognised text | the link under "Next", where the other setup pages have their second choice |

One thing Android cannot do: tell that the person has turned the microphone off for the
whole phone in Quick Settings. An ordinary app gets silence and, as far as known, cannot
read that switch (unverified). Android may show its own prompt; otherwise the screen says
"We didn't hear anything".

Alternatives considered:

- *A text field with NepType's keyboard.* Rejected for the reasons above.
- *A separate activity.* Rejected for the guide, where the page needs its header and back
  behaviour. Help opens `SetupActivity` with a start value for this page alone.

## Assumptions about `voice-typing-core`

Read from the parent's design and spec files on 2026-12-24, after its second spec
review. If the parent
changes any of these, this change follows.

1. The voice library is `neptype_voice` with the header
   `shared/include/neptype_voice.h` and the ABI in the parent's "Platform contract".
2. `neptype_voice_load_fd(fd, offset, length)` works on a descriptor received over a
   binder in another process of the same app, and maps without copying.
3. `feed_i16` at 16,000 Hz is accepted as is, and feed states 0 to 3 mean what the
   contract says.
4. A new session can be started as soon as `finish` has returned and the old session is
   destroyed, in the same process, without reloading the model.
5. The parent's `voice/` crate builds for Android with the NDK for `aarch64` and
   `armv7`, and builds the stub for `x86_64`. This change adds the Android build script
   and JNI file; if the parent wants to own those files, only their owner changes.
6. The parent's fetch script stages the model as `build/voice-runtime/voice-model.bin`,
   whichever model is pinned.
7. `neptype_engine_voice_text` exists in the engine library Android already links, takes
   `flags` as its last argument, and its result can be read with the existing result
   accessors. The JNI adapter's ABI check accepts version 3 and later.
8. The parent's third-party notice text covers Android, and its draft policy wording
   (Decision 9) is the starting point for the policy edit.
9. Cactus needs nothing an isolated Android process lacks (no writable directory, no
   network, no permissions). The parent's no-files test is the evidence; it runs on
   macOS and Linux only.
10. `shared/voice/strings.json` holds the Beta label words and
    `shared/voice/analytics-schema.json` the `voice_dictation` fields and values, with a
    check a JVM test can run.

Contract points that do not touch Android: the runtime library path and error `-8`
(Android links the runtime in), and the composer's `voice` and `voiceRestore` actions
(typing pads only; the Android typing pad gets no voice typing in this change).

Deviation: where Android cannot meet the contract as written.

- **`undone`.** Never reported; a host undo is seen as `deleted` (Decision 12).

Readings: the contract is met, in Android's own way.

- **Practice with the switch off.** The guide leaves the screen out for a person who has
  switched voice typing off, because "Use it in any app" would be untrue.
- **Restore.** Only the last phrase of a dictation gets it (Decision 8). The parent now
  says that is enough where the listening UI covers the place restore is offered.
- **`neptype_voice_supported()` in the keyboard.** The mic key is decided from a
  per-ABI build constant, because the keyboard process never loads the voice library.
  The voice process checks `neptype_voice_supported()` when it starts.
- **How long a load failure hides the key.** The parent asks for at least until the process
  that loads the model restarts. On Android that process ends after an idle minute, and a
  key that comes back to fail again each time would be worse, so this change chooses the
  longer wait: until the keyboard process restarts.
- **Analytics path.** The event is not sent when the dictation ends. The keyboard notes
  it when the outcome window closes and the app sends it later, as it does for keyboard
  days. A dictation that never turned the microphone on notes nothing.
- **Outcome `unknown`** also when the caret was moved between phrases, and in fields
  that ask for no personalised learning.
- **System dictation in English mode.** Android can hand over to an installed voice
  input method; this change does not offer it (Decision 2).
- **Nepali labels of the two word-rule settings.** Not shown: the Android keyboard's
  settings panel is in English throughout.
- Partial text is shown in the keyboard's panel only, never as composing text.
- The model stays in the bundle for `x86_64` devices because asset packs are not split
  by ABI (Decision 9).

## Risks / Trade-offs

- [Two processes and a pipe are more code than one thread] → The controller is pure and
  fully unit-tested; the service is small; the fallback (a normal second process) keeps
  the same interface.
- [Cactus may not run in an isolated process] → Device check 7 early in implementation;
  fallback is a non-isolated `:voice` process, losing only the enforced no-network
  property, which the parent's symbol checks still cover.
- [Starting the voice process and loading the model takes seconds on first use] →
  Listening starts as soon as the recorder does and audio is queued; the process is kept
  for 60 s between dictations.
- [The keyboard may not be allowed to record or to start the permission activity on some
  Android version or vendor skin] → Device checks 1 to 3 on the emulator;
  vendor skins and other versions stay untested; the panel can fall back to naming the Settings path.
- [42% word error rate will disappoint some users] → It ships labelled Beta, and the
  "Voice typing" switch removes the key for people who do not want it.
- [An open microphone that keeps inserting text surprises people] → The panel covers the
  keyboard for the whole dictation, Android's microphone indicator is on, 8 s of
  silence ends it, and 5 minutes ends it whatever is heard.
- [A load failure hides the mic key until the keyboard process restarts, which can be
  days] → A deliberate choice, stricter than the parent's rule; the settings switch stays, and Help's line is the
  place to explain it if device checks show it happens.
- [Dictation notes are a new thing the keyboard stores] → Bucket names only, capped,
  deleted when the switch is off, covered by a test that no text can reach a record.
- [People used to the gear at the far right tap the mic instead] → The first tap only shows
  the permission explanation, and nothing is recorded before "Allow". Later taps open a
  panel with Cancel. The gear is one slot to the left.
- [The gear moves when the mode chip goes to or from `EN`] → Accepted; the mic key is the
  one that must not move, and `EN` keeps today's bar.
- [Three words are narrower on every phone, and phones under about 387dp lose the emoji
  beside them] → The arrow lists every word in full and the emoji key is unchanged;
  screenshots at 320 and 360dp decide whether 56dp is right.
- [Download size estimate is wrong] → A build check fails at 200 MB or more; about 23 MB
  of headroom at worst.
- [`x86_64` devices download an unused model] → Accepted for now; stated in the pull
  request.
- [Rotation cancels a dictation] → Accepted; stated in the spec.
- [2.5 GiB threshold excludes phones that would cope, or includes ones that will not] →
  A real 3 GB phone and the keyboard-process memory scenario, both open; the threshold is one
  constant.
- [TalkBack speech is recorded] → Device check 12; no "Listening" announcement.
- [README size section goes stale] → The maintainer has approved editing
  `platforms/android/README.md` in the implementation pull request.

- [Some people meet the microphone question in setup and deny it] → It comes only after
  their own tap, denial never blocks setup, and the keyboard asks again when its mic key is
  tapped, while Android still allows that.
- [One more setup page makes more people leave the guide early] → It is skippable with one
  tap and comes after the pages that matter for typing.

## Migration Plan

1. Land the bar slot, availability, panel and controller against a fake voice link, with
   the mic key forced off by the build constant `VOICE_TYPING_ENABLED` (false), which is
   part of reason 2.
2. Add the voice process, JNI and packaging once the parent's library and fetch script
   exist, and in the same pull request make the Android CI job fetch the voice runtime
   and build the voice library before Gradle runs; run the device checks.
3. Turn the mic key on in debug builds, and in a release only when it is built with
   `-PneptypeVoice`: voice typing may not be public before the accuracy mark is met, and
   merging must not decide that. A release without the flag has no model, voice library or
   microphone permission either. The constant also
   hides the settings switches, the practice screen, the Help card and the new privacy
   wording while it is false. Existing users see the key after the update; nothing asks for the
   microphone until they tap it.

Rollback: set the availability function to always unavailable (one line) to hide the
key; or remove the asset pack and libraries from packaging. Typing is untouched in both
cases. The permission stays declared until a later release removes it.

## Decided by the maintainer (2026-12-24)

Relayed through the parent change's session.

- The mic key goes where Gboard has its microphone: "same on android phone, wherever
  gboard has it's microphone icon, let's put it there". This replaces the earlier approval
  of a key left of the gear (Decision 1).
- The isolated second process is the default, with a normal second process as the
  fallback if Cactus cannot run isolated (Decision 4).
- The memory floor is 2.5 GiB for now and is adjusted after measuring.
- The model ships with the app. An optional download was considered and dropped.
- Setup gets one skippable screen to practise voice typing, with the approved states and
  words, and Help gets a voice typing card.
- Voice typing is off on the lock screen.
- The "Voice typing" switch is on by default.
- Handing over to the phone's own voice input in English mode is left for a later change.
- `platforms/android/README.md` may be edited in the implementation pull request.
- `x86_64` devices may download a model they cannot use.
- The maintainer fills in the Play Console forms, from text drafted for them.
- Release order: Mac, Android, Windows, iPhone, Linux. Android carries the analytics part
  of the privacy policy.
- Android is tested on an Android 15 arm64 emulator with 3 GB of memory. The budgets stay
  unverified, and the release notes say so.
- `ended_by` has the value `interrupted`. Restore for the last phrase only is enough.
- 5 minutes is the cap for one dictation, for now.
- From the parent: the feature ships as Beta, the mic key is hidden in English mode, and
  content-free analytics are wanted with all their fields.

- `armeabi-v7a` phones are included, as an untested Beta. The pull request states the gap.
- Building this is not releasing it. Voice typing stays out of public Android releases until
  the accuracy condition the maintainer set is met.

## Open Questions

None.
