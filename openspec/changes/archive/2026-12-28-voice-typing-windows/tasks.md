# Tasks

No Windows PC is available to the project now. Each check says where it runs:

- **(runner)**: the project's GitHub Windows runner, `windows-2022`, in
  `.github/workflows/windows-installer.yml`. A real Windows run, but a server edition in
  a virtual machine, with no person and, as far as known, no microphone.
- **(PC tester)**: needs a person with a real Windows 10 or 11 x64 PC. It stays
  unverified until that person records a result; reading the code does not close it.

Groups 2 to 8 start once the runner tasks of group 1 are done and `design.md` matches
`voice-typing-core`. The PC tester tasks do not hold up the implementation. Tasks 8.5
and 9.1 hold up a public release; the rest of group 9 does not.

## 1. Settle the open points before any code

- [x] 1.1 Compare `design.md` "Assumptions about voice-typing-core" (the table and C1 to
  C12) with the core's final "Platform contract", Decisions 11 to 13, its
  `voice-practice` spec and "Decided by the maintainer"; update this change's design,
  spec and tasks where they differ.
- [x] 1.2 **(runner)** The core's `voice-windows` job already runs the voice library with
  the real runtime, both `-8` cases and the accuracy check. What it does not cover is the
  helper's side, built with the static runtime: from a small Visual C++
  program built with the static runtime, follow `design.md` D11 (load the voice DLL by
  full path, check the interface version, `neptype_voice_set_runtime_library` with the
  full path of `libcactus.dll`, load `voice-model.bin`), run a session over one of the
  core's Nepali fixture clips and find most of its words; then run two sessions
  one after the other, and call `neptype_voice_session_cancel` from a second thread
  while `finish` waits. Repeat with `libcactus.dll` removed and with it replaced by
  another file: both must give error `-8` and a running process. Record the results,
  the runner's processor and its AVX2 and AVX-512 support, peak memory and load time in
  the pull request (runner numbers, not budget results).
- [ ] 1.3 **(PC tester)** With Smart App Control on (Windows 11) and with Microsoft
  Defender at its defaults, record whether the unsigned `libcactus.dll` and helper load,
  and what error the voice library reports when Windows blocks the DLL. Only if core
  task 9.3 or 1.2 here fails, **(runner)**: repeat 1.2 with the core's fallback (the
  static archive with an LLVM MinGW build of the voice DLL, no `libcactus.dll`) and
  update D11 and D13. Report the outcome to the core change.
- [x] 1.4 **(runner)** Set the processor check behind "Voice typing is not supported on
  this PC": until older processors have been tried, the helper refuses a PC that lacks
  AVX2, or any other set the runner had and `libcactus.dll` is seen to use without
  checking for it. Done: AVX2, FMA and half-float conversion are required; the runner has no
  AVX-512, so that is not needed. Trying a PC without AVX2 is part of 9.8.
- [x] 1.5 **(runner)** Trace file activity while the engine loads the model and
  transcribes, and confirm it writes no file; report the result to the core change.
- [x] 1.6 Hand the runner results of 1.2 to 1.5 to the core change so it can fix the Windows
  vendoring (files, hashes, notices); update the payload file list in `design.md` D13 if
  a file is added.
- [x] 1.7 Extend `.github/workflows/windows-installer.yml`: add `voice/**` to its
  paths, fetch and check the pinned voice files, build `neptype_voice.dll`, and run the
  runner tasks of this list. Adjust its 50-minute limit if needed. The runner's own
  process is expected to run at high integrity, which the text service and the helper
  refuse by design, so the pipe and helper tests start their processes with a
  medium-integrity token; confirm this first.

## 2. Voice library on Windows

- [x] 2.1 Add the Windows x64 voice library files (`neptype_voice.dll`, `libcactus.dll`)
  and `voice-model.bin` to the CMake
  build as inputs (`NEPTYPE_VOICE_DIR`, like `NEPTYPE_ENGINE_BINARY_DIR`), with a clear
  configure error when only some of them are there. A build without them always configures:
  it is the one that can be released. No build file holds the model's name, size or hash.
- [x] 2.2 Add a thin loader in the helper, as `design.md` D11: restrict the process's
  DLL search at start; load `neptype_voice.dll` by full path from the helper's own
  folder; check `neptype_voice_abi_version` and `neptype_voice_supported`; read
  `neptype_voice_model_id`; call `neptype_voice_set_runtime_library` with the full path
  of `libcactus.dll` in the helper's folder; pass the full path of `voice-model.bin` to
  `neptype_voice_load_path` on a worker thread; keep the error code of a failure and do
  not try again in the same process. The helper never loads `libcactus.dll` itself, no
  NepType target links it or imports it, no engine object is linked into any Visual C++
  target and no Windows source includes `cactus.h`.
- [x] 2.3 Tests: a planted `neptype_voice.dll` in the current directory and on `PATH`
  is not loaded; with `libcactus.dll` missing from the helper's folder and a planted
  copy on `PATH`, the planted copy is not loaded, the code is `-8`, the process with the
  helper's loader keeps running and a second try does not load again (that a second press
  opens no microphone then is tested in 4.9); the same with `libcactus.dll` replaced
  by another file; a library reporting another interface version is not called further;
  the text service's process holds neither file; no installed NepType binary's import
  table names `libcactus.dll`.
- [x] 2.4 Smoke test on the x64 Windows runner with one of the core's clips, as a step of
  `windows-installer.yml` because the clip is downloaded there: load the
  library and model through the helper's loader and find most of the clip's words, as the
  core's own library test does.
- [x] 2.5 A check in `verify-local` style (script or CTest) that no file under
  `platforms/windows` contains the model's name, size or hash as the core's manifest
  gives them.

## 3. Protocol and client state (portable C++)

- [x] 3.1 Add the message codec in `platforms/windows/include/` with no Windows
  headers: version, length, fixed-width little-endian fields, 64 KiB limit, the
  messages in `design.md` D4 (`phrase` with token and phrase number, `result` with
  phrase number, caret rectangle and the transcript choice window's rectangle, `state`
  with every ended reason listed there, `start` with its
  kind, `level`); unit tests in
  `tests/run.sh` and CTest for round trips, truncated, oversized, unknown-version and
  malformed messages.
- [x] 3.2 Add phrase-text validation (valid UTF-8, at most 16,384 bytes, no control
  characters, matching token, next expected phrase number) with unit tests, including
  `म अफिस जान्छु`, text with U+0000 and U+001B, and a phrase out of order.
- [x] 3.3 Add the client state machine (idle, starting, asking, listening, finishing)
  with an ordered queue of phrases to insert, as a pure class with unit tests for:
  every row of the spec's key-state table; several phrases inserted in order; a
  transcript-choice key while listening; cancel before and after the first phrase;
  held key; Enter and Escape in the asking state; focus change; helper gone; no `hello`
  within 5 seconds of the press ends "starting" and frees the keys; stale token; a
  phrase not inserted ends the dictation; a phrase older than 5 seconds since it
  arrived is not inserted, however late the edit runs; Escape and Ctrl+1 with a
  transcript choice showing and no dictation active are consumed; the queue of held
  characters (`design.md` D20): released after the phrase, after `no_speech`, after a
  phrase not inserted, on cancel, at 30 seconds and at 256 characters; Backspace edits
  it; Enter releases it before the key; space, comma after a word, AltGr and dead-key
  entries keep their order; no message to the helper holds a character of the document or
  of the queue; a selection change NepType did not make ends
  the dictation and its own edits do not.
- [x] 3.4 The codec writes each field byte by byte, so no structure's layout is on the
  wire: a test of the exact bytes of every message type runs in the Win32 and the x64
  build.
- [x] 3.5 Practice state logic as a pure class (`design.md` D21): every row of the table
  from helper messages to screen states, the 5 s and 30 s limits, unavailable stays
  until restart, leaving in each state sends `cancel`, late messages of an old token
  ignored. Unit tests in `tests/run.sh` and CTest.

## 4. Helper process `NepTypeVoice.exe`

- [x] 4.1 Add the `NepTypeVoice` executable target (x64 tree only, static runtime,
  version resource description "NepType voice typing"), single instance per session,
  no command-line modes, exit at session end and after 10 idle minutes with nothing
  shown.
- [x] 4.2 Pipe server: session-and-SID name, first-instance flag, remote clients
  rejected, user-only access list with the medium `NWNR` label, overlapped message
  mode, several instances; after connect and before reading a request, check the
  client's session and, by impersonating the pipe client, its user, integrity level and
  AppContainer flag, and disconnect anything else; drop a client that sends no valid
  `hello` in 2 seconds.
- [x] 4.3 WASAPI capture: default capture device, shared mode, event driven, automatic
  conversion to mono 16-bit 16000 Hz, no audio effect turned on or off, 100 ms chunks
  into a queue, up to 30 s held while the model loads, device removal and change
  handled, a microphone that gives nothing for 3 s counted as lost, no device, device in use, audio service not running and too little memory
  reported as the reasons of D4, capture stopped on session lock or disconnect, a
  phrase's audio cleared once its text is produced; the microphone is opened only after
  the checks in `design.md` D7 pass, and the queue is dropped at once when the model
  load fails.
- [x] 4.4 Microphone privacy handling as `design.md` D7: treat both an access error and
  the silence some Windows builds may give as possible denial (task 9.3 later confirms
  which occurs); show the
  message and the settings link, never retry by itself.
- [x] 4.5 Session logic as in `design.md` D4: one dictation at a time; sessions strictly
  one after another (finish and destroy before the next `session_start`); `finish` on
  feed state 2, feed state 3 and Stop, off the window thread; after an `ok` phrase that
  ended on state 2 the next session is started at once and fed the queued audio first,
  also when the microphone is already off and audio is still queued; `ended` is sent only
  when the queue is empty, except on cancel, `no_speech`, `limit` and `error`; a failed
  `session_start` or `feed`, a `finish` past its limit and a first session that has not begun
  after 30 s count as `error`; after a `finish` past its limit a new `start` is refused until
  it has returned; a
  `limit` phrase is sent and the dictation ends; `no_speech` and `error` end the
  dictation; microphone off on Stop and cancel, after 8 s of fed audio with feed state 0
  throughout, on a client's focus change, on a phrase not inserted, on lock, disconnect
  or a lost device, and by the helper's own timer 5 minutes after capture began (one named
  constant; the current session is then finished like a Stop); after a lock or
  disconnect no `phrase` is sent and the text goes to the not-inserted list;
  `neptype_voice_session_cancel` from the window thread on Escape and Cancel, also while
  `finish` waits; poll `partial` at most 5 times a second; map each `finish` status and
  `code` to `phrase` or `state`; hold each phrase text until its `result`, and show it
  and later phrases as not inserted on "not inserted", a broken pipe or no answer in 10
  seconds; free library strings with `neptype_voice_string_destroy`.
- [x] 4.6 Indicator window: top-most, never takes focus, per-monitor DPI, high
  contrast, placed from the caret rectangle inside the work area and kept clear of the
  caret line and the transcript choice rectangle that `result` reports; states asking
  (answered by mouse, or by Enter and Escape forwarded from the text service, and saying
  so), listening with partial text, finishing, nothing heard, length limit reached,
  stopped after 5 minutes, microphone disconnected, text not inserted (one line per
  phrase) with Copy and Close, kept beside a new dictation's listening state until
  closed, and the one-line
  failures; the model identity as small text in the asking state, and the identity and
  the library's error code beside "not available" and "not supported"; the Beta label
  in the asking state; accessible names and state announcements; the clipboard is
  written only by the Copy control when the person presses it, and nowhere else.
- [x] 4.7 The choice (`design.md` D22): read `VoiceTyping`; for a dictation ask while it is
  missing and write 1 on Turn on, never opening the microphone before; refuse when it is 0;
  watch it while the microphone is on and end as Cancel when it becomes 0.
- [x] 4.8 Processor check from task 1.4 in one header for the helper, the pad and both text
  services, with the "not supported on this PC" answer in the helper.
- [x] 4.9 Build the helper's logic into a test program with a fake capture source and a
  fake voice library (no switch in the shipped program) and test: two and three phrases
  with pauses; audio captured during `finish` reaches the next session, also when
  Stop, a character key or the 5-minute limit turns the microphone off
  while that `finish` still runs (both phrases are sent, then `ended`); a focus change then,
  which closes the connection (both phrases are listed as not inserted); a cancel then
  drops it; `session_start` and `feed` that fail; a `finish` past its limit and a
  press before it has returned; a dictation that waits too long for the session before it; a
  microphone that gives no audio for 3 s; switched off while listening after one
  phrase; a second client starting while the first listens (the first's phrases are
  listed, the second's early words are kept); a client that hangs without closing the pipe
  (the indicator stays until the microphone is closed); 8 s of silence
  at the start ("Nothing heard") and after a phrase; a `limit` phrase is sent and the
  microphone turns off; a session that finishes `no_speech` or `error` turns it off;
  steady noise taken for speech ends at 5 minutes with the words so far sent; a failed
  load is not retried; Stop in the middle of a phrase; cancel while `finish` waits
  returns within half a second; each `finish` status; a phrase not inserted turns the
  microphone off and later phrases are listed; no answer for 10 seconds does the same;
  not-inserted lines survive the start of another dictation; audio held during load and
  the 30 s cap; audio dropped when the load fails and no microphone opened on the next
  press; device removal; a session lock sends no `phrase` afterwards; the indicator is
  shown before the capture source is opened and hidden after it is closed; opt-in by
  the window's button and, through the pipe, by the text service's Enter; idle exit.
- [x] 4.10 Practice kind (`design.md` D21): load first and open the microphone after,
  `getting ready`, `level`, one session only, no question, no `result` expected, text
  forgotten once sent, indicator clear of the given rectangle; accepted only
  from the installed `NepType.exe` with the foreground window (`design.md` D3), a session
  lock cancels. Test with the program of 4.9:
  slow load, pause, Stop, 8 s of silence, 120 s, cancel in each state, access off, no
  device, load failure, a client that disappears, and `VoiceTyping` unchanged afterwards.

## 5. Pipe security tests (Windows CI)

- [x] 5.1 Read the pipe's security descriptor and assert the access list holds only
  the user and the label is medium with no-write-up and no-read-up.
- [x] 5.2 Start a low-integrity child process and assert that opening the pipe for
  reading, for writing and for both is denied or closed before a request is read (this
  also settles whether Windows enforces no-read-up on pipes); assert a client in an
  AppContainer cannot open it (skip with a recorded reason if the hosted runner cannot
  create one); assert a client running at high integrity is disconnected before a
  request is read (skip with a recorded reason if the runner cannot start one).
- [x] 5.3 Assert the helper exits instead of serving when the pipe name already
  exists, that a second helper in the session exits, and that an idle connection is
  closed after 2 seconds without delaying another client.
- [x] 5.4 Assert the client refuses a server whose program file is not the helper in
  an allowed folder, and sends it nothing, in the x64 and the Win32 build; the folder rule
  itself is a portable test with `Program Files` paths, and 7.5 runs both installed text
  services against the installed helper.
- [x] 5.5 Assert the import tables of `NepTypeVoice.exe` and the voice library files
  contain none of the networking libraries named in the spec.

- [x] 5.6 **(runner)** End to end without a microphone: the helper's test program (task
  4.9) with the real voice library and fixture audio as its capture source, the real
  pipe, and the native TSF test store: the clip's text, after the engine's rules, is in
  the store. Run it for the x64 and the 32-bit text service. Start the shipped helper
  too: with no capture device on the runner it must say "No microphone found".
- [x] 5.7 **(runner)** Block all network access and transcribe a clip with the installed
  library through the helper's loader, and with the helper's test program into a 64-bit and
  a 32-bit text field: most of the clip's words are found, the same limits as with the network. This is the
  network-disabled run the core asks of Windows.

- [x] 5.8 **(runner)** Crash reports (`design.md` D17): the installer's exclusion entry and
  the helper's own settings; crash a test build of the helper, by an access violation and
  by a fast fail, with a known marker as audio and text in memory, and assert that the
  report queue, the report archive and the default dump folder hold nothing for it. Record
  what happens with `LocalDumps` turned on.
- [x] 5.9 A practice `start` from another program, from a copy of `NepType.exe` in another
  folder and from the installed pad without the foreground window is refused and opens no
  microphone.

## 6. Text service

- [x] 6.1 Add the voice client (pipe connect with identification-level impersonation,
  server check from the DLL's own path, helper start with the breakaway flag and its
  fallback) on a worker thread that uses overlapped I/O with a cancel event and reports
  through the existing `notify_` window; `Deactivate` and `close_lookups` cancel and
  join it. Test: deactivation while listening with a helper that does not answer
  returns within half a second.
- [x] 6.2 Recognise Ctrl+Shift+Alt+M in `Key` next to the mode shortcuts; read
  `VoiceTyping` at the press and leave the key to the app, with no note, when it is 0,
  when the package has no voice files or when the processor check fails; test a change
  between two presses in one process; otherwise claim it in `OnTestKeyDown`; in
  `OnKeyDown`, after the `allows_conversion` check, end an open word as typed and start
  or stop dictation without waiting on the helper; ignore repeats. In English mode
  consume it, start nothing and show the Win+H note; send no key press.
- [x] 6.3 Refuse at high integrity or above, in an AppContainer and below medium
  integrity: consume the shortcut and show "Voice typing is not available in this app"
  with the existing note window; never start or contact the helper there.
- [x] 6.4 Keys while a dictation is active: claim every non-modifier key in
  `OnTestKeyDown` and apply the spec's key-state table (Escape cancels; character keys
  turn the microphone off and are held; Enter answers the question; Up, Down, Ctrl+1 and
  Ctrl+2 act on a showing transcript choice without stopping; other keys turn the
  microphone off and are then handled normally). Turn the microphone off on a focus
  change decided by comparing the focused document's top context with the dictation's
  context, not from `leave()`, which also runs for unrelated documents and context
  changes; and on a selection change reported by `OnEndEdit` that NepType did not make.
  Give voice notes their own duration (next key press, at most 10 s) and a caret
  position that needs no edit session.
- [x] 6.5 Bind `neptype_engine_voice_text` with its `flags` argument as an optional function in the C++ engine wrapper the text
  service and pad use, `shared/cpp/engine.hpp`, and expose it through
  `include/keyboard_engine.h`; a wrapper without it reports voice typing unavailable.
  When the call gives nothing for a transcript that is not blank, the transcript is
  inserted. Test: the real-engine CTest types a word and makes the voice call.
- [x] 6.6 Insertion, one phrase at a time and in order: stamp each `phrase` when the
  worker thread receives it; check that the dictation's context is the top context of
  the focused document; request one asynchronous read-write edit session; inside it,
  write nothing when more than 5 seconds have passed since the stamp; re-check
  `allows_conversion` and that no word is open; read the text before the selection's
  start and after its end with a new `OwnedRange` read (empty when the app shares
  nothing); refuse a selection or an output longer than 4,096 UTF-16 units before
  anything is changed; build flag bits 0 and 1 from the two voice settings and bit 2
  with `nepali_digits_for` for the mode the dictation was started in; call the engine
  under `engine_gate_` with that mode; write its output with
  `host.replace(cookie, u"", output)`; if that returns false, `host.finish(cookie)` and,
  when `mutation_attempted()`, the existing `disabled`/`recover` route; answer `result`
  with the new caret rectangle and the choice window's rectangle in physical pixels.
  `OwnedRange`'s "never retry after a failed mutation" rule stays as it is.
- [x] 6.7 Transcript choice with its own state (not the full-stop choice): two rows
  shortened with an ellipsis, a caret check against the whole inserted phrase, a
  replace that works up to 4,096 UTF-16 units; Up, Down, Ctrl+1 and Ctrl+2 are consumed
  and leave it open; Escape closes it and is consumed; it is closed by the next phrase,
  by any other key and by a caret move.
- [x] 6.8 Build the same client into `NepTypeTsf32.dll` in the keyboard-only tree.
- [x] 6.9 Tests, at the level that can run them. `tests/fake_windows` has no input
  scope, status, edit sink or key routing and no fake test builds `live_service.cpp`, so
  decisions go in the portable state machine (task 3.3) and everything that needs the
  service goes in `NepTypeNativeTsfTests`, whose store can set a scope and deny or delay
  locks. Portable: every key-state row; flag bits for the setting combinations (3 by
  default in Nepali + EN, 7 with Nepali digits on in All Nepali, bit 2 from the engine
  default when nothing is saved); refusal by integrity level; the "Restart voice typing"
  note. Native TSF: shortcut passed through in a password field and in a field with a
  number or PIN scope, and offered in a field with no declared scope; shortcut in
  English mode starts nothing and shows the note; a switch to English while listening
  inserts the phrase with the starting mode; open word kept as typed; no pipe opened
  while typing; insertion skipped when focus moved, the field turned read-only, the edit
  is denied, or the store grants the lock 11 seconds late, and typing still works
  afterwards; another document manager destroyed during a dictation does not stop it; a
  selection change by the store ends it and nothing is inserted, while NepType's own
  insertion and swap do not; `ma` typed while listening ends up as an open word after
  the phrase, and every scenario of "Characters typed during a dictation are kept"; a
  selection longer than 4,096 units is left unchanged with no composition open;
  transcript choice: swap while listening, Ctrl+1 back, Escape consumed, close by the
  next phrase, `.` after a dictation, a 600-unit phrase; clipboard never opened.
- [x] 6.10 Extend `NepTypeNativeTsfTests` (real TSF, test text store): two phrases
  inserted at the caret, and one over the selected `घर` in `म घर जान्छु` giving
  `म अफिस जान्छु` with single spaces, each in exactly one read-write edit session with
  the caret after the text and no composition left; a phrase over 128 units; the caret
  rectangle sent from a store that reports virtualised coordinates is in physical
  pixels; the host app's module list holds no voice library; run it for x64 and, in the
  32-bit build, against the 64-bit helper test program.
- [x] 6.11 Held characters (`design.md` D20): a queue with a range at the place they
  were typed; after the last phrase is answered, one asynchronous edit session that runs
  them through the same code as key presses and writes at the caret every character that
  code does not consume; a function that reads the characters of a key when it is
  pressed (space, AltGr, dead keys, characters beyond ASCII); release inside the key's
  own edit for Enter, Tab, arrows and Ctrl combinations; entry as plain Roman letters at
  the marked range after a focus or caret change; shown in the note window when the app
  refuses; no `SendInput`, and nothing sent to the helper. Native TSF tests: `ghar, ma`;
  a space with no open word; `ok then` in English mode; letters next to a web address;
  `@` with AltGr and `é` with a dead key on a layout that has them, loaded by the test;
  an edit refused half way, with the rest shown.

## 7. Pad, tray menu and installer

- [x] 7.1 `main.cpp`: add the checked items "Voice typing (Beta)" (the switch,
  `design.md` D22), "English words in English" and "Numbers as digits" and the item
  "Practice voice typing" to the tray menu and to the pad's More menu (the last two
  saved as `VoiceEnglishWords` and `VoiceDigits`, a missing value meaning on); show the
  shared settings text with the shortcut as a dimmed line under the switch in both
  menus, leaving `shortcuts_hint()` as it is; keep the voice strings in one header and
  add a test (CTest and `tests/run.sh`) that fails when its Beta label or another shared text differs
  from `shared/voice/strings.json`; test the hint text, the defaults, and what is hidden when
  the switch is off or voice typing cannot run.
- [x] 7.2 `bind_payload.py` and `keyboard_setup.cpp`: bind, stage, record in
  `payload.ini`, validate and clean up (with the pad's path in `setup.ini`, `design.md`
  D3) the helper, `neptype_voice.dll`, `libcactus.dll` and `voice-model.bin`; payloads
  without them stay valid; extend `setup_transaction_test.cpp` for the pad's path and for
  files that cannot go yet. A changed or missing model or `libcactus.dll` and removal with a
  locked file are tested with the real setup program in 7.5, which checks more than the
  test's stand-in could. After a
  committed upgrade, remove the voice files from version folders that are not active,
  deferring locked ones; test that an upgrade, and later ones, leave one `voice-model.bin`.
- [x] 7.3 `keyboard_setup.cpp` and `neptype.iss`: ask a running helper in the
  installing person's session to exit before staging and before removal, without
  ending it by force; add the `[Files]` entries and `ExtractTemporaryFile`
  calls; pass the pad's installed path and record it as `Pad` in `setup.ini`; add and
  remove the Windows Error Reporting exclusion (`design.md` D13, D17). Test that `Pad`
  survives an upgrade and a rollback, and that uninstall removes both.
- [x] 7.4 `package.ps1`: copy the files, allow them in the keyboard payload list and the
  Cactus and model licence and notice files under `licenses\voice\` with the names the
  core stages, beside the MinGW-w64 runtime's licence text, all only with `-WithVoice`; fail
  a voice build whose
  `neptype_voice.dll` plus `libcactus.dll` exceed 6 MB, record the helper's size on its
  own in `package.json`, fail a voice build that lacks one or whose `libcactus.dll` hash differs from the core manifest's (a
  signed or otherwise changed copy included; no step may alter that file), record the
  hashes in `package.json`; a second preview text for the voice installer only: voice typing
  (Beta) uses one helper process and no network.
- [x] 7.8 Keep voice typing out of ordinary builds (`design.md` D13): without `-WithVoice`
  no voice file is packaged and one in the payload is an error; the voice installer is
  named `-voice-test-setup.exe` and uploaded as its own artifact; `package.json` records
  `voiceTyping`; `scripts/sign-windows-update.sh` refuses the name. Tests: an ordinary build
  on the runner with the voice files staged holds none, does not mention voice typing in
  its preview text and installs with voice typing absent; the signing script refuses the name before it looks for a key.
- [x] 7.5 `verify-voice.ps1`, on a machine of its own: installed voice files equal the package hashes; a changed
  model is refused; the installed licence and notice files have the hashes of the staged
  ones; no networking imports; no Run key, scheduled task or service names
  the helper; an upgrade and a removal while the helper runs ask it to end, and a voice
  file in use then goes at the next restart; `verification.json` records the installer sizes,
  the installed size and the installed size after one upgrade. The size after a restart is
  part of 9.11: the runner cannot be restarted.

- [x] 7.6 The practice window in the pad (`design.md` D21), after the approved Windows
  mockup and the core's shared texts, with the named
  causes and "Done" when opened from a menu: opened when the first-run keyboard setup
  guide ends and from both menus; the shared voice client; the engine call on the pad's
  engine thread in Nepali + EN; keyboard use, accessible names, state announcements,
  scale and high contrast. Extend the string check of 7.1 to these texts.
- [x] 7.7 **(runner)** Tests: shown once when the guide's last message is answered (one
  call follows the guide, whichever way it ends), also after a
  background start; not shown when `VoiceTyping` is 0 (shown when it is missing), when
  `guide_seen` was already set, when the guide is opened by hand, with a missing voice
  file or an elevated pad (an unsupported processor goes the same way, and its rule has a
  portable test); skipping starts no helper; with the
  test helper of 4.9 and its scripted phrase the success state holds the engine's output
  while an English keyboard is active; the draft, mode and spelling files are byte for
  byte the same after a practice; no dictated text in any file; window and indicator fit
  910 x 464 px at 96 DPI without covering each other.

## 8. Documents (8.1 and 8.2 approved by name by the maintainer, 2026-12-24)

- [x] 8.1 `platforms/windows/README.md`: replace the "subprocess per key" sentence with
  the wording in `design.md` D14, and add the "Voice typing (Beta)" section, build
  inputs, the practice screen and the switch, and limits (English mode, elevated apps,
  AppContainer apps, ARM64, no analytics). Beside "never queued/replayed", say that
  characters typed during a dictation are the one exception (D20).
- [x] 8.2 `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`: add voice rows matching group 9, all
  NOT RUN, with runner results recorded separately, and limit "no deferred replay" to
  ordinary typing (D20).
- [ ] 8.3 **(maintainer, with that release)** Release notes for the first Windows release with voice typing call it Beta. They say that speed and memory were not measured on real hardware
  until task 9.8 is done, and name the areas of group 9 that nobody has checked.

- [ ] 8.5 **(maintainer)** Before a public release: the core's pass mark, 70% of English words
  on both recording sets, is met.
- [ ] 8.6 **(maintainer)** `THIRD_PARTY_NOTICES.md`: name the MinGW-w64 runtime inside
  `libcactus.dll` and its licence file. Needs approval by file name.
- [ ] 8.4 **(maintainer, with that release)** Before the Windows release, confirm that the published privacy policy (English
  and Nepali) already has the voice typing section the Mac change carries. Windows edits
  no policy page.

## 9. Checks on a real Windows desktop (all PC tester)

Everything here is unverified until a person has done it on a PC: dictating into real
apps, the real microphone, shortcut clashes, the indicator and undo in each app.

- [ ] 9.1 First check, required before a public release with voice typing. On one
  Windows 11 (or 10) PC with a microphone: install the package; type a sentence as
  before; on the pad's first run, practise once with the real microphone and see the
  text; press the shortcut, agree to the question, and dictate two phrases into Notepad
  and into one browser, and see both inserted in the right place; see the indicator the
  whole time the microphone is on, and see Windows' own microphone icon go away after
  each way of stopping (shortcut, Escape, typing a letter, 8 seconds of silence,
  switching apps, Win+L); confirm that nothing typed was lost and that a password field
  does not start it; press the shortcut in the apps the tester has and note any clash;
  switch voice typing off and see the shortcut pass to the app; uninstall. Record
  Windows version, processor, memory and each result.
- [ ] 9.2 Dictate `म अफिस जान्छु`, pause, then a second sentence with an English word,
  in Notepad, Word (64-bit and 32-bit), Chrome or Edge (textarea and a document editor)
  and Firefox: each phrase appears at the caret while the microphone stays on, a
  selection is replaced with correct spacing, Ctrl+Z removes one phrase at a time and
  redo restores it. In Chrome, Edge, Firefox and one Electron app, start in one field of
  a page and click or Tab to another field before the phrase arrives: record whether
  the phrase is held back or lands in the second field, also with two empty fields
  (`design.md` D8). Record any app in which the dictation ends by itself after a phrase
  because the app moved the caret. Type `ma` while speaking: the phrase comes first, then
  `ma`; in a chat box, press Enter right after it. In Excel, edit
  a cell, dictate, and press Escape with the transcript choice showing: the text stays.
  Record each app's result.
- [ ] 9.3 Microphone privacy: with "Let desktop apps access your microphone" off on
  Windows 10 22H2 and Windows 11, record what the audio client returns (error or
  silence) and confirm the message and settings link; turn it on and confirm dictation
  works without a restart. No microphone, and a USB microphone unplugged mid-sentence.
- [ ] 9.4 Indicator: focus stays in the app when Stop is clicked; placement at screen
  edges and on a second monitor; it moves off the caret line during a long dictation
  and does not cover the transcript choice; 100% and 200% scale; high contrast;
  Narrator announcements; Windows' own microphone icon names NepType and disappears
  when the microphone turns off.
- [ ] 9.5 Where it is off: password field, UAC prompt and lock screen, a console
  window, an app run as administrator, a Store app in an AppContainer, English mode
  (note shown, Win+H still opens Windows voice typing, nothing opens by itself). Record,
  for Notepad, Word, Chrome, Edge, Firefox and VS Code, which input scopes each declares
  in a plain text field, a password field, a number field and a one-time-code field
  (Windows has no scope for the last; record what arrives),
  and so where voice typing is offered (`design.md` C8).
- [ ] 9.6 Shortcut: Ctrl+Shift+Alt+M does not trigger another function in Word, Excel,
  Chrome, Edge, Firefox, VS Code and Teams while NepType is selected.
- [ ] 9.7 Helper start: confirm it starts from Notepad, Word, Chrome, Edge, Firefox
  and VS Code, and record any app whose job object prevents it or ends it with the
  app, and what happens with Defender's Office child-process rule turned on. Started
  from Windows 11 Notepad (a packaged app), record whether the helper has the package's
  identity, whether it outlives Notepad, and whether the `VoiceTyping` value it writes is
  the one the tray menu and a helper started from Word read.
- [ ] 9.8 Budgets on a real PC, best one of the kind named in `design.md` D18: helper
  memory before the model loads and while a session runs (at most 100 MB more), model
  load (at most 4 s), time from `finish` to text for 15 s of speech (at most 1.5 s) and for a
  phrase of 120 s (the limit is 30 s, `design.md` D7);
  also time from shortcut to listening, and whether a five-minute dictation keeps up
  without the audio queue growing until the 5-minute stop. Confirm that words spoken
  during model load are in the text. If a PC without AVX2 is at hand, run the loader test
  of 1.2 on it and record whether it runs, fails cleanly or crashes.
- [ ] 9.9 Privacy: Process Monitor shows no file written by dictation other than the
  saved voice settings; a network capture shows no traffic from `NepTypeVoice.exe`;
  Task Manager shows no helper before first use and none 10 minutes after the last.
- [ ] 9.10 Kill the helper while listening, then type `namaste`: typing works and one
  note is shown. Switch apps mid-sentence: nothing more is inserted anywhere and the
  text is shown as not inserted. Press Win+L mid-sentence: the microphone closes at
  once. Say nothing for 8 seconds: the microphone closes. Speak for more than 120
  seconds without a pause: the text is inserted and the microphone closes. The clipboard
  is unchanged throughout, until Copy is pressed on text that was not inserted; then it
  holds that text and focus has not moved.
- [ ] 9.11 Install, upgrade with a helper running, and uninstall with a helper
  running; confirm nothing is ended by force and files clear after a restart, also after
  two upgrades in a row, and record the installed size then. (The steps without the restart run on the runner in task 7.5.)
- [ ] 9.12 Practice screen: each of the nine states on a real PC as far as it can be made to
  appear (access off and back on, no microphone, a slow first load, nothing said); Narrator
  and keyboard only; 100% and 200% scale; the indicator covers neither the microphone
  control nor the text; leaving by Not now, Escape, close and Alt+Tab turns the microphone
  off.

## 10. Pull request

- [ ] 10.1 **(PC tester)** Screenshots of the indicator in each state (asking with the
  Beta label, listening, finishing, text not inserted, privacy message), the transcript
  choice, the English-mode note the practice screen in each state and the tray menu with
  the voice items, at 100% and 200% scale, with sample text only, committed to the
  `pr-screenshots` branch under `pr<number>/` and linked by commit hash.
- [ ] 10.2 Run `tests/run.sh`, the CTest suite for x64 and Win32, `verify.ps1`,
  `scripts/verify-local.sh` and `scripts/verify-accuracy.sh` (typing must be unchanged),
  and list in the pull request the installer and installed sizes with the sizes before this
  change, which checks ran on the runner, which rows of group 9 a
  person ran on which PC, and which are unverified.
