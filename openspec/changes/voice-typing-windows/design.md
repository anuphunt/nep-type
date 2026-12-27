# Design

## Context

See `proposal.md` for the motivation and `specs/windows-voice-typing/spec.md` for the
behaviour contract. Shared decisions (model, runtime, bundling, no network, no stored
audio) come from the parent change `voice-typing-core` and are not reopened here.

What the Windows code looks like today (read for this design):

- `platforms/windows/tsf/live_service.cpp` is an in-process TSF text service. Windows
  creates one per UI thread of every app that has NepType selected. It refuses the
  secure desktop in `ActivateEx` (`TF_TMAE_SECUREMODE`). Shortcuts (`Key::mode()`) are
  recognised in `OnKeyDown` without TSF preserved keys. All edits made for a key are
  synchronous (`TF_ES_SYNC | TF_ES_READWRITE`); asynchronous sessions exist only to end
  a composition (`cleanup`) or to read the caret for the suggestion window
  (`lookup_ready`, `TF_ES_ASYNCDONTCARE | TF_ES_READ`).
- Work that must not block a key already runs on a worker thread
  (`CandidateLookups`) and reports back through a hidden message window (`notify_`,
  `kLookupReady`). `Deactivate` waits for that thread so nothing of the DLL outlives the
  service.
- `tsf/field_policy.h` `allows_conversion()` decides, inside an edit session, whether a
  field may be converted (password style, input scopes, read-only, console classes).
- `tsf/owned_range.cpp` owns the composition: `begin`, `apply`, `finish`, `around`.
- The text service finds its engine beside its own DLL
  (`module_path().parent_path() / "NepTypeEngine.dll"`), in
  `Program Files\NepType Keyboard\versions\<version>-<generation>\`, a folder whose
  access list `installer/keyboard_setup.cpp` checks (`protected_directory`).
- `main.cpp` is the typing pad `NepType.exe`. With `--background` it sits in the
  notification area for update checks, is single-instance (`Local\NepType.Pad`), links
  WinSparkle in release builds, and lives in `Program Files\NepType`, a different folder
  from the keyboard payload.
- The installer payload is hash-bound: `installer/bind_payload.py` writes
  `keyboard_payload.h`, `keyboard_setup.cpp` checks `expected_*` in `stage` and
  `validate`, and lists files again in `payload_files` and `cleanup`. `package.ps1`
  refuses unexpected payload files; `verify.ps1` compares installed bytes.
  `architecture()` and `ArchitecturesAllowed=x64` refuse anything but native x64.
- The build is CMake with MSVC and the static runtime
  (`CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded"`); the 32-bit keyboard is a second,
  keyboard-only tree (`NEPTYPE_KEYBOARD_ONLY`).

Constraints: no language logic outside `engine/`; never lose the user's text; no
clipboard injection; the repository is public; markdown files change only with the
maintainer's approval by name.

## Goals / Non-Goals

**Goals:**

- Decide where recording and inference run, who starts that process and when it ends.
- Define a pipe between the text service and that process that another user, a remote
  client, a lower-integrity process or an imitation server cannot use.
- Define how dictation starts and stops, what the person sees, and how the text reaches
  the app with undo and the caret intact.
- Make 32-bit apps work without a 32-bit engine.
- Record how the Cactus engine is reached from an MSVC program (the core's
  `libcactus.dll` route), how its two files are loaded safely, and the checks that
  remain.
- Say exactly what the installer must carry and verify.

**Non-Goals:**

- Anything the core owns: vendoring, the voice library's C ABI, silence gating,
  language, text post-processing and spacing, the privacy rules themselves.
- Voice typing in the pad window, ARM64 Windows, elevated apps, AppContainer apps.
- Code signing. The installer and its binaries stay unsigned previews as today.

## Assumptions about voice-typing-core

This change follows the "Platform contract", Decisions 11 to 13 and "Decided by the
maintainer" in `openspec/changes/archive/2026-12-25-voice-typing-core/design.md`, the synced
specs under `openspec/specs/voice-*` and
`openspec/changes/archive/2026-12-25-voice-text-normalization/`. Both changes are merged;
task 1.1 compared this design with `main` on 2026-12-27. The Mac version (merged) is the
model for what a dictation does where this design leaves a detail open.

What this change takes from the core, unchanged:

| From the core contract | How Windows uses it |
| --- | --- |
| Voice library `neptype_voice`, header `shared/include/neptype_voice.h`, ABI version 1 | Loaded only by the helper, as `neptype_voice.dll`. No Windows code includes `cactus.h` or links `libcactus.a`. |
| On Windows the voice library is an MSVC build that uses Cactus's own `libcactus.dll` (from the pinned `win_amd64` wheel). It is not a link-time dependency of anything: the platform gives its absolute path with `neptype_voice_set_runtime_library` and the voice library opens it during load after a SHA-256 check; error `-8` when it is missing, not the pinned file or not loadable; fallback is the static archive with an LLVM MinGW build | The installer ships `libcactus.dll` beside `neptype_voice.dll`; the helper passes its path and never loads it (D11, D13). |
| `neptype_voice_supported()`, `neptype_voice_load_path` (lazy, off the UI thread, checks the model itself) | The helper calls them on a worker thread at the first dictation; the helper adds no model check of its own. |
| The model is packaged as `voice-model.bin`; its identity comes from `neptype_voice_model_id()` (Decision 11) | The installer and the helper use that file name only. No Windows file names the model, its size or its hash (D13, D17). |
| `session_start(sample_rate)`, `feed_i16` / `feed_f32` | WASAPI capture at 16000 Hz, D7. |
| Feed state `2` (pause of 2.0 s after speech) and `3` (120 s limit); continuous dictation built from sessions, strictly one after another; microphone off on a second press or cancel, after 8 s of fed audio with feed state `0` (counted by the platform), after a session that finishes `no_speech`, `limit` or `error` (a `limit` phrase is inserted first), on a field or app change, on a key that types a character, and 5 minutes after the dictation started (here: after capture began) | D4, D7 and the spec's "Dictation continues phrase by phrase" and "The microphone always turns itself off". The helper adds no silence or length rule. |
| `partial` (polled at most 5 times a second, display only) | Shown in the indicator only. |
| `finish` JSON with status `ok`, `no_speech`, `limit`, `cancelled`, `error` and `code`; `neptype_voice_last_error_code()` | Mapped to the protocol's `phrase` and `state` messages (D4); the code is shown beside "not available" for bug reports (D17). |
| `cancel` may be called from another thread while `finish` waits; cancel restores the document to the start of the current session only, earlier phrases stay | Escape and Cancel take effect at once, also while a phrase's text is being produced (D4). |
| No verified unload; about 100 MB while a session runs | The helper's idle exit is what gives the memory back. |
| Engine call `neptype_engine_voice_text(engine, raw, before, after, mode, flags)` (typing engine ABI 4 on `main`; a platform only adds the binding): `output` is the exact text to insert, candidate 0 the unchanged transcript when it differs; flags bit 0 "English words in English" and bit 1 "Numbers as digits" (rules and Nepali labels in `voice-text-normalization`, both on by default), bit 2 the platform's effective Nepali digits setting. When the call gives nothing for a transcript that is not blank, the transcript itself is inserted, as on the Mac | Called by the text service in the host app with its own engine, so document text never goes to the helper (D8). The settings are stored and passed by Windows (D16). |
| NepType's mic key is not offered in English mode; the system's own dictation may be offered, labelled as the system's | D5. |
| One skippable practice screen in the first run and from the settings, nine states, one phrase, shared wording; a settings entry with an on/off switch (Decision 13, `voice-practice` spec) | The pad shows it and the helper listens (D21); the switch and the first-press question share one value (D22). |
| Beta label ("Beta", Nepali "बिटा") wherever voice typing is introduced, described or switched on; the strings are in `shared/voice/strings.json` | D15. |
| One content-free `voice_dictation` event per microphone-on period, only where the platform already has analytics (schema in `shared/voice/analytics-schema.json`) | The Windows keyboard has none, so none is sent and the schema file is not used (D17). |
| Budgets: 100 MB, 4 s load, 1.5 s for 15 s of speech, on a reference device each platform names | D18. |
| Rules: nothing in the document before `finish`; one edit per phrase; pending Roman word ended before the session starts; stale results re-read or dropped; transcript restorable; audio and text never written to a file, log, clipboard or analytics; no network permission; language fixed | Each has a Windows requirement in the spec. |
| `THIRD_PARTY_NOTICES.md`, and "every package ships both licence files and the notice" | The installer copies the licence and notice files the fetch script stages (D13). |
| The mic key is offered only when the library is supported, the model is present and the runtime library was found; never in a secure or literal field; a desktop input method may offer it in a field of unknown kind, on a deliberate action only; after a load failure, not retried until the process that loads the model restarts | D10 and D11. |
| Typing a character ends a dictation on desktops; the phrase is inserted, then the typed characters in order; none is lost | D20. |
| The first platform to ship a mic key (the Mac) carries the voice section of the privacy policy; the first whose app sends the event (Android) carries the analytics sentences | Neither is Windows; D19. |
| Typing pads insert through the composer (`voice` action with `selectionEnd`, `voiceRestore`) | Not used: voice typing in the Windows pad is out of scope. |

Points where Windows differs from the contract or reads it in a particular way. C2 to
C6 were confirmed by the core session on 2026-12-24, and C7, C8, C9 and C11 were
settled by the maintainer's answers of the same day (relayed by the core session):

- **C1. Toolchain.** The core's route is an MSVC-built `neptype_voice.dll` plus Cactus's
  own `libcactus.dll`, opened at run time by path. The core's `voice-windows` job runs it
  on GitHub's Windows machine; task 1.2 here repeats it from the helper's own loader, built
  with the static runtime. No LLVM MinGW
  toolchain or `gnullvm` Rust target is needed on the main route. If it fails, the
  core falls back to the static archive with an LLVM MinGW build of the voice DLL;
  Windows then ships one file fewer and nothing else here changes (D11).
- **C2. The 32-bit text service links no voice library, not even the stub, so the
  core's stub is unused on Windows.** The core says unsupported architectures link the
  stub and hide the mic key. On Windows the 32-bit text service never calls the voice
  library at all; it talks to the 64-bit helper. So no `i686` stub is packaged and
  32-bit apps on x64 Windows do get voice typing. The core's "32-bit Windows has no
  voice typing" is about a 32-bit Windows system; NepType's installer refuses to
  install there at all, so there is no such package and nothing to leave out of it.
  ARM64 Windows also stays without voice typing because the keyboard itself is not
  installed there, although the core pins a `win_arm64` `libcactus.dll` (D12).
- **C3. Text that cannot be inserted.** The core says a result whose field is gone is
  discarded, and that the platform never puts a transcript on the clipboard by itself.
  This change leaves the text readable in the indicator until it is closed, with a Copy
  control that only the person can press; the core allows both.
- **C4. "One-step restore in the place it offers restore typed letters, or its own
  equivalent".** The Windows keyboard has no such place. This change adds a two-row
  choice in the candidate window after each phrase.
- **C5. No analytics on Windows.** Decision 12's `voice_dictation` event and its
  outcome measurement are not implemented on Windows (D17).
- **C6. No handover to Windows' voice typing.** In English mode NepType only names
  Win+H; it cannot start it (D5).
- **C7. No retry after a load failure (matches the core).** Windows has a shortcut,
  not a key, and the process that loads the model is the helper. After a failed load
  the helper does not try again and answers every later press with "Voice typing is not
  available" until the helper process has exited and been started again (idle exit,
  sign-out or an upgrade); the core now says "until the process that loads the model
  restarts". The shortcut is still consumed,
  so the person gets the message and not a stray key press in the app.
- **C8. Fields the app does not describe (allowed by the core).** TSF tells the text
  service a field's kind only through the input scopes the app declares. When an app
  declares none, or labels a code field as plain text (Windows has no input scope for
  one-time codes), voice typing is offered, as typing conversion is today, provided the
  window is not a password control or a console (D10). The core allows this for desktop
  input methods when dictation starts only from a deliberate action, which the shortcut
  is, and accepts that an undeclared password field may allow dictation.
- **C9. Model on disk twice.** The core's packaging rule says a package includes the
  model exactly once, uncompressed. The installer holds it once, compressed with the
  rest of the installer as every file is; after installation it is uncompressed and
  present twice, in the payload folder and in the version folder (D13). Accepted by the
  maintainer.
- **C10. Test clip.** The Windows smoke test uses the core's recorded-audio fixture
  runner and one of its clips.
- **C11. A caret move ends the dictation (stricter than the core).** The core lets a
  platform re-read the surrounding text and insert when the caret moved. The maintainer
  chose for Windows to end the dictation on any selection change NepType did not make,
  because a host may keep one TSF context for several fields (D8). The phrase in
  progress is then shown as not inserted, also after a click or an arrow key inside the
  same field.

- **C12. Practice listens through the helper.** The pad is another client of the helper
  (D21). The core's Decision 13 allows this where a helper owns the microphone.

Findings passed to the core session through the shared notes: the engine source is
private, an official `libcactus.dll` exists inside the Python wheel, the minimum
processor is unknown, and Nepali is not in Cactus's documented language list.

## Decisions

### D1. One helper process, new, separate from the pad

Recording and inference run in a new program, `NepTypeVoice.exe`, x64, one per
signed-in session.

Why not inside the text service: the DLL runs in every host app. Loading the model
once per app, opening the microphone from inside Word or a browser (so Windows would
name that app as the one listening), and running inference on the app's threads are all
wrong, and there is no 32-bit engine at all.

Why not the pad `NepType.exe`: it would work, but

- the pad links WinSparkle and checks the network for updates. A process that holds the
  microphone and has no network code can be checked mechanically (import tables); a
  process that has both cannot.
- the pad lives in `Program Files\NepType`, not beside the text service, so the text
  service would need a second trusted location and the two could be of different
  versions after an upgrade that deferred files to a restart.
- the pad is always on for people who enabled Start with Windows; the model should not
  sit in memory for people who never dictate.
- a crash in the engine would take the pad and an unsaved draft with it.

Why not a Windows service or COM local server: a service runs in session 0 and cannot
use the person's microphone session or show the indicator; COM activation adds
registration and launch-permission surface for no gain over a pipe. Both rejected.

### D2. Lifetime: started on demand, exits when idle

For a practice the pad starts the helper in the same way, from the registered keyboard's
folder (D21). Otherwise the text service starts the helper with `CreateProcessW`, by
full path, from its own DLL's folder, with no inherited handles and an empty command
line, on its voice worker thread and never on the thread that handles keys. The helper
exits 10 minutes after the last dictation when nothing is waiting in the indicator, and
at session end (`WM_ENDSESSION`). A session-local mutex plus the first-instance pipe
flag keep it to one per session.

Not started at sign-in: that would add a second start entry and a resident process for
a feature many people will not use. The cost is a start delay on first use, hidden by
D7 (audio is captured while the model loads).

A process started by a host app inherits that app's token and job. Consequences, each
handled in the spec:

- Elevated host: the helper would be elevated. The text service checks its own
  process's integrity level first and does not start or contact the helper at high
  integrity or above (D10).
- AppContainer or low-integrity host: it cannot start the helper usefully, and must not
  be able to drive it. Same check, same refusal.
- Host inside a job: the text service asks for `CREATE_BREAKAWAY_FROM_JOB` and, if
  Windows refuses that flag, starts the helper without it. The helper may then end when
  the app's job ends; the next dictation starts a new one. If the job forbids child
  processes, starting fails and the spec's "Voice typing is not available" applies.
  Which common apps put their main process in such a job is UNVERIFIED (task 9.7).
- Microsoft Defender's attack-surface rule that blocks Office apps from creating child
  processes would stop Word and Excel from starting the helper where it is enabled. How
  common that is is UNVERIFIED (task 9.7). A helper already started from another app
  still serves them.

- Packaged desktop apps (Windows 11 Notepad is one): a child process may keep the
  package's identity, may have its `HKCU` writes redirected to the package's private
  store, and may end with the package. If so the saved opt-in would not be seen by the
  tray menu or by a helper started from another app. UNVERIFIED (task 9.7 records the
  helper's identity, lifetime and where the value lands). If confirmed, the helper is
  started with the desktop-app breakaway policy
  (`PROC_THREAD_ATTRIBUTE_DESKTOP_APP_POLICY`) or through the Explorer route below.

Alternative considered: have Explorer start the helper (the `IShellDispatch2` desktop
technique) so it never inherits a host's token or job. Rejected for now: cross-process
COM from a text service inside arbitrary apps is a new risk, and the integrity check
already covers the dangerous cases. It stays an option if task 9.7 finds common apps
where the helper cannot be started.

When the helper is not running: the shortcut starts it. When it cannot be started,
reached or trusted, or runs an incompatible protocol version: nothing is recorded, the
text service itself shows one line near the caret using the existing mode-note window
(`window_.show_mode` style), and typing is untouched. Voice notes are longer than a
mode name, so they get their own duration (until the next key press, at most 10 s; the
mode note's is 2 s). A note raised off a key press (helper killed, helper never
answered) has no edit session to read the caret from: it uses the caret rectangle last
sent to the helper for that dictation, or the foreground window's lower left when there
is none.

"Starting" is bounded: if no `hello` has come 5 s after the press, the client gives up,
stops claiming keys and shows "Voice typing is not available".

`Deactivate` must not hang the host. The client uses overlapped pipe I/O with a cancel
event; `Deactivate` and `close_lookups` set the event, cancel the I/O and then join the
worker, so the join returns whether or not the helper answers.

### D3. Named pipe with a user-only access list and a medium label

Pipe name: `\\.\pipe\NepType.Voice.<session id>.<user SID>`. Pipe names are shared by
all sessions on the PC, so both parts are needed.

Server side (helper):

- `CreateNamedPipeW` with `FILE_FLAG_FIRST_PIPE_INSTANCE` on the first instance (a
  squatter makes creation fail instead of sharing the name),
  `PIPE_REJECT_REMOTE_CLIENTS`, message mode, a 64 KiB buffer and overlapped I/O.
  Several instances are served, so an idle client cannot keep others out; a client that
  sends no valid `hello` within 2 seconds is dropped.
- Security descriptor `D:P(A;;GA;;;<user SID>)S:(ML;;NWNR;;;ME)`: only this user; no
  Everyone, Anonymous or ALL APPLICATION PACKAGES entry, so an AppContainer is denied by
  the access list; the medium mandatory label with no-write-up and no-read-up denies low
  integrity. That Windows enforces no-read-up on a pipe is UNVERIFIED (task 5.2), which
  is why the next check does not rely on it.
- After connect and before reading any request: `GetNamedPipeClientSessionId`, then the
  helper impersonates the pipe client (`ImpersonateNamedPipeClient`), reads the thread
  token (user, integrity level, AppContainer flag) and reverts. A client in another
  session, of another user, in an AppContainer, below medium integrity, or at high
  integrity or above is disconnected (medium and medium-plus are admitted, as the spec
  says). High integrity is refused so an elevated app can never be fed
  text by a medium-integrity process through NepType.

Client side (text service):

- `CreateFileW` with `SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION`, so a false
  server cannot act as the user. Identification level is enough for the helper to read
  the token.
- `GetNamedPipeServerProcessId` and `GetNamedPipeServerSessionId`, then
  `QueryFullProcessImageNameW`: the server's file must be `NepTypeVoice.exe` in the
  text service's own DLL folder or, when that folder is a version folder
  (`...\versions\<version>-<generation>`), in a sibling version folder. The allowed
  folders are worked out from the DLL's own path, never from `FOLDERID_ProgramFiles`,
  which is `Program Files (x86)` inside a 32-bit process. Accepting sibling version
  folders lets an app that still holds an older text-service DLL use the helper a newer
  one started, and the reverse; the protocol version decides whether they can talk. The limit:
  after an upgrade setup removes the voice files of the older folder (D13). An app that still
  holds the older DLL can then use a helper that is already running but cannot start one, and
  if its text service is activated only then, it has no voice typing until the app restarts.

Trust boundary, stated plainly: any program running as the same user at medium
integrity can connect and ask the helper to listen. That is the Windows desktop
boundary: such a program can open the microphone itself, so the pipe gives it nothing
new. What limits abuse is that the helper never records without its indicator and
returns text only to the client that asked. A dictation records only after the person has
turned voice typing on.

A practice is not gated by that answer, so it has a gate of its own (core Decision 13: a
message alone must never open the microphone). The helper takes the client's process
(`GetNamedPipeClientProcessId`), keeps a handle to it, and accepts kind practice only when
`QueryFullProcessImageNameW` gives the installed pad and the foreground window belongs to
that process. The keyboard setup program, which runs elevated, records the pad's path in
`setup.ini` under Program Files, where a program without administrator rights can change
neither that file nor the pad. Without a recorded pad (a developer's ZIP) there is no
practice. The remaining limit is Windows' own: a program of the same user can send the pad
a simulated click or inject code into it, and such a program can open the microphone
without NepType. For a dictation the client is whatever app the person types in, so it
cannot be checked this way; there the saved answer and the indicator are the limits.

Alternatives considered: a per-dictation anonymous pipe (cannot be shared by many text
services); window messages or `WM_COPYDATA` (no caller identity; UIPI rules are
coarser); COM (D1); sockets on localhost (network stack in a process that must have
none).

### D4. A small fixed protocol, one session after another

Length-prefixed messages, version first, fixed-width little-endian fields, no pointers
or `size_t`, so a 32-bit client and a 64-bit server agree by construction.

| Direction | Message | Fields |
| --- | --- | --- |
| client → helper | `hello` | protocol version |
| client → helper | `start` | token (random 128 bits), kind (dictation or practice), rectangle in physical screen pixels to stay clear of: the caret, or for practice the pad's practice window |
| client → helper | `stop` | token |
| client → helper | `cancel` | token |
| client → helper | `answer` | token, turn on (Enter in the asking state) |
| client → helper | `result` | token, phrase number, inserted or not inserted, new caret rectangle, rectangle of the transcript choice window when it is showing |
| helper → client | `hello` | protocol version, voice available or the reason it is not |
| helper → client | `state` | token, one of: asking, declined, getting ready (practice only), listening, finishing, ended (with a reason: stopped, silence, nothing heard, length limit, time limit, focus or caret changed, not inserted, device lost, no microphone, microphone in use, sound system not reachable, not enough memory, microphone access off, session locked, replaced by another dictation, switched off, cancelled, failed with the library's error code) |
| helper → client | `level` | token, loudness 0 to 100, at most 10 times a second; practice only |
| helper → client | `phrase` | token, phrase number from 1, status (`ok` or `limit`), UTF-8 raw transcript |

A dictation is one token. Inside it the helper runs one voice-library session after
another (contract: continuous dictation):

1. Capture runs on its own thread and appends to a queue. A session thread feeds the
   queue to the current session and counts the audio it has fed.
2. On feed state `2` or `3`, or on `stop`, the session thread calls `finish` for that
   session. On state `2` capture keeps appending to the queue meanwhile; on state `3`
   and on `stop` capture closes first.
3. `finish` returns. `ok` with text becomes the next `phrase` and, if the session ended
   on state `2`, the thread destroys the session and, while the microphone is on or
   audio is queued, starts the next one and feeds it the queued audio first. When the
   microphone is off and the queue is empty, it calls `finish` for that last session.
   `limit` with text becomes the last `phrase` and the dictation ends. `no_speech` and
   `error` send no phrase and end the dictation.
4. The microphone turns off, and the queue stops growing, on `stop` or `cancel`; when a
   session has been fed 8 s with feed state `0` throughout; when `finish` returns
   `no_speech`, `limit` or `error`; on `stop`, which the client also sends for a
   character key (D20), or on a broken pipe, which is also how a focus or caret change
   arrives; on a
   `result` of "not inserted"; on session lock, disconnect or a lost device; when
   `session_start` or `feed` fails, which is treated as `error`; and 5 minutes after
   capture began, measured by the helper's own timer, whatever the library reports; and at
   the two limits of D7, no audio for 3 s and a `finish` that does not return. Time
   spent on the question or on opening the device does not count.
5. For every one of these reasons except `cancel`, `no_speech`, `limit` and `error`, the
   queue is run to its end as in step 3, so speech begun while the phrase before it was
   being finished is transcribed too. `ended`, with its reason, follows the last `phrase`.
   After a lock, a disconnect or "not inserted" these texts go to the not-inserted list.
   A `start` from another app captures at once; its first session waits until the earlier
   dictation's queue is done, because sessions never overlap.

After a session lock or disconnect the helper sends no `phrase` at all: a text that
`finish` returns then goes straight to the indicator's not-inserted list. A locked
session can still have TSF focus on the context, so only the helper can stop that
insertion.

The contract requires sessions strictly one after another: the helper finishes and
destroys a session before the next `session_start`, and the queue is what keeps the
audio meanwhile.

`cancel` (Escape, the indicator's Cancel, voice typing switched off, a lock during a
practice; a newer `start` is not a cancel): the window thread calls
`neptype_voice_session_cancel` on the current session, which the contract allows from
another thread while `finish` waits, clears the queue and sends `ended: cancelled` at once.
The engine still runs the transcription to its end (D11), so `finish` returns `cancelled`
later, on the session thread, and nothing waits for it. A dictation started meanwhile
captures at once; its audio waits in the queue, as it does while the model loads, until the
old session has been destroyed.

Partial text is not sent to the client: it is shown only in the helper's indicator, so
unfinished text never enters the host app. The helper keeps each phrase text in memory
until the client answers `result` for it; "not inserted", a broken pipe or no answer
within 10 seconds turns the microphone off and makes the indicator show that phrase and
any later one as not inserted (spec: "Text that cannot be inserted is shown, never
misplaced"). The client's own limit is shorter and measured from the same point: its
worker thread stamps the phrase when it arrives, and the edit session writes nothing if
more than 5 s have passed since then. An app whose UI thread stalled for longer than
the helper waits therefore cannot insert the phrase when it wakes, so a phrase is never
both inserted and listed as not inserted. The rectangles in `result` (the caret line
and, when showing, the transcript choice window, which the host draws and may flip
above the caret near a screen edge) are what the indicator keeps clear of.

The client inserts phrases strictly in order: it requests the edit for phrase n+1 only
after the edit for phrase n has run or been given up.

Each dictation has a connection of its own, opened at the press and closed by the client when
the dictation is over for it: also when focus or the caret left, a phrase could not be
inserted or the held characters had to go in first. A connection that closes without `cancel`
is the broken pipe above, so the helper needs no other message to keep and show the rest.

One dictation at a time per helper. A `start` from another client while one is active
ends the first as a focus change would: its capture stops and its text not yet inserted
is shown as not inserted. Not-inserted lines are never removed by a new dictation: they
stay in the indicator, with Copy, beside the new listening state until the person
closes them.

The codec and the client's state machine are plain C++17 in `include/`, with no Windows
headers, so `tests/run.sh` covers them on any system, like the other portable tests.

### D5. Shortcut Ctrl+Shift+Alt+M, handled like the mode shortcuts

It is recognised in `OnKeyDown` next to `english_switch()` and `nepali_switch()`, after
the `allows_conversion` check, which is what makes it pass through untouched in
protected fields. `OnTestKeyDown` claims it the same way it claims `value.mode()`.

While a dictation is active for a context, `OnTestKeyDown` claims every non-modifier
key. Without that, Escape, arrows and every key in English mode would never reach
`OnKeyDown` (today it claims only mode keys, text keys outside English mode, and keys
during a composition). Character keys end the dictation and are held until the phrase
is in (D20), so no word can be open when a phrase arrives. The full table is in the spec
("Keys and requests in each dictation state").

English mode (contract: NepType's mic key is not offered there). A shortcut has no key
to hide, so the shortcut is consumed and the text service shows a note that names
Windows' own voice typing and its key, Win+H, as a Windows feature that may use the
internet. NepType cannot hand over to it: there is no documented call by which a text
service starts Windows voice typing (UNVERIFIED that none exists; none is known from
the TSF and input interfaces this code uses). Sending a simulated Win+H with `SendInput`
was rejected: the keyboard injects no key presses today, and whether Windows honours an
injected Win+H is itself UNVERIFIED. Win+H already works with NepType selected, so the
note is enough. Whether Windows' voice typing offers Nepali is UNVERIFIED and does not
matter here.

Win+H: Windows handles Win-key combinations before a text service sees them, and
NepType registers no hotkey, so there is no clash by construction; the spec still has a
scenario because it is the obvious thing for a tester to try.

Why this chord: it sits in the family already used (Ctrl+Shift+Space,
Ctrl+Shift+Alt+Space), M for microphone. Ctrl+Shift+M alone is taken by Teams (mute)
and browsers. Whether Ctrl+Shift+Alt+M clashes with a common app is UNVERIFIED (task
9.6). The maintainer approved the chord on condition that this test finds no clash.

Rejected: a language-bar button (the language bar is hidden by default on Windows 10
and 11); a tray-menu "start" item (clicking the tray moves focus away from the field
the text should go to). The tray menu gets only the settings items and the hint, and the
pad's More menu the same settings items.

The on/off choice is `HKCU\Software\NepType\Keyboard\VoiceTyping` (DWORD), next to the
existing `NepaliMode`. The
text service reads it at each press and leaves the key to the app when it is off; the
helper reads it again before recording (D22).

### D6. The helper owns the indicator

The process that holds the microphone draws the indicator, so the two cannot disagree:
a hung or crashed app cannot leave the microphone open with nothing on screen. The
window is `WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW`, per-monitor DPI aware,
placed from the caret rectangle in the `start` message (or centred low on the
foreground window's monitor when the app gives no rectangle).

States: asking (first use), listening (with the partial text of the phrase being spoken;
this state lasts through earlier phrases being produced and inserted), finishing
(microphone off, last phrase on its way), nothing heard, length limit reached, stopped
after 5 minutes, microphone disconnected, text not inserted (read-only, one line per
phrase, with Copy and Close; it can be shown together with listening), and one-line
failures (no microphone, privacy setting, not supported on this PC, not available with
the error code). The asking state is answered by mouse or by Enter (Turn on) and Escape
(Not now), which the text service forwards because the indicator never takes focus; the
indicator's text and its screen-reader announcement say so. Nothing in the indicator
writes to the clipboard by itself; its Copy control, shown only for text that was not
inserted, writes the shown lines when the person presses it (C3).

The text service shows its own one-line notes only for cases where there is no helper
to show them: cannot start, cannot trust, incompatible helper version ("Restart voice
typing: sign out and in, or wait a few minutes"), not available in this app, and the
English-mode note.

The caret rectangle is converted to physical pixels in the text service before it is
sent, because a host that is not DPI aware reports virtualised coordinates and the
helper is per-monitor aware.

Windows also shows its own microphone-in-use icon for desktop apps and lists them on
the microphone privacy page. The helper's version resource carries the description
"NepType voice typing" so that listing is recognisable (the exact wording Windows shows
is UNVERIFIED, task 9.4).

### D7. Capture with WASAPI, converted by Windows

Default capture endpoint, shared mode, event driven, with
`AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY` so
Windows delivers 16 kHz mono 16-bit PCM, which the core accepts directly
(`session_start(16000)`, `feed_i16`). No capture effect is requested or disabled: the
endpoint's processing stays at the system default, as the core requires. Each WASAPI
packet (about 10 ms) is gathered into chunks of 100 ms before `feed`. Capture starts as
soon as the person presses the shortcut; frames wait in the helper's memory while the
model loads (budget 4 s; Windows timing UNVERIFIED) and are fed once the session
exists, so nothing spoken early is lost. That wait is capped at 30 s of audio; if the
model has not loaded by then the dictation fails with "Voice typing is not available".
Capture during the load is a trade: the alternative, opening the microphone only after
the first load, loses the first seconds of speech on every cold start. So the helper
checks everything it can before opening the microphone (voice DLL loaded, interface
version, `supported`, both files present, no earlier failed load) and opens it only
then. A load that still fails (a replaced or blocked `libcactus.dll`) has captured
audio; the helper drops that queue at once and nothing is transcribed.
The same queue holds the audio between one phrase's `finish` and the next
`session_start` (D4), so continuous dictation drops nothing either.
Causes the person can put right are reported by name (D4's `ended` reasons, with the
core's shared texts): no default capture endpoint is no microphone;
`AUDCLNT_E_DEVICE_IN_USE` is microphone in use, which happens when an app holds it in
exclusive mode; `AUDCLNT_E_SERVICE_NOT_RUNNING` is sound system not reachable;
`E_OUTOFMEMORY`, or a failed allocation in the helper, is not enough memory. Anything else
is failed with its code.

Two limits of the Mac version apply here as well. A microphone that was opened but gives no
audio for 3 s counts as lost (Windows gives silence, not nothing, when nobody speaks). A
`finish` that does not return is given up as an error and its session cancelled from the
window thread. The Mac waits 15 s. Windows waits 15 s or a quarter of the phrase's length,
whichever is longer (30 s for the longest phrase), because nobody has measured a slow PC and
a phrase given up is lost.

The library cannot be used again before that `finish` returns. After such a timeout a new
`start` opens no microphone and shows "Voice typing is still stopping. Try again in a
moment.", as on the Mac. After a cancel, and behind another app's phrases, a new dictation
captures at once, and its first session has to begin within the 30 s that the wait for the
model has; otherwise it ends as an error.

`AUDCLNT_E_DEVICE_INVALIDATED` and endpoint-change notifications end capture and
transcribe what is there. The helper registers for session notifications
(`WTSRegisterSessionNotification`) and stops capture on lock or disconnect.

Privacy setting: desktop programs get no consent prompt; Windows has one switch, "Let
desktop apps access your microphone". The spec fixes the behaviour (message, settings
link, no retry). How Windows reports the denial is UNVERIFIED and may differ by build:
an `E_ACCESSDENIED` from activating or initialising the audio client, or a stream of
silence. Task 9.3 establishes it on Windows 10 22H2 and Windows 11, on a PC. Because no
PC is available now, both are handled from the start: the helper also reads the
microphone consent value Windows keeps for desktop apps and, when it says denied, shows
the privacy message instead of the core's `no_speech` result.

A phrase's audio is cleared when its text has been produced, and everything left when
the dictation ends. The shipped helper
has no file or pipe audio input; tests inject audio by linking the helper's sources
into a test program with a fake capture source, not through a switch in the shipped
program.

### D8. Insertion: one asynchronous edit per phrase

A `phrase` arrives on the client's worker thread and is posted to `notify_`, as lookups
are. On the TSF thread the service checks that the dictation's context is still the top
context of the focused document and not retired, then requests one edit session,
`TF_ES_ASYNCDONTCARE | TF_ES_READWRITE`. Inside it, in this order:

1. Write nothing when more than 5 s have passed since the phrase arrived (D4);
   `allows_conversion` again; no open Roman word in that context.
2. Read the text before the selection's start and after its end now, which is the
   core's "re-read before and after" rule and is also what lets the engine see the
   previous phrase. `host.around` today fails when text is selected
   (`owned_range.cpp`), which would give the engine empty text and wrong spacing (a
   selected `घर` in `म घर जान्छु` would come back with two spaces after the new word),
   so `OwnedRange` gets a read that takes the two ends of the selection. When the app
   shares nothing the engine gets empty text.
3. Call `neptype_engine_voice_text` with the transcript, that text, the mode the
   dictation was started in and the flags from D16, on the text service's own engine
   under `engine_gate_`.
4. Refuse output longer than 4,096 UTF-16 units, and a selection longer than that,
   before anything is changed. `OwnedRange::apply` checks the selection only after it
   has started a composition, so the voice path measures the selection first.
5. `host.replace(cookie, u"", output)`: with an empty old text this marks (starts a
   composition over the selection) and then commits, which is how a typed word is
   written.

`OwnedRange` cannot commit without a composition: `begin` needs non-empty text, and
`apply` with a commit intent and no composition fails after setting `usable_` to false.
That is why step 5 uses the mark-then-commit path and not `begin`, `apply`, `finish`.
Failure path: every check that can fail without touching the document (steps 1 to 4)
runs before `replace`, and leaves `OwnedRange` untouched. If `replace` itself returns
false, the service calls `host.finish(cookie)` so no composition stays open, and if
`mutation_attempted()` is set it takes the existing `disabled`/`recover` route that
`write_stop` uses. The rule "never retry after a failed mutation" that typing relies on
is kept as it is; nothing in `owned_range.cpp` is loosened for voice.

Step 5 is the path a picked word takes, so selection replacement, the caret position and
the host's undo grouping are the ones already accepted for typing. One edit session per
phrase is what makes each phrase its own undo step. A failure at any step writes nothing
more and answers `result: not inserted`, which also turns the microphone off.

The Windows text service and pad reach the engine through `shared/cpp/engine.hpp`, which
accepts interface version 3 or newer (`main` has 4). This change only adds an optional
binding for `engine_voice_text` there (task 6.5). A text service whose engine
has no `engine_voice_text` treats voice typing as unavailable and types as before.

Transcript choice. When the engine returns candidate 0 (the transcript as heard differs
from `output`), the service shows the candidate window after the insertion with two
rows. The existing full-stop choice (`show_stop`, `write_stop`, `at_stop`) cannot be
reused: `at_stop` compares one UTF-16 unit, `begin` reads at most 128 units, and a typed
`.` would replace the whole text. The choice gets its own state: the inserted text and
the transcript, a caret check against the whole inserted phrase, a replace through
`OwnedRange` that works up to 4,096 units (its `read_text` buffer of 129 units must grow
or the check must be done in pieces), and rows shortened with an ellipsis. It covers the
last phrase only and closes when the next phrase is inserted. It stays open after a
swap so the person can go back. Escape closes it and is consumed, as the full-stop
choice consumes Escape today, so a spreadsheet cell or a dialog never gets an Escape
that was meant for the choice. Up, Down, Ctrl+1 and Ctrl+2 choose a row
without turning the microphone off; the swap is a synchronous key edit like any other,
and a `phrase` posted meanwhile is handled after it, so the two cannot interleave.

This is the first read-write edit that is not made for a key. The README's rule that
denied or unrun key edits are "never queued/replayed" is about keys and still holds;
dictated text is not replayed either: if the session is denied or has not run within 5
seconds of the phrase's arrival, the service closes the edit object (the existing
`Edit::close`, so a late callback does nothing) and answers `result: not inserted`.

Why not put partial text in the document as a live composition (the core allows it
"where the platform change decides that is safe"): a composition kept open for many
seconds and updated from another process is the pattern the current code avoids (focus
changes, mouse selection and host rejections all have to end it safely). The indicator
shows partial text instead, and with phrase-by-phrase insertion finished text reaches
the document every few seconds anyway.

Focus. The microphone-off rule must not be hooked to the service's `leave()`: that runs
when any document manager is destroyed, on any context push or pop, and when a state is
dropped after a denied key edit. The voice client decides from
`OnSetFocus`/`OnPushContext`/`OnPopContext` by comparing the focused document's top
context with the dictation's context.

Fields that share a context. Some hosts may keep one TSF context for a whole page and
move between its fields without any TSF focus event (Chromium-based browsers are
believed to; UNVERIFIED). So the service also watches the selection: after the start
and after each of its own edits it keeps a range at the selection, and a selection
change reported by `OnEndEdit` that NepType did not make ends the dictation. The
insertion edit compares again before it writes. Two costs, both checked in task 9.2:

- An app that moves the caret itself (autocorrect, a web editor that rewrites its text
  after each insertion) would end the dictation after a phrase. If a common app does,
  the maintainer has to weigh it against the risk of a phrase in the wrong field.
- Two empty fields that share a context both have the selection at 0; whether the host
  reports a change then is UNVERIFIED. If it does not, a phrase could still land in the
  second field.

Host undo is the host's: the TSF test store can prove one edit session per phrase (the
reused path writes text twice inside it, mark then commit); that Notepad, Word, Chromium
and Firefox undo each phrase as one step needs the desktop checks in task 9.

### D9. 32-bit apps: same client, same helper

The voice client is ordinary Win32 code with no engine in it, compiled into both
`NepTypeTsf.dll` and `NepTypeTsf32.dll`. A 32-bit process can start a 64-bit program by
full path (the path is not under `System32`, so no redirection applies), and pipes do
not care about bitness. The 32-bit text service uses `NepTypeEngine32.dll` for the
engine call in D8. Nothing 32-bit is added to the payload, and the core's `i686` stub
library is not packaged (C2).

### D10. Where it is off

- Protected fields, console windows: by reusing `allows_conversion`, before and after.
  That function is everything TSF lets the text service know about a field: the
  context's read-only status and disabled compartments, the focused window's class and
  `ES_PASSWORD` style, and the app's `GUID_PROP_INPUTSCOPE` value at the selection. It
  allows a field when every declared scope is a prose or name scope (`IS_DEFAULT`,
  `IS_TEXT`, `IS_CHAT`, `IS_SEARCH`, the personal-name scopes) and also when the app
  declares nothing (`VT_EMPTY`). The second case is the one the core's rule would turn
  off by its general rule and allows for desktop input methods; see C8. A password field
  in an app that declares no scope and uses its own control (no `ES_PASSWORD`) cannot be
  told apart by any means TSF offers; typing has the same limit today. Which common apps
  declare no scope is UNVERIFIED (task 9.5).
- Secure desktop: the text service already refuses to activate there.
- Elevated apps: off in this version. Feeding text that a medium-integrity process
  produced into an elevated app is the kind of crossing Windows blocks for window
  messages; doing it safely needs an elevated-side design of its own.
- AppContainer apps and processes below medium integrity: off. The pipe must not admit
  them, and a broker for them is a separate piece of work.

The Windows README already lists elevated apps and Store apps as outside the validated
matrix for typing, so this matches what is promised today.

### D11. Toolchain: the engine stays behind a DLL built for it

Established from the release files, and on GitHub's Windows machine where that is said:

- VERIFIED: `releases/4.2.2/windows-x86_64/libcactus.a` (3,728,808 bytes) holds one COFF
  object, `cactus.cpp.obj`, built by clang with libc++ for mingw-w64 and the UCRT: its
  undefined symbols are Itanium-mangled (`_ZNSt3__1…`), with
  `__gxx_personality_seh0`, `__cxa_throw`, `_Unwind_Resume` and `___chkstk_ms`; there
  are no MSVC-mangled symbols. MSVC's linker with the static MSVC runtime cannot link
  it: it needs libc++, libc++abi, libunwind and the mingw runtime.
- VERIFIED: the engine's source is not public. The GitHub repository holds Python only,
  and the maintainer states in issue 189 that only binaries are shipped. A from-source
  build with MSVC or clang-cl is not possible.
- VERIFIED: `cactus.h` is plain C inside `extern "C"`. Its export macro is
  `__attribute__((visibility("default")))` unless `CACTUS_API` is defined first; an
  MSVC caller must define it.
- VERIFIED: the same release has an official DLL, but only inside the Python wheel
  `releases/4.2.2/python/cactus_runtime-4.2.2-py3-none-win_amd64.whl`
  (`cactus/libcactus.dll`, 2,068,480 bytes). It exports every `cactus_*` function by
  name and imports only `KERNEL32.dll` and the UCRT API sets: its C++ runtime is linked
  in. It has no Authenticode signature.
- VERIFIED: neither the archive nor the DLL imports a networking library or contains
  `http`, `socket` or `telemetry` strings.
- VERIFIED by reading its code: at start the DLL asks the processor for AVX with AVX2 and
  for AVX-512, and keeps separate code for both beside plain SSE code. It does not ask for
  FMA or half-float conversion although its AVX code uses them. Whether every AVX2 routine
  is behind the check is not shown, so a processor without AVX2 stays refused (task 1.4).
- VERIFIED on GitHub's Windows machine on 2026-12-27 (Windows Server 2022 in a virtual
  machine, AMD EPYC 7763, AVX2 and no AVX-512; a static-runtime Visual C++ program with the
  helper's loader): the DLL loads and transcribes; two sessions in a row give the same text;
  a missing DLL and a replaced one both give `-8`, a copy on `PATH` is not used, a second
  load is not tried and the process goes on; the engine opened only its own three files and
  wrote, created or deleted none (a control write showed in the same trace); `neptype_voice.dll`
  built with the static runtime imports only system files. Load 66 ms with warm files, text
  of 5.8 s of speech in about 0.45 s, peak memory of the test program 65 MB. These are
  runner numbers, not budget results.
- VERIFIED there as well: a cancel does not interrupt the engine. `cancel` returns at once,
  but a waiting `finish` returns only when the transcription has run to its end (about
  0.4 s for 5.8 s of speech, so several seconds for a long phrase). The helper therefore
  never waits for it: see D4.
- UNVERIFIED: its thread-safety beyond task 1.2; how Smart App Control treats the unsigned
  DLL.
- UNVERIFIED: whether `libcactus.a` links cleanly into a private DLL with llvm-mingw
  (only the fallback needs it).

Decision: no NepType program links or loads engine code. The helper loads only
`neptype_voice.dll`, from its own folder, and calls only the core's C ABI. Only C types
cross each boundary, and strings the library returns are freed with
`neptype_voice_string_destroy`, so the MSVC static runtime in the helper, the runtime
in the voice DLL and the libc++ inside `libcactus.dll` never share an allocation.

How the two files are produced is the core's decision (its Decisions 1 and 3):

1. **Main route: Cactus's own `libcactus.dll`, opened by the voice library.**
   `neptype_voice.dll` is an ordinary MSVC build (`x86_64-pc-windows-msvc`). It has no
   import of `libcactus.dll` and no import library is used: the voice library opens the
   file itself during the model load, from the absolute path it was given, after
   checking its SHA-256 against the manifest, and looks the `cactus_` functions up by
   name. No LLVM MinGW toolchain and no `gnullvm` Rust target are needed. The core's
   manifest pins the `win_amd64` wheel and the DLL extracted from it, and the fetch
   script extracts only that file. It works (task 1.2, above). Costs for Windows: one more bound payload
   file, and a third-party binary that is not signed.
2. **Core's fallback if that fails: the static archive with an LLVM MinGW build of the
   voice DLL.** Then there is no `libcactus.dll`; the payload list in D13 loses that
   one file and the `set_runtime_library` call does nothing. UNVERIFIED as well.

Rejected: linking the archive with MSVC (impossible as shown); building from source (no
source); running `cactus.exe` as a child process per dictation (process start and model
load on every use, text passed through standard output).

What the helper does, in order, on a worker thread at the first dictation:

1. At process start: `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32)`, which
   takes the current directory and `PATH` out of every later search in the process.
2. Load `neptype_voice.dll` by full path from its own folder (`LoadLibraryExW` with
   `LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32`), the pattern
   `include/nepali_digits.h` already uses for the engine. Check
   `neptype_voice_abi_version` and `neptype_voice_supported`.
3. `neptype_voice_set_runtime_library(<own folder>\libcactus.dll)`. The contract says
   "when the keyboard or app starts"; for Windows that is when the helper has loaded
   the voice library, since no other NepType process has it. `-8` here means the file
   is missing.
4. `neptype_voice_load_path(<own folder>\voice-model.bin)`. This is where the voice
   library opens `libcactus.dll`; `-8` here means it is not the pinned file or Windows
   refused to load it (Smart App Control, an application-control policy, an
   unsupported processor instruction during initialisation).

The helper never calls `LoadLibrary` on `libcactus.dll` and has no import of it, which
the import-table check in `verify.ps1` and the spec's scenario prove. Step 1 also
covers the voice library's own `LoadLibraryExW`, should it ever pass less than a full
path; the core's spec already forbids that.

Any failure in steps 2 to 4 is reported as "Voice typing is not available" with the
error code. The helper keeps running, remembers the failure and does not try again in
that process (C7). Typing is not involved at all, because the text service loads
neither file.

Two hash checks cover `libcactus.dll`: the setup helper binds its hash like every other
payload file (D13) and `package.ps1` compares it with the core's manifest, so the file
shipped is the pinned one; the voice library checks it again at every load, so a file
changed after installation is refused.

Signing. An Authenticode signature rewrites the file and so its hash: a signed
`libcactus.dll` would fail every load with `-8`. It is therefore shipped exactly as the
core stages it, and if NepType signs its Windows files one day, that step must leave
this file out. The installer around it and the other programs can be signed. If Windows
turns out to block the unsigned file (task 1.3), signing it needs a core change to what
the voice library compares, not a Windows one.

Notices: `libcactus.dll` carries LLVM's libc++, libc++abi and libunwind (Apache-2.0 with
LLVM Exceptions, already in `THIRD_PARTY_NOTICES.md`) and the MinGW-w64 C runtime. That
runtime's terms ask for its copyright and licence texts to go with a binary, so the package
ships the project's own `COPYING.MinGW-w64-runtime.txt` (D13). No libgcc or winpthreads was
found in it.

### D12. ARM64 and 32-bit Windows

Unchanged: the setup helper and the installer refuse ARM64 Windows and 32-bit Windows,
so neither gets voice typing or any voice file. The core now pins a `win_arm64`
`libcactus.dll` as well, so a native ARM64 helper needs only an ARM64 build of the
keyboard itself; when that exists, its package ships the arm64 pair the same way. Not
part of this change. There is no Cactus build for 32-bit Windows at all.

The processor check sits in one header that the helper, the pad and both text services
use. On a processor that fails it the text service leaves the shortcut to the app: the
menus show no voice item there, so a captured shortcut could never be released.

### D13. Installer

New payload files, all in the versioned keyboard folder beside the text service:
`NepTypeVoice.exe`, `neptype_voice.dll`, `libcactus.dll` (absent only under the D11
fallback) and `voice-model.bin`, taken from the core's `build/voice-runtime/` staging
and its Windows library build. The licence and notice files the core stages
(`RUNTIME-LICENSE`, `MODEL-LICENSE`, `MODEL-NOTICE`) go to `{app}\licenses\voice\` under
those names, beside `MINGW-W64-RUNTIME.txt`, the runtime notice of D11, which is kept in
`installer/licenses/`. They are not executable and are not bound, and `verify.ps1` compares
their hashes with the staged files. The LLVM notice is in `THIRD_PARTY_NOTICES.md`, which
the installer already ships.

Two kinds of build. Voice typing may not be public on Windows before the accuracy bar is
met on both recording sets and a person has done task 9.1. So the ordinary build is the one
without it:

- `package.ps1` without a switch makes the installer that can be released. It copies no
  voice file and refuses a payload that holds one, also when the voice files are staged on
  the machine. `package.json` says `voiceTyping: false`.
- `package.ps1 -WithVoice` makes the installer for testers. It fails when a voice file is
  missing. Its name ends in `-voice-test-setup.exe`, `package.json` says
  `voiceTyping: true`, and the workflow uploads it as an artifact of its own.
- `scripts/sign-windows-update.sh` refuses an installer with that name, so it cannot enter
  the update feed.

The programs are the same in both: text service, pad and menus show voice typing only when
the four voice files are in the keyboard's folder. Only the setup helper differs, because it is bound to the
payload, so a build with voice files makes two (`NepTypeKeyboardSetup.exe` and
`NepTypeKeyboardSetupVoice.exe`, packaged under the first name). Making voice typing public
later is a deliberate edit of `package.ps1` and the signing script, not a forgotten switch.

Model neutrality (Decision 11): every Windows script and source refers to
`voice-model.bin` and computes its hash from the staged file at build time. None holds
the model's name, size or hash, so the core can replace the model without a Windows
change.

- `bind_payload.py`: further optional arguments and `expected_voice`,
  `expected_voice_library`, `expected_voice_engine`, `expected_voice_model` in
  `keyboard_payload.h`; the voice
  files go together or not at all, like the 32-bit pair.
- `keyboard_setup.cpp`: add the names to `payload_files` and to the list in `cleanup`;
  check the hashes in `stage`; write `VoiceSHA256`, `VoiceLibrarySHA256`,
  `VoiceEngineSHA256` and `VoiceModelSHA256` to `payload.ini`; check them in `validate`
  when present, and require them to equal the bound values when `bound`. A payload.ini
  without the keys is an older or developer payload and stays valid.
- `neptype.iss`: `[Files]` entries to `{app}\keyboard-payload` and
  `ExtractTemporaryFile` calls in `BeginKeyboard`.
- `package.ps1`: copy the files, add them to the allowed keyboard payload list and the
  licence files to the allowed top-level list, only with `-WithVoice`, and then fail when
  one is missing, fail when the hash of `libcactus.dll` differs from
  the one the core's manifest pins, add their hashes under `keyboardPayload` in
  `package.json` (which already records `bytes`).
- `verify.ps1`: installed bytes equal the package; a changed model is refused; the
  import tables contain no networking or Visual C++ runtime library (`neptype_voice.dll` is
  built with the static runtime like the other programs); no Run key, scheduled task or service
  names the helper; removal with a helper running defers files; the 32-bit native test
  reaches the 64-bit helper.
- `neptype.iss` passes the pad's installed path to `keyboard_setup.cpp`, which writes it to
  `setup.ini` as `Pad` (D3) and keeps it through commit, rollback and repair. The installer
  adds the Windows Error Reporting exclusion for `NepTypeVoice.exe` and removes it at
  uninstall (D17).
- Asking the helper to exit: the setup helper posts a quit message to the helper's
  hidden window in the installing person's session, as `CloseBackgroundPad` does for
  the pad. Helpers in other sessions keep their files locked; the existing
  deferred-removal path handles that. An upgrade never touches the old version folder,
  so a running old helper is unaffected.

Size: the installer grows by about the size of `voice-model.bin` (it is probably
already dense) plus a few MB for the helper and the library. On disk the model is
there twice, because `neptype.iss` installs payload files to `{app}\keyboard-payload`
and setup copies them into the version folder. Both numbers are UNVERIFIED until
`package.ps1` runs; task 7.5 records them. Storing the model once (setup moving it
instead of copying, or a hard link) is possible but changes the repair path; the
maintainer accepted the two copies.

Upgrades. As read from `keyboard_setup.cpp`, older version folders are removed only at
uninstall (UNVERIFIED on a PC). With a model in each, every upgrade would leave another
copy, and the pad checks for updates daily. So after a commit, setup removes the voice
files (helper, both DLLs, model) from version folders that are not the active one,
deferring locked files to the next restart; the keyboard files in those folders are
left as they are today. Size budget: `package.ps1` fails when `neptype_voice.dll` plus
`libcactus.dll` exceed the core's 6 MB. The helper is outside that budget; its size is
recorded on its own.
Whether the pinned `libcactus.dll` fits is UNVERIFIED.

### D14. The README's "no subprocess" sentence

Today: "it does not use a global keyboard hook, clipboard injection, network service or
subprocess per key." After this change every part of that stays true for typing, and
the spec makes it testable ("Typing never depends on the helper"). The sentence must
still be extended, because a reader would otherwise conclude that NepType starts no
process at all. Proposed wording, for the maintainer's approval:

> Typing uses no global keyboard hook, clipboard injection, network service or
> subprocess. Voice typing (Beta), when you turn it on, uses one helper process per
> signed-in session (`NepTypeVoice.exe`), started the first time you dictate. It records
> and transcribes on this PC, has no network code and stores no audio.

### D15. Beta label

"Voice typing (Beta)" is the name everywhere Windows shows or describes the feature: the
turn-on question, the practice screen, the tray and More menu items (`main.cpp`), under
which a dimmed line gives the shared settings text with the shortcut (not part of
`shortcuts_hint()`, because one line with all three shortcuts would make the tray menu
about 700 px wide), the English-mode note, `installer/preview-voice.txt`, the README section
and release notes. Windows UI strings are English today; a string written in Nepali uses
"बिटा". The label strings come from the core's `shared/voice/strings.json`. The Windows
build has no JSON reader in its C++ targets, so the strings live in one Windows header
and a CTest (and the portable `tests/run.sh`) compares that header with the shared file;
a later change removes the label in both places.

### D16. Voice settings and the flags

`HKCU\Software\NepType\Keyboard\VoiceEnglishWords` and `...\VoiceDigits` (DWORD; a
missing value means on). The tray menu and the pad's More menu (the tray icon exists
only when the pad was started with `--background`, and Nepali digits is already in
both) show "English words in English" and "Numbers as
digits" as checked items under "Voice typing (Beta)"; the tray menu is English today,
and the Nepali labels the normalization spec fixes ("अङ्ग्रेजी शब्द अङ्ग्रेजीमै",
"सङ्ख्या अङ्कमा") are used wherever these are shown in Nepali. The text service reads
both inside the insertion edit and builds `flags` bit 0 and bit 1.

Bit 2 is the keyboard's effective "Nepali digits" choice, computed with the function
typing uses, `nepali_digits_for(start mode, saved value, engine default)` in
`include/nepali_digits.h`: in All Nepali the saved choice or, when nothing is saved,
the engine's default for the mode; off in other modes. So dictated and typed digits
agree, also for someone who never touched the setting. No new setting is added.

The helper never sees any of the three. What bits 0 and 1 do is the engine's
(`voice-text-normalization`).

### D17. No analytics on Windows; model identity and error codes

`platforms/windows` has no analytics code today (a search of the folder for analytics,
telemetry or an analytics client finds nothing; the pad's only network use is the
update check through WinSparkle). The contract says to add none in that case, so
Windows sends no `voice_dictation` event, does not read
`shared/voice/analytics-schema.json` and does not measure the outcome fields. If
Windows analytics are ever added, the helper must still stay without network code; the
event would have to be sent by another process.

`neptype_voice_model_id()` and the library's error code
(`neptype_voice_last_error_code()`, or `code` in the `finish` JSON) are therefore used
only for bug reports: the indicator shows the model identity as small text in the
turn-on question, and the identity and the code beside "not available" and "not
supported" messages. The identity is a static string, readable as soon as the DLL is
loaded and before the model is. The error text (`neptype_voice_last_error`) is not
shown or stored.

Crash reports: a dump of the helper could hold audio and text, so the helper is kept out
of Windows Error Reporting in three ways. The installer sets `NepTypeVoice.exe` under
`ExcludedApplications` in the machine's Windows Error Reporting key and removes it on
uninstall. At start the helper sets `SEM_NOGPFAULTERRORBOX` and calls `WerSetFlags` with
`WER_FAULT_REPORTING_FLAG_NOHEAP`. It registers no memory, file or restart with Windows
Error Reporting. Whether this also covers a fast-fail exit and `LocalDumps`, which an
administrator can turn on, is UNVERIFIED; task 5.8 records it. The text service cannot
change this for the host app, whose crash dump can hold the phrase just as it can hold
typed text.

### D18. No reference PC; what the runner can and cannot show

The maintainer has no Windows PC to test on, so there is no reference device. The
core's `voice-quality` spec allows a platform without one to ship as Beta when the
release notes say that speed and memory were not measured on real hardware. Budgets on
Windows (100 MB, 4 s, 1.5 s for 15 s of speech) therefore stay unverified. When a PC is
available, the kind to measure on is the low end of what runs Windows 11: 4 cores,
15 W, the Intel Core i5-8250U class, 8 GB of memory (task 9.8).

The project's `windows-2022` runner is a real Windows run for everything that needs no
person:

| Runs on the runner | Stays unverified without a PC |
| --- | --- |
| `libcactus.dll` opened by the MSVC voice DLL; error `-8` cases (1.2, 2.3) | Smart App Control and Defender on a normal PC (1.3) |
| Fixture audio to text; cancel; two sessions (1.2, 2.4) | The real microphone, its privacy setting, unplugging (9.1, 9.3) |
| Helper, pipe and access tests (groups 4, 5) | Helper start from Word, browsers and packaged apps (9.7) |
| Fixture audio through the pipe into the TSF test store, x64 and 32-bit (5.6) | Dictation, spacing and undo in Word, Notepad and browsers; shared contexts (9.1, 9.2) |
| Import tables, no network, no files written by the engine (1.5, 5.5, 5.7) | The indicator on a real desktop, scaling, Narrator (9.4) |
| Install, upgrade, removal, hashes, size, both kinds of build (7.5) | Shortcut clashes (9.6); clean-up after a restart (9.11) |
| Runner speed and memory, recorded for information only | The budgets (9.8); processors without AVX2 (9.8) |

Limits of the runner: it is Windows Server 2022 and not Windows 10 or 11, it is a
virtual machine, it has no capture device and its audio service is stopped, and its
processes run at high integrity, so tests start the helper and its clients at medium
integrity (`tests/medium_process.h`). All of this was confirmed on 2026-12-27; processes
started at medium and at low integrity run there.

Release. Two things come before a public release with voice typing: the core's pass mark of
70% of English words on both recording sets (`voice-quality`, "Release pass mark"; the
second set has no recordings yet), and one short check by a person on a PC (task 9.1). The runner cannot show that the microphone ever records, that it
turns off, or that the indicator is visible while it is on; those are the promises that
matter most for a microphone feature, and a mistake there is not made acceptable by a
Beta label. The remaining checks may follow the release, because voice typing is off
until the person turns it on. Until then the installer from the runner can be given to
a tester as an artifact. A release of the typing keyboard is not held up: the ordinary
build has no voice files (D13).

### D19. Privacy policy

Release order, decided by the maintainer: Mac, Android, Windows, iPhone, Linux. The Mac
change carries the voice typing section of the privacy policy and the Android change
the analytics sentences. Windows edits no policy page; before its release it checks
that the published policy, in English and Nepali, already has the voice section (task
8.4). If the order changes and Windows would ship before the Mac, the core's
`voice-privacy` rule makes the voice section Windows' work.

### D20. Characters typed during a dictation

The core requires that a character key ends the dictation and that the characters come
out after the phrase, in order, none lost. On Windows:

- The key that types a character is consumed and its character goes into a queue in the
  text service, with a range marking where the caret was. The helper gets `stop`.
- When the last phrase has been answered (inserted, not inserted, or the dictation ended
  without text), the service requests one more asynchronous edit session and runs the
  queued characters through the same code a key press runs, so `ma` becomes an open
  Roman word with suggestions. No key press is simulated.
- That code leaves some keys to the app (`live_service.cpp`): everything in English mode,
  letters in a link or email, the rest of an over-long word, a space with no open word,
  and a comma or other mark that finishes a word and is passed on. The app never got these
  keys. So the rule is: when the code returns with the key not consumed, the replay writes
  that entry's characters at the caret in the same edit session. When an edit is refused,
  that entry and those after it are shown in the note.
- An entry holds the virtual key, the modifiers and the characters, read once, when the
  key is pressed. `translate()` is not enough: it gives nothing for a space, for
  characters outside 33 to 126 or while Ctrl or Alt is down. A new function calls
  `ToUnicodeEx` with the layout and key state of that moment, also with Ctrl and Alt both
  down (AltGr), after the mode keys and the voice shortcut have been ruled out. It counts
  as a character key when the result is one or more characters from U+0020 up, except
  U+007F, or a dead key. `OnTestKeyDown` asks with the flag that leaves the dead-key state
  alone; `OnKeyDown`, which consumes the key, asks without it, so Windows joins a dead key
  with the next one. A dead key by itself holds no character yet. In the replay the
  existing code sees `text` only for 33 to 126 without modifiers, as today; other
  characters end an open word and are then written by the rule above.
- Keys that are not characters cannot be queued, because the service cannot give them
  back to the app later without `SendInput`. So Enter, Tab, arrows and Ctrl
  combinations, pressed while characters are queued, first enter the queue inside that
  key's own synchronous edit, give up the phrase, and then go to the app; the phrase stays
  in the indicator with Copy, which the core allows. Otherwise
  Enter could send a chat message without the words typed before it. Backspace edits
  the queue.
- When focus or the caret has moved, the queue goes in at the marked range as plain
  Roman letters, the way an open word is left when focus leaves it. If the app refuses,
  the characters are shown in the text service's note; there is no other place left.
- Limits: 30 s and 256 characters. A 120 s phrase at the budgeted speed takes about
  12 s to transcribe, so 30 s leaves room; UNVERIFIED on a slow PC (task 9.8).

This is a new exception to a promise. The Windows README says denied or unrun key edits
"are never queued/replayed", and the acceptance document has "no deferred replay". That
stays true for ordinary typing: a key edit the app denied is still never retried. But
characters typed during a dictation are queued on purpose. Both sentences need that
addition when the documents are edited (tasks 8.1, 8.2).

### D21. The practice screen: the pad asks the helper

Today's first run has no pages: `main.cpp` opens the "Keyboard setup" guide by itself
(command 301, remembered as `guide_seen`), a chain of message boxes with several ends. The
practice screen is a window of its own that opens when that chain returns, whatever end
it took, and only when the pad opened the guide by itself and `VoiceTyping` is
not 0; the tray menu can switch voice typing off before the pad is first opened. A missing
value counts as on. There is no page count to
change. `guide_seen` is already set for everyone who used an earlier version, so they do
not see it. A message box cannot show these states, so the window is new. Its
states and words follow the approved mockup; the Windows layout is drawn in the canvas
"NepType voice typing: Windows", which the maintainer has approved. If the
guide's last step opened Windows Settings or the installer, the practice screen waits
behind it in the pad.

Who listens. Three ways were weighed:

- A text field in which the installed keyboard dictates. It practises the real shortcut,
  but it works only when the person has added the keyboard and selected it for that
  window; it would run into the first-press question; the text service reports to nobody,
  so the pad could not tell getting ready, writing, nothing heard, microphone off and
  failed apart; and it would follow the keyboard's mode and not Nepali + EN.
- The pad records and loads the voice library itself. That brings the engine, the model
  and the microphone into the program that holds an unsaved draft (D1).
- **Chosen: the pad is a client of the helper**, with the same portable client code, the
  same `hello` and the same server check as the text service. Every state the screen needs
  is already known to the helper and reaches the pad on the pipe. The pad finds
  the helper from the registration it already reads (`keyboardRegistered()`, the 64-bit
  `InprocServer32` path in `HKEY_LOCAL_MACHINE`): the allowed folder is that DLL's folder,
  or a sibling version folder, as in D3. It works with any
  keyboard selected. The keyboard need not take part, so nothing passes between the text
  service and the pad.

The approved answer "the typing pad gets voice typing in a later change" stands: the
practice window has no way to put its text into the pad's document.

| Screen | What the pad gets |
| --- | --- |
| start | nothing yet, or `ended` as cancelled, session locked, switched off or replaced by another dictation |
| getting ready | the pad's own press, then `state` getting ready |
| listening | `state` listening, sent after capture has begun; `level` moves the bars |
| writing | `state` finishing |
| success | `phrase`; the text is the engine's, or the transcript itself when the engine gives nothing (D8) |
| nothing heard | `ended` as nothing heard or silence |
| microphone off | `ended` as microphone access off (either form of denial, D7) |
| unavailable | `hello` says voice is not available; `ended` as failed during the load; the helper cannot be started, is not the installed one or speaks another version; no answer in 5 s; not loaded in 30 s |
| failed | `ended` as failed after the load, also when a session cannot be started or fed; a broken pipe. With its own text and tip: no microphone, device lost without text, microphone in use (another app holds it exclusively), sound system not reachable (the Windows audio service is not running), not enough memory |

`start` with kind practice differs from a dictation in four things: the helper loads the
model first and opens the microphone only then, so "listening" is never shown over a load
(a dictation captures during the load, D7); it finishes the first session on any feed
state 2 or 3, on Stop and on the 8 s limit, starts no second one
and drops audio queued after it; a session lock cancels it; it asks no question;
and it forgets the text once `phrase` is sent, so no `result` is expected and nothing goes
to the not-inserted list. The microphone is refused while the switch is off.

The indicator still shows, because the process that holds the microphone must show that
it does (D6). It keeps clear of the rectangle in `start`, which
is the whole practice window, and for practice is one line (about 44 px at 96 DPI). A
1366 x 768 screen at 150% leaves about 910 x 464 px for both, so the window is wide and
low: the mockup uses 640 x 396 px with its title bar. The screen and the indicator
therefore both show Stop; either works. Messages that the screen shows itself (nothing
heard, access off, not available, a failure and its cause) are not repeated in the
indicator.

Leaving sends `cancel`. So does the window losing activation: a practice that goes on
behind another app would be a microphone the person has turned away from. Clicking the
indicator does not take activation, so its Stop is safe. Coming back from Windows'
microphone page activates the window, which returns microphone off to start; the pad has
no event for the setting itself, and the next press tells.

The engine call runs on the pad's engine thread with `mode` 0, empty `before` and
`after`, and flags as in D16 (bit 2 is off, since the mode is not All Nepali). It learns
nothing and does not touch the document.

Hidden or shown is decided without loading the voice library: a registered keyboard, the
four voice files in its folder, the processor check shared with the helper and the text
service in one header, and the pad not elevated (the helper refuses an elevated client,
D3). A package with voice typing always carries the real library and not the stub, which stands
for `neptype_voice_supported()`; if the helper still reports it unsupported, the screen
shows unavailable. An ordinary build has no voice files and so hides it too.

The Windows app has no Nepali interface today: its menus, guide and messages are English.
So only the English shared texts are used, and the Nepali drafts wait for a Nepali
interface. The sentence to say and the recognised text are in Devanagari as everywhere.

A person who adds the keyboard in Windows Settings and never opens the pad does not see
the screen; the first press of the shortcut still explains itself through the question.

### D22. One value for the switch and the question

`HKCU\Software\NepType\Keyboard\VoiceTyping` (DWORD) holds the only choice:

| Value | Switch shows | Shortcut | Practice entry |
| --- | --- | --- | --- |
| missing (question not answered) | on | asks "Turn on voice typing (Beta)?" | shown |
| 1 | on | starts a dictation | shown |
| 0 | off | passes to the app | hidden |

Before the question is answered the switch shows on, because everything the core ties to
"on" is true: the shortcut is taken and practice is offered. So voice typing is not "off
by default"; what holds is that the shortcut records nothing before the answer. Nothing
is recorded by the shortcut until the question is answered. Turning the switch off and
on again writes 1: that is a deliberate yes, so the question is not asked.

Practice neither writes the value nor asks. The core wants the keyboard to be the same
whether the person practised or skipped, and the maintainer placed the question at the
first use of the shortcut. The cost is one question after a successful practice.

This changes one detail of the earlier draft: a press while voice typing is off used to
ask again, and now the key goes to the app, as the core asks.

The text service reads the value at each press and keeps no copy, so open apps follow a
change at once. The helper reads the value five times a second while a dictation or
practice runs and ends it as Cancel when the value becomes 0. The pad's switch thus needs
no message to the helper.

## Risks / Trade-offs

- [The first-press question right after a successful practice feels like asking twice] →
  Once per account; its text says it is for the shortcut in every app.
- [Two Stop controls during practice] → Same action; the indicator stays because it is
  the proof that the microphone is on.


- [`libcactus.dll` cannot be opened by the MSVC voice DLL at run time, or needs a
  processor feature many PCs lack] → Task 1 runs before any
  other implementation task; D11 names the core's fallback; the spec requires a message
  instead of a crash on unsupported processors.
- [A third-party DLL is loaded at run time] → Pinned by hash in the core's manifest,
  bound by hash in the installer, kept in the protected version folder, loaded by full
  path only, and only by the helper.
- [Unsigned DLLs and program blocked by Smart App Control or flagged by antivirus; a
  new background program that opens the microphone looks suspicious] → Same standing as
  today's unsigned preview; recorded in `preview-voice.txt`; resolved only by signing, which
  is outside this change.
- [A host's job object stops the helper from starting or ends it early] → Breakaway
  flag, clear message, task 9.7 measures how common it is; the Explorer-launch
  alternative is kept in reserve.
- [The asynchronous insertion meets a host that grants the session late or never] →
  5-second limit, then the microphone turns off and the text is shown as not inserted;
  never a late write.
- [Undo grouping differs by host] → Reusing the commit path keeps it equal to a typed
  word; desktop checks record it per app.
- [An app declares no input scope for a field that is in fact a code or number field]
  → Voice typing is offered there as typing conversion is (C8), only from the shortcut;
  the opt-in, the indicator and the password and console checks bound it. Accepted.
- [Same-user programs can ask the helper to listen] → Accepted for dictation and
  stated in D3; the indicator and the saved answer bound it. A practice is accepted only
  from the installed pad in the foreground.
- [Windows reports microphone denial as silence on some builds] → D7's second check.
- [Model load delays the first dictation on slow PCs] → Capture during load; timing
  measured in task 9.8.
- [The engine imports file functions] → The core's no-files check covers macOS and
  Linux only; task 1.5 and the spec's "No files appear" scenario cover Windows.
- [Dictated text is lost when focus moves] → It stays readable in the indicator and
  can be copied by the person (C3).
- [A long dictation with the microphone open surprises the person] →
  The indicator is always on screen and says how to finish; typing or 8 s of silence
  turns the microphone off.
- [Characters held during a dictation are lost or land in the wrong place] → One queue
  with fixed release points, a 30 s limit and a marked place (D20); tests for each
  release point.
- [An app moves the caret by itself and so ends dictation after each phrase] → Checked
  per app in task 9.2 (D8).
- [A slow PC produces a phrase's text more slowly than the person speaks] → Audio
  queues in memory and phrases arrive late but in order; the 120 s session limit bounds
  each one. A phrase slower than the limit in D7 is lost, with a message; task 9.8 times the
  longest phrase, and the limit is looked at again from that. Whether the queue needs its own cap is decided from task 9.8.

## Migration Plan

Nothing to migrate. The shortcut records nothing for any account until the person has
answered the question (D22). An upgrade stages a new version folder that includes the voice files; apps that
still hold the old text service may have no voice typing until they restart (D3).
Rollback is the existing installer rollback: the previous version folder has no voice
files and no helper.

## Decided by the maintainer (2026-12-24, relayed by the core session)

- No Windows PC is available: check Windows from the code and on the GitHub runner for
  now, with no reference device.
- Ctrl+Shift+Alt+M, on condition that testing finds no clash (task 9.6).
- Off in apps run as administrator and in AppContainer apps in the first version.
- The one-time "Turn on voice typing (Beta)?" question, at the first use of the shortcut.
- The model is bundled; an optional download was considered on the same day and dropped.
- One skippable screen in the first run to practise voice typing, with an approved design,
  and an on/off switch with "Practice voice typing" in the settings (D21, D22).
- `platforms/windows/README.md` and `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md` may be edited.
- The larger installer and two copies of the model on disk.
- A character key ends the dictation and is kept, not swallowed (D20).
- No analytics on Windows for now.
- The unsigned `libcactus.dll` may ship while the installer is an unsigned preview.
- The typing pad gets voice typing in a later change.
- Voice typing is offered in fields with no declared input scope, from the shortcut only.
- No retry after a failed load until the helper restarts.
- Release order Mac, Android, Windows, iPhone, Linux; the policy edit is not Windows'.
- Any selection change NepType did not make ends the dictation (D8).
- The Windows drawings are approved, with those of the other platforms (relayed 2026-12-27).
- An ordinary public build must not be able to include voice typing by accident (relayed
  2026-12-27; D13).
- The helper's size is reported on its own, outside the 6 MB.
- The core fixes the ABI check in `shared/cpp/engine.hpp`.
- 5 minutes per dictation.

## Open Questions

1. May a public Windows release with voice typing come out before anyone has tried it on
   a real PC? This change says no, and asks for one short check by a tester (task 9.1);
   the maintainer can decide otherwise. The accuracy pass mark applies in any case. The approval of the shortcut also depends on a
   clash test that only a PC can give.
2. Who can be the tester with a Windows PC?
