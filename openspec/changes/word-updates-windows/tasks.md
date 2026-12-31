# Tasks

Needs `word-updates-core` tasks 1 to 3 first, and core task 5.3 (the website's report form passes
`words` on) before 4.1 is released. File names are under `platforms/windows/` unless they say otherwise.
Tests that load words use engines built with the test key (task 5.1).

## 1. Find and load saved words

- [ ] 1.1 Add `include/words_folder.h` with the known-folder lookup from design decision 4. It has no
  network code and only reads. Link `shell32` to the keyboard. Test that 32-bit and 64-bit give the same
  path and that a failed lookup gives none.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 1.2 Pass the folder to `Engine` and `NepaliDigitsDefaults` in `tsf/live_service.cpp`, in
  `include/pad_document_worker.hpp` and on the pad's `nepaliDigits()` thread. With no folder the
  built-in words are used.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 1.3 Test in the pad's worker, and with the digits thread running first, that the saved words
  are used.
  Open: written, not yet compiled or run on Windows; needs the first CI run.

## 2. Check and download

- [ ] 2.1 Add `include/word_updates.h`, used by the pad only: the due rule, one check at a time, the
  saved times and the engine calls, with the clock, fetch, engine and store passed in. Portable unit tests
  in `tests/run.sh` and CTest: never checked, 23 and 24 hours after a success, 59 and 60 minutes after a
  failure, last success later than now, last failure later than now, only the failure later than now
  with a success 3 hours ago, no newer revision, saved, refused, not newer, could not be written,
  unreadable `latest.json`, failed download, two checks at once.
  Open: the portable tests pass in `tests/run.sh`; CTest needs the first CI run.
- [ ] 2.2 Add the small class that loads the engine DLL for the three checking functions, checks the
  ABI number and frees the DLL. Test that the DLL is gone afterwards and that words saved while a
  pad engine runs leave its revision unchanged.
  Open: checked on a Mac with the real engine; the Windows part needs the first CI run.
- [ ] 2.3 Add the WinHTTP part as in design decision 3. Tests against a local server: the `NepType`
  User-Agent and no header beyond those core allows, no cookie sent back after the server sets one, a redirect refused
  to the same and to another host, a status other than 200, a compressed answer, 1 KB and 2 MB answers accepted, one byte more refused without
  reading on, and a server that never answers. Test that an untrusted certificate is refused.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 2.4 Create the folder and give the two sandbox groups inherited read access before each save.
  Tests: the permissions on the folder and on a file saved twice, none added to `NepType`, a folder
  that exists already, permission that cannot be set (the file is still saved), and an account folder with Devanagari
  letters.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 2.5 Call the check from `main.cpp`: when the pad opens with a window, 2 minutes after a
  background start, then every 30 minutes, with a timer ID and a `WM_TIMER` branch of its own. Compile it in
  only with `NEPTYPE_ENABLE_UPDATES`, whether or not WinSparkle loads. Test that quitting during a check takes less than the
  installer's 5 seconds.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 2.6 Add CMake options for the server address and for the 2-minute and 30-minute waits, and make
  packaging fail when they are not `https://neptype.com`, 2 minutes and 30 minutes.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [x] 2.7 Extend `landing-page/tests/windows-appcast.test.mjs`: the keyboard's sources, the headers
  they include and `words_folder.h` must not mention `word_updates`, WinHTTP or WinINet. Confirm that
  it fails when one does. Keep the network library check in `installer/verify.ps1` as it is and
  correct its comment.

## 3. New words in the pad

- [ ] 3.1 Let the worker report the revision in use, and drop the worker as in design decision 6, after a
  save and when the window is hidden. Tests: hidden and empty, hidden with text and a chosen spelling,
  shown and empty, practice screen open, and a worker already on the last saved revision. Also: when
  something else held the DLL while the worker was dropped and started again, the next hide drops it
  again and the pad then uses the new words.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 3.2 Keep the All Nepali digits default when the worker is dropped. Test that learned words, mode and
  settings are the same after the worker starts again, and that with no saved digits choice the
  notification-area menu shows the same "Nepali digits" state straight after the drop.
  Open: written, not yet compiled or run on Windows; needs the first CI run.

## 4. Reports and text

- [ ] 4.1 Add the revision the worker reports (task 3.1) to `link()` in `include/report_link.hpp`
  as `words` when a word is filled in. Extend `tests/report_link_test.cpp`: with a word, without a
  word, engine not loaded.
  Open: `tests/report_link_test.cpp` passes; the pad's side needs the first CI run.
- [ ] 4.2 Add the greyed line to the More menu and check that a screen reader can reach it. Take
  screenshots of the menu for the pull request, at normal and high scaling.
  Open: written; the check and the screenshots need the first CI run.
- [x] 4.3 Update `installer/preview.txt` and the comments in design decision 8.
- [x] 4.4 Update the privacy policy and, if still needed, the report form text in English and Nepali, with a
  website test that both languages describe the Windows check and the IP address. Read first what
  other platforms have already changed there.
- [ ] 4.5 Ask the maintainer to approve, by name, a line in `platforms/windows/README.md`, new rows in
  `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md`, and the release step "add this release to
  `engine/data/word-update-releases.json`" wherever Windows release steps are kept.
  Open: needs the maintainer.

## 5. Checks on Windows in CI

- [ ] 5.1 Add the `words` job after `package`: build the 64-bit and 32-bit engines with
  `external-pack,checkout-pack` in their own folder, and never upload or package them. Check in `package` that
  the shipped engines refuse a file signed with the test key.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.2 Load the saved words with the 64-bit and 32-bit engine in normal, elevated, low-integrity and
  AppContainer processes, also a restricted (LPAC) one if it can load the DLL at all, using the helpers in `tests/voice_pipe_test.cpp` and `tests/medium_process.h`. In the
  sandboxed and low-integrity ones, writing, renaming and deleting the file must fail. In the
  sandboxed one, reading the draft and learned words must fail. Confirm that the folder lookup inside the
  AppContainer gives the real path.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.3 Extend the native keyboard test (`tests/native_tsf_test.cpp`), in 64-bit and 32-bit: a new
  process uses the saved words; a running one keeps them after a newer save; `Deactivate` and
  activate again uses the newer ones; with a second thread still active, both keep the old ones.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.4 Damaged, empty, too large and older signed files, a missing folder and a file another
  process holds without sharing: the keyboard starts and types.
  Open: written, not yet compiled or run on Windows; needs the first CI run. An older file cannot be tested while the built-in revision is 0.
- [ ] 5.5 Whole path: a pad built for a local server with short waits (task 2.6) and started with `--background` fetches a test
  file, and a new test host then types the corrected word. Record the requests. Repeat with
  `CheckForUpdates` off and with `WinSparkle.dll` missing, and confirm that `Software\NepType\Updates` is
  unchanged. Also start the pad with a window and a check due, and confirm that it makes a request before
  the first timer wait has passed. Leave a pad running after a successful check, once from each kind of start, set
  `LastSuccess` back by more than 24 hours, and confirm that it makes another request.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.6 Measure the keyboard's start with and without a saved file, in 64-bit and 32-bit, and record it
  in the pull request.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.7 In `installer/verify.ps1` and `installer/verify-voice.ps1`, set `LastSuccess` before the shipped
  pad first starts, including a start by the installer, so that CI does not call neptype.com. At the
  end of the pad checks in both, confirm that no request was due: `LastSuccess` is unchanged and there
  is no `LastFailure`.
  Open: written, not yet compiled or run on Windows; needs the first CI run.
- [ ] 5.8 Run the Windows workflow, the engine and website tests and `scripts/verify-local.sh`, and
  record the results in the pull request.
  Open: the local checks have run; the Windows workflow and the pull request are missing.

## 6. Manual, by the maintainer or someone with a Windows PC

- [ ] 6.1 Approve the menu, installer and privacy wording in
  English and Nepali.
- [ ] 6.2 With a signed trial file, on Windows 10 and Windows 11: leave the pad in the notification
  area for a day and confirm that words arrive. Then type in a newly opened Notepad, Word, a
  browser, a Store app and an app run as administrator. Record any app that keeps the built-in words.
- [ ] 6.3 In an app left open, switch away with Win+Space and back, and record in which apps the new
  words appear. Correct the design if it differs.
- [ ] 6.4 Before the release reaches people, publish the privacy policy. After it, publish a real word fix
  and confirm that it arrives.
