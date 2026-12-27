# Tasks

Implementation starts only after the maintainer approves this spec and the parent change
`voice-typing-core` has its header, stub and fetch script. Groups 1 to 4 need only the
header and can be built against a fake voice link.

## 1. Availability and the mic slot (pure Kotlin)

- [x] 1.1 Add `VoiceAvailability` (facts in, `Available` or one reason out, in the
  spec's order) under `ime/`, with `VoiceAvailabilityTest` covering every reason alone,
  several together, permission missing, `EN` mode hidden and both Nepali modes shown;
  verify
  `gradle testDebugUnitTest` passes.
- [x] 1.2 Add `micAvailable` to `BarInputs` and `mic` to `BarState`; set it in
  `BarStateComposer` for every non-literal, uncovered state, composing included; extend
  `BarStateTest` for every content state, literal fields and covered bars.
- [x] 1.3 Add `BarSlot.Mic` and `BarAction.MicTap` to `BarLayout`: 44dp full-height slot
  at the far right end, the right action area directly left of it, and the trailing emoji
  left out when three words would get cells under 56dp; extend the layout tests in
  `BarStateTest` at 320, 360 and 411dp for each state, asserting the same mic bounds in
  every state, today's bounds for everything when `mic` is false, no overlapping slots,
  hit-testing and the label "Voice typing, Beta".
- [x] 1.4 Draw the mic icon (`Icons.kt`, `KeyboardView.kt`) and route `MicTap` to the
  service; confirm press-and-release on the same slot is required, as for other slots.
- [x] 1.5 Gather the availability facts in `NepTypeInputMethodService` (setting, build
  constant for the ABI, model asset `voice-model.bin` present, microphone feature,
  memory, unlocked, keyguard, literal field, `privateImeOptions`, typing mode, the
  in-memory load-failed flag) and
  refresh the bar when any changes, including a tap on the mode chip.
- [x] 1.6 Generate the per-ABI "real voice library" build constant from the parent's
  target list in `app/build.gradle`, with a test that it lists exactly `arm64-v8a` and
  `armeabi-v7a`.
- [x] 1.7 Add the build constant `VOICE_TYPING_ENABLED`, false for now, as part of reason 2
  of the availability function, so nothing of voice typing shows until task 11.8; test
  that with it false the keyboard, its settings, setup and Help are as before.
- [x] 1.8 `android-keyboard-top-bar` is archived: write the two edits named in design
  Decision 1 (the mic slot as a region, the emoji exception) as a delta for that spec.
- [x] 1.9 On `MicTap`, close the all-suggestions panel and finish a composed word as
  `insertEmoji` does, without a space, before the permission check; add
  tests in `VoiceTypingTest` for the cases in the design's test table.

## 2. Setting, setup and help

- [x] 2.1 Add the "Voice typing" switch with its "Beta" tag to `SettingsPanel` (default
  on, device-protected preference, hidden for reasons 2 to 4), and under it "English
  words in English" and "Numbers as digits" (default on, shown while voice typing is
  on); extend `KeyboardSettingsTest`.
- [x] 2.2 Change the setup privacy page strings in `SetupActivity.showPrivacy` and the
  Help line under the analytics switch; add the Help line for unavailable devices. The new privacy wording shows only where voice
  typing is offered; test it with voice typing offered, unsupported and turned off in the
  build.
- [x] 2.3 Add to `VoiceWordingTest`: the settings switch, permission explanation, mic key name,
  setup row and Help line carry "Beta", spelled as in the parent's
  `shared/voice/strings.json`, and no file under `platforms/android` contains the model's name or hash
  (both read from the parent's manifest at test time).

## 3. Permission

- [x] 3.1 Add `RECORD_AUDIO` and the optional `android.hardware.microphone` feature to
  the manifest, and correct its comment on what the keyboard notes; add `ManifestTest` for the permission list, the feature, and the new
  components' attributes.
- [x] 3.2 Add `app/MicPermissionActivity` (not exported, translucent dialog theme, out
  of recents, own task affinity): request, finish on the answer, and show the "Microphone
  is off for NepType" message with "Open Settings" when Android answers without a
  dialog.
- [x] 3.3 Device check: the keyboard can start the activity on the Android 15 emulator,
  and on Android 9 and 16 emulators if they are set up, and returns to the same field;
  record the result, and add the Settings-path
  fallback message to the panel if any version refuses.

## 4. Voice controller and panel

- [x] 4.1 Add the pure `VoiceController` state machine with injected clock, capture,
  voice link and editor, with continuous dictation (phrase results while Listening,
  Done, Cancel keeping earlier phrases, the 8 s wait per session, microphone off after a
  limit or no-speech result, the 5-minute cap, a load failure that hides the mic key
  until the keyboard process restarts); add
  `VoiceControllerTest` for every row of the design's state table.
- [x] 4.2 Add `VoicePanel` (Permission with its "Beta" tag, Getting ready, Listening,
  Writing, Problem) the size of the keyboard, staying open from phrase to phrase, reported as `barCovered`; level indicator, elapsed time, partial
  text, buttons of at least 48dp, light and dark colours, TalkBack labels, the three
  announcements, the start and end haptic, and no auto-close of a problem while a screen
  reader is on.
- [x] 4.3 Wire session cancellation into `onFinishInputView`, `onFinishInput`,
  `onStartInput` for a new field, screen off and `onDestroy`, using `inputGeneration` to
  drop stale results.
- [x] 4.4 Add the low-memory check at the tap and the "Not enough memory right now"
  problem.

## 5. Capture

- [x] 5.1 Add `VoiceCapture`: `AudioRecord` with `VOICE_RECOGNITION`, 16 kHz mono
  16-bit, 100 ms reads on its own thread, level for the indicator, release on every
  exit; add `VoiceCaptureConfigTest`.
- [x] 5.2 Add audio focus (transient exclusive), focus-loss, read-error and
  `isClientSilenced` handling that finishes the session.
- [x] 5.3 Queue captured audio in the keyboard process and write it to the pipe from a
  second thread, so a missing or slow reader never blocks a recorder read and earlier
  audio is always written first.

## 6. Voice process and JNI

- [x] 6.1 Add `scripts/build-android-voice.py` that builds the parent's `voice/` crate
  per ABI into `app/build/generated/voice-jni/<abi>` (real for arm, stub for
  `x86_64`).
- [x] 6.2 Add `shared/cpp/neptype_voice_jni.cpp` and the `libneptype_voice_jni.so`
  target in `app/src/main/cpp/CMakeLists.txt`, failing with a message that names the
  script when the library is not staged.
- [x] 6.3 Add the `voice` package: `VoiceBinding` (JNI) and `VoiceService`
  (`:voice`, isolated, not exported) that loads the model from a descriptor, reports
  `neptype_voice_supported()` and `neptype_voice_model_id()`, reads the pipe, feeds,
  polls partial text at most 4 times a second, runs the phrase loop (finish on feed
  state 2 or 3, send the result with its status and `code`, start the next session only
  after feed state 2 with status ok, keep the audio that arrived meanwhile), never calls
  `neptype_voice_set_runtime_library`, takes Done and Cancel on a binder thread while a finish waits, destroys sessions only on
  the reader thread, calls `cancel` only under the lock that guards the session pointer (test
  it against a stub with cancels at every step), and exits
  its process when unbound.
- [x] 6.4 Make `NepTypeApplication.onCreate` return early in the voice process, before
  the dictionary and `KeyboardDaysJob`.
- [x] 6.5 Add the keyboard-side voice link: bind at the first session, pass the model
  descriptor and the pipe, deliver feed state, partial text and the result, treat binder
  death as a problem, unbind after 60 s idle, on trim or low memory with no session, and
  on destroy; end the process on cancel while it is working and on the 60 s result wait.
  Give each dictation a number, drop results with an older one, stay in Writing until
  the result marked last, and have the session cancelled when the keyboard ends a dictation without wanting a result.
- [x] 6.6 Device check 7 (isolation): a full session in the isolated process, in
  aeroplane mode, with no files created. If Cactus cannot run isolated, switch the
  service to a normal private process and record why.
- [x] 6.7 Add R8 keep rules for the binding and the service; verify a release build
  dictates end to end.
- [x] 6.8 In the same pull request as 6.2 and 8.1, make the Android job in
  `.github/workflows/shared-engine.yml` run the parent's fetch script and
  `scripts/build-android-voice.py` before Gradle, so the build does not stop at the
  missing-library check.

## 7. Insertion and restore

- [x] 7.1 Add the `neptype_engine_voice_text` binding to `shared/cpp/neptype_jni.cpp`
  and `SharedEngine.java` (the ABI check in that file is changed by the parent change,
  not here); extend `SharedEngineProbe` and run `bash shared/tests/run.sh`.
- [x] 7.2 Insert each phrase's engine output in its own batch edit after re-reading the
  text around the caret, with the typing mode mapped to 0 or 2 and the flags built from
  the two switches plus 4 from the effective Nepali digits setting; add
  `VoiceTypingTest`.
- [x] 7.3 Offer the last phrase's first candidate as the bar's restore chip with the
  fixed text and spoken label "Restore what you said", or the text "Restore" where that
  does not fit (give `BarContent.Restore` a label
  of its own), once the panel has closed and while the caret stays after the insertion;
  pass no caret-word, English or emoji-only input for that text meanwhile; replace in
  one batch edit through a new `BarAction.VoiceRestore`, not `restoreTypedLetters`; test the insertion that ends in a word and that no
  learning store changes.

## 8. Packaging

- [x] 8.1 Add the `voicemodel` install-time asset pack, the staging task that copies the
  staged `build/voice-runtime/voice-model.bin` under the same name, `noCompress += 'voice-model.bin'`, the debug asset source and
  the `.gitignore` entry for the staged copy.
- [x] 8.2 Stage the model and Cactus licence and notice files with the app's notices,
  unmodified.
- [x] 8.3 Add the build checks: library per ABI (stub on `x86_64`), no `libcactus` file
  packaged, licence and notice files byte-identical to the staged ones, model stored
  uncompressed, 16 KB alignment, the parent's import check on both arm libraries, the growth budget
  (model once at the manifest's size, at most 6 MB of libraries per arm ABI), and a download size check that measures the arm64
  download with `bundletool get-size total` and fails at 200 MB or more; run them in the Android CI job once CI can fetch the
  voice runtime.
- [x] 8.4 Extend `AnalyticsTest` to scan the `voice` package and apply the voice deny
  list.

## 9. Dictation counts

- [x] 9.1 Add `core/VoiceDictationNotes` (device-protected preferences, bucket names
  only, at most 200 waiting, reads the enabled flag `KeyboardDays` already
  stores, so an opt-out from before the update holds) and
  note one record per dictation, none when the microphone never turned on, with the
  fields of the parent's analytics decision and the spec's `ended_by` table; add
  `VoiceDictationNotesTest`, including a run of each kind of record through the parent's
  check for `shared/voice/analytics-schema.json`. Generate the fallback `model_id` constant
  from the parent's manifest at build time.
- [x] 9.2 Track the text the dictation inserted, in memory only, from the microphone
  turning off until the next dictation, a field change or 60 s; take a reading (the
  run's length plus 64 characters each side; a restore tap is not a removal) at
  microphone off and on each selection update and own edit in that window; report
  `none` whenever nothing was inserted, otherwise `unknown` when the run cannot be read, the caret
  moved between phrases or the field asks for no personalised learning; never `undone`.
- [x] 9.3 Send waiting records from the app's analytics code as `voice_dictation` events
  (on app open and from `KeyboardDaysJob`), delete them once sent, and delete them when
  the switch is turned off; extend `AnalyticsTest` for the event's fields and for the
  keyboard code still sending nothing.

## 10. Practice screen and Help card

- [x] 10.1 Share one voice link per process between the keyboard and the app, and add the
  one-phrase mark to the start call; extend `VoiceControllerTest`.
- [x] 10.2 Add `app/VoicePractice` with the spec's states, permission answers and ways
  out; add `VoicePracticeTest`.
- [x] 10.3 Add the stage `VOICE` to `SetupActivity` between report and privacy, with the
  page count worked out when the guide opens, and a start value that opens it alone and leaves the saved setup state as it is;
  set `privateImeOptions = "nm"` on the typing practice field; add `SetupStagesTest` for all
  of it. Use the English texts of `shared/voice/strings.json` and add
  `VoiceWordingTest`.
- [x] 10.4 Add the "Voice typing" card to `HelpActivity` with the switch shared with the
  keyboard's settings panel and "Practice voice typing"; extend `KeyboardSettingsTest`.
- [x] 10.5 Extend `AnalyticsTest` and `VoiceWordingTest` to the new files and texts.

## 11. Checks before release

- [ ] 11.1 Create the Android 15 `arm64-v8a` emulator (720x1280, 3 GB) and confirm it
  reports at least 2.5 GiB of memory. Run the design's device checks there, and check 5
  on `neptype_small_phone`, where voice typing must be hidden (`neptype_pixel_7_pro` turned out to report 4 GB).
  Record the results and the design's list of what stays untested in the pull request.
- [x] 11.10 Build the parent's fixture runner for `arm64-v8a`, run it on the emulator with
  the parent's recorded clips, and record the difference from macOS arm64 in transcripts
  and word error rate. Report no speed from it.
- [ ] 11.9 Only if a real arm64 phone is available: measure model load time, time to text
  for 15 s of speech, the voice process's peak memory and the keyboard process's memory
  before and after against the parent's budgets of 4 s, 1.5 s and 100 MB. Otherwise
  report the budgets as unverified and put the required sentence in the release notes.
- [ ] 11.2 Take the screenshots listed in the design, and every state of the practice screen and
  the Help card, on a small and a large phone, light
  and dark, commit them to the `pr-screenshots` branch under `pr<number>/` and link them
  by commit hash.
- [x] 11.3 State the measured arm64 download size before and after in the pull request.
- [ ] 11.4 Update `platforms/android/README.md` (Build, Tests and Size sections); the
  maintainer has approved editing this file.
- [ ] 11.5 Draft the Play Console data safety answers, the English and Nepali listing
  sentence and the release notes in the pull request description, for the maintainer to
  enter. Record that the Play Console data safety form and the
  store listing and release notes (with "Beta" / "बिटा") match the spec.
- [ ] 11.7 Privacy policy: name Android in the published voice typing section, in English and
  Nepali, and check that all of it is true for Android (carry the section if no platform
  has shipped it). Add the analytics part to the English
  and Nepali pages in `landing-page/legal-pages.mjs`, starting from the parent's Decision
  9 draft, naming Android only where the iPhone app does not send the event yet, and
  adding the waiting ranges to the sentence on what turning analytics off deletes. Get
  the maintainer's approval of the final text, extend the website tests and run
  `npm --prefix landing-page test`.
- [x] 11.6 Run `gradle testDebugUnitTest assembleDebug`, `bash shared/tests/run.sh` and
  `bash scripts/verify-accuracy.sh`; all pass.
- [x] 11.8 After the device checks that can run on the emulators pass, set `VOICE_TYPING_ENABLED` to true
  in debug builds, and in a release only when it is built with `-PneptypeVoice`, so that merging this cannot
  put voice typing in a public release.
