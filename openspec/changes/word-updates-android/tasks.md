# Tasks

Needs `word-updates-core` tasks 1 to 3 first, and core task 5.3 (the website's report form passes
`words` on) before 4.1 is released. Tests use the engine built with the test key
(task 1.3) until the maintainer has published a signed file.

## 1. Load saved words

- [x] 1.1 Add `WordUpdates.folder(context)`, `words` in device-protected `noBackupFilesDir`.
- [x] 1.2 Load the words in `NepTypeApplication.onCreate` right after the pack, so after the early
  return for the voice process, before any other engine call and before the jobs are scheduled. A
  failure leaves the built-in words and does not stop the app.
- [x] 1.3 Add `--test-key` to `scripts/build-android-engine.py`, writing to a folder only debug
  builds read, and a debug-only Gradle property for the server address. Check that a release
  bundle built after that contains the normal engine and `https://neptype.com`.

## 2. Check and download

- [x] 2.1 Add `app/WordUpdates` with the due rule, the fetch, the engine calls and the saved times.
  Unit tests with a fake clock, fetch and engine: never checked, 23 and 24 hours after a success,
  59 and 60 minutes after a failure, last success later than now, last failure later than now, no
  newer revision, saved, refused, not newer, could not be written, unreadable `latest.json`, failed download, two checks at once.
- [x] 2.2 Add the HTTP part. Tests against a local server: the `NepType` User-Agent, no cookie sent
  back after the server sets one, a redirect refused, a status other than 200, 1 KB and 2 MB
  answers accepted, and one byte more refused without reading on.
- [x] 2.3 Add `app/WordUpdateJob` (6 hours, any network, retry from 1 hour) to the manifest and
  schedule it in `NepTypeApplication`. Call the same check from `MainActivity.onResume`. Unit tests of
  that shared check: due when NepType is opened, 3 hours after a success with no request, and with
  usage analytics off it still runs and no event is sent.
- [x] 2.4 Extend `AnalyticsTest` with the new forbidden words, as in design decision 4, and with a test
  that only `Analytics` and `WordUpdates` open connections. Confirm that both fail when a
  forbidden call is added.

## 3. Restart while idle

- [x] 3.1 Add `core/KeyboardUse` and set it in `onStartInputView`, `onFinishInputView` and `onDestroy`.
- [x] 3.2 Track what the gate needs, each with unit tests:
  - NepType screens. Home and then screen off: not in front. Screen off with NepType open: in front.
    One NepType screen opened over another: in front. Screen closed: not in front.
  - The last draft save in `MainActivity`: failed, then saved; failed, then pad destroyed.
  - `app/RunningWork` around word checks and `Analytics.sendKeyboardNotes`: normal end, job stopped
    early while the worker goes on, exception. Each lowers the count exactly once, when the worker
    ends. Make the two `remove` calls use `commit()`.
- [x] 3.3 Add `RestartGate` with a unit test for each condition alone and for all of them together.
- [x] 3.4 Add `app/WordRestartJob`, scheduled when a check that saved words has ended. Unit tests:
  nothing waiting; allowed; blocked, which asks to run again; blocked and then allowed with no word
  check in between; saved while the phone is already idle, where the job is scheduled only after the
  count went down; job stopped early, which asks to run again.
- [x] 3.5 Save and restore the pad's selection in `MainActivity`. Task 5.4 tests it.

## 4. Reports and text

- [x] 4.1 Add the revision in use to the link in `WordReport` as `words`, for all four callers, and
  extend `WordReportTest`.
- [x] 4.2 Add the Help line and correct the manifest comment, as in design decision 6. Take
  screenshots of Help on a small and a large screen for the pull request.
- [x] 4.3 Update the privacy policy and the report form text in English and Nepali, with a website
  test that both languages describe the daily check and the IP address.
- [ ] 4.4 Ask the maintainer to approve, by name, the edit to `platforms/android/README.md`.
- [ ] 4.5 Add the step "add this release to `engine/data/word-update-releases.json`" where Android
  release steps are kept, with the maintainer's approval if that is a Markdown file.

## 5. Checks on an emulator

Force the idle job with `adb shell cmd jobscheduler run`, except in 5.6. Turn the screen off for real, with the
power key.

- [ ] 5.1 Whole path: publish a test file on a local server, let the job fetch it, restart while
  idle through the real `WordRestartJob`, and see the corrected word in the keyboard. Record the
  requests the server received, whether and when Android started the keyboard by itself, the chosen
  keyboard, the reason in `ApplicationExitInfo`, and that no crash was counted. Then let
  Android run the job once more, or make the phone idle again: the process ID stays the same. Repeat the restart with a release build.
  **Open:** the restart with a release build. It needs a file signed with the real key (core task 7.3).
- [x] 5.2 Before the first unlock: with a screen lock set and newer words saved, reboot, open the
  keyboard on the lock screen, and confirm the saved revision is in use there and after the unlock.
  Confirm that both periodic jobs are scheduled after the reboot.
- [x] 5.3 Restart conditions on the device, where they depend on Android's own order of events, each
  with and without a screen lock. No restart: screen turned off with the pad open, with the
  My words form open, and with the setup guide open. Restart: Home and then screen off, from the pad and from the guide, and screen
  turned off with the keyboard open in another app.
- [ ] 5.4 Nothing lost, with a word update that removes the chosen spelling and changes the first
  spelling of a word nobody chose. In the pad: text with both words and the cursor in the middle. The
  Roman text, cursor, mode and chosen spelling are as before. Record how the other word is shown and
  confirm that it is the new first spelling. Elsewhere: a half-typed word in another app, learned words
  and settings are as before. My words: an entry added just before the restart is still there and comes
  first, also when the update puts another word first for its spelling. A form with both fields filled in
  but not saved, left with Home, has the same text when opened from recent apps, both when it
  was opened from Help and from the keyboard. Tap a field within a second of the process ending: NepType opens
  and stays the chosen keyboard.
  **Open:** the unsaved form when it was opened from the keyboard.
- [x] 5.5 Measure process start with and without a saved file, and memory before and after a restart.
- [ ] 5.6 Android's limits, on battery (`dumpsys battery unplug`). Leave the jobs to Android, or run
  them with `cmd jobscheduler run -s`, which respects their conditions. Try the whole path with the standby bucket
  forced to rare and then restricted, and in Doze with `dumpsys deviceidle force-idle` and a
  maintenance window (`dumpsys deviceidle step`). Record what was delayed and when the keyboard
  started again, and correct the estimate in the design.
  **Open:** how often Android runs the word check by itself in each bucket. The restart half is done, see the design.
- [ ] 5.7 Run `gradle testDebugUnitTest assembleDebug bundleRelease`, `shared/tests/run.sh`, the
  website tests and `scripts/verify-local.sh`, and record the results in the pull request.
  **Open:** the Mac build checks in `verify-local.sh`, which need a build with voice typing.

## 6. Manual, by the maintainer

- [ ] 6.1 Approve the Help and privacy wording in English and Nepali.
- [ ] 6.2 On a real phone, preferably a Xiaomi, Samsung or similar one with strict battery settings,
  with a release build and the signed trial file: use NepType as the keyboard for two days without
  opening the app. Confirm that the words arrive and apply after a night. Note any delay when the
  keyboard first opens in the morning. After at least 9 days of only using the keyboard, note the
  bucket from `adb shell am get-standby-bucket app.neptype`.
- [ ] 6.3 Before the release reaches people: publish the privacy policy, go through the Play Data
  safety form with the answers in design decision 6, and check the store listing text.
- [ ] 6.4 After the release: publish a real word fix and confirm it arrives on the phone.
