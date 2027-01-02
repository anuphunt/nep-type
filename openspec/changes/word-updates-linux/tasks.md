# Tasks

Needs `word-updates-core` tasks 1 to 3 first. Start with the first Linux package, not before
(Maintainer Decisions in the design). Tests that need
saved words use the engine built with the test key (task 1.1).

## 1. The check

- [ ] 1.1 Build the engine with `checkout-pack` in `engine/target/test-key` in CI's Linux tests and in
  `scripts/verify-local.sh`, and set the variables of design decision 12 there. Confirm that the tests fail there, and are not
  skipped, when that engine is missing.
- [ ] 1.2 Confirm that core's Python wrappers work without creating an `Engine`, and add what is missing in
  `shared/python/neptype_engine.py`, with a test in its own process.
- [ ] 1.3 Add `words_folder()`, the state folder, the server address and the `packaged` rule to
  `neptype_ibus/settings.py`. Unit tests: no variables, absolute and relative XDG paths, checkout, checkout with
  `NEPTYPE_WORDS_DIR` absolute and relative, `packaged` with both developer variables set.
- [ ] 1.4 Add `neptype_words/schedule.py` with the saved times and the due rule. Unit tests: never checked, 23
  and 24 hours after a success, 59 and 60 minutes after a failure, a success later than now, a failure later than
  now with a success 3 hours ago and with none in 24 hours, damaged file.
- [ ] 1.5 Add `neptype_words/fetch.py`. Tests against a local server: only the allowed headers, no cookie sent back, a
  redirect refused, a status other than 200, gzip and plain answers, answers at the limit accepted, one byte
  more refused both compressed and unpacked, and a small gzip answer that unpacks to far more than 2 MB.
- [ ] 1.6 Add `neptype_words/__main__.py` with the steps of design decision 1, and `--status`. Tests with a fake
  clock, network monitor, fetch and engine: nothing new, saved, refused, not newer, could not be written,
  unreadable `latest.json`, offline for the whole wait (no request, nothing noted), online during the wait, times that
  cannot be written (no request), lock already taken, killed in the middle (waits an hour), a failure 90 seconds
  after the start (the hour counts from the failure), library without the word functions, run in a checkout with no
  settings (no request, no file), and for an installed copy the user IDs 999, 1000, 60577, 60578, 60705 and 60706. `--status`
  gives the revision a new keyboard would use and the last success, without a request, and also with nothing saved. Test
  with a real local server that never finishes: the program ends at a shortened limit and notes when.
  Test that new folders have permission 0700 and existing ones are unchanged.

## 2. The keyboard

- [ ] 2.1 Add `--words <folder>` and `words_revision` to `neptype-conformance`. Tests: revision and corrected
  word with a saved file, damaged file, missing folder, and no argument, where every answer is as today. One process
  using 42 still reports 42 after 43 is saved, and one started afterwards reports 43.
- [ ] 2.2 Pass `--words` from `CoreBridge` when there is a folder. Tests: the arguments with and without a
  folder, and that the child's environment is unchanged.
- [ ] 2.3 Test with the real engine program and the mock IBus host: save a word update while a word is being
  typed, and the suggestions stay, also for a second word in the same field; reset, and a new word in that field has the
  corrected word; move to another field, and the corrected word is offered by the same IBus engine object.
- [ ] 2.4 Measure `create` and the first suggestions with and without a saved file, on Linux and on a release build, at least 20
  starts each and the first start after a reboot. Record them in the pull request and in the design. If `create` with a
  saved file goes above 125 ms, half the limit, stop and change the design before going on.

## 3. The pad

- [ ] 3.1 Pass the folder to `Engine`. Test that the pad's first answer uses the saved words.
- [ ] 3.2 Start the check when the window opens or becomes active and one is due. Tests: due, not due, already
  running, turned off in a checkout, and the program missing, which must not disturb the pad.
- [ ] 3.3 Add the About line where word updates are on, with a test for on and off, and take screenshots.
- [ ] 3.4 Add a test that fails on network code in `app.py` and `neptype_ibus/`: `urllib`, `http.client`, `socket`,
  `requests`, `Soup`, `Gio.SocketClient` and an import of `neptype_words.fetch`. In `neptype_ibus/` it also
  fails on `neptype_words`. Confirm that it fails when each is added. Test that an overdue check starts no program when the
  mock host types.
- [ ] 3.5 Add the new files and tests to `prepare_preview.py`, and test that the zip has no `packaged` file.
- [ ] 3.6 Run the Linux tests, `shared/tests/run.sh`, the engine tests and `scripts/verify-local.sh`, and record the results in
  the pull request.

## 4. With the first package

Blocked until a change creates a Linux package. The steps below then belong to that change's pull request.

- [ ] 4.1 Add the timer and service in `platforms/linux/systemd/`, install and enable them for all users, install
  `packaged`, and depend on the system's certificates.
- [ ] 4.2 On each supported distribution: `systemd-analyze --user verify` accepts the units; the timer runs for
  a normal user, and for the login screen's account it makes no request, on a system with GDM 49 or newer (such as
  Ubuntu 26.04) and on one with an older GDM; whether it starts in an open session or only at the next
  login; and it is gone after the package is removed.
- [ ] 4.3 Check the finished package: it refuses a file signed with the test key, ignores both developer
  variables, and its library and engine program report the same revision and compatibility number.
- [ ] 4.4 Update the privacy policy in English and Nepali (design decision 11), with a website test that both describe the check
  on Linux and the IP address. Check that the package's description does not say that NepType never uses the internet.
- [ ] 4.5 Add the release to `engine/data/word-update-releases.json`, and that step to the Linux release steps, with
  the maintainer's approval if that is a Markdown file.
- [ ] 4.6 Ask the maintainer to approve, by name, a short section on the check in `platforms/linux/README.md`.

## 5. Manual, on a real Linux desktop

- [ ] 5.1 Approve the About and privacy wording in English and Nepali (maintainer).
- [ ] 5.2 With the maintainer's signed file and only the keyboard in use: let the timer make the check, then change
  to another text field and see the corrected word. IBus and its NepType process have the same process IDs as before.
  Repeat after sleep with Wi-Fi slow to return, and after the computer was off for more than a day.
- [ ] 5.3 With text in the pad: let a word update arrive. The text, cursor and undo steps are unchanged. Close and
  open the pad and see the corrected word.
- [ ] 5.4 Record the requests with a local server or a network monitor while typing in the keyboard and the pad: only the
  checking program makes any.
- [ ] 5.5 On a system without systemd, if the package can be installed on one: opening the pad makes the check.
