# Tasks

Needs `word-updates-core` tasks 1 to 3, and its task 5.2 to 5.3 before a release. Simulator tests use the engine
built with the test key (task 1.3). Phone tests need the maintainer's signed trial file.

## 1. Load saved words

- [x] 1.1 Give the words folder in `Sources/NepaliCore` its iOS default, `Words` in the App Group from
  `NepTypeAppGroup`, used by `ready` after the pack. A folder set earlier wins. No group or no file means built-in words.
- [x] 1.2 Check that the Swift wrappers for `wanted` and `save` do not run `ready`, and that the one for the
  revision does. Test each in its own process.
- [x] 1.3 Add `--test-key` to `scripts/build-apple-engine.sh`, writing to a separate folder. Check that the
  Xcode project does not refer to it and that a release build refuses a file signed with the test key.
- [ ] 1.4 Add `Tests/WordsHost` and run it in CI next to the other hosts. With a saved file, each in its own process: creating a
  `KeyboardViewController` and doing nothing else gives the saved revision; so does creating the pad; a missing,
  damaged and unreadable file gives the built-in one. A second keyboard in a process with a newer file saved
  meanwhile keeps the first revision.
  Open: passes on a local simulator; the CI step has not run yet, because nothing is pushed.

## 2. Check and download

- [x] 2.1 Add `WordUpdates.swift` with the due rule, the fetch, the engine calls and the saved times. Tests with a
  fake clock, fetch, engine and scheduler: never checked; 23 and 24 hours after a success; 59 and 60 minutes after a
  failure; last success later than now; last failure later than now, with and without a recent success; no newer
  revision; saved; refused; not newer; could not be written; unreadable `latest.json`; failed download; cancelled; two
  callers at once; analytics off.
- [x] 2.2 Add the HTTP part. Tests against a local server: `User-Agent` is `NepType`, `Accept-Language` is `*`
  whatever the device's language, no cookie sent back, no other header that names the app, device or person; a redirect refused; a
  status other than 200; 1 KB and 2 MB accepted, and one byte more refused without reading on, also when compressed.
- [ ] 2.3 Create the folder with no protection and no backup, and set the protection on the file after each save and
  at each check. Test both attributes after a first and a second save.
  Open: the simulator does not report file protection, so the tests check that it is asked for on the folder and the file
  before and after each save, and that neither is in backups. Reading it back needs a phone (with 6.1).
- [x] 2.4 Add the `fetch` background mode and the task name to `Info.plist`, register the task in `didFinishLaunching`,
  and ask for the next run as in design decision 1. Test the requested date at the start of a run with a check due (one hour
  from then), after a success, a failure, a cancelled run and a check that was not due, and that a refused request
  changes nothing.
- [x] 2.5 Call the check from `sceneDidBecomeActive`, with the background task assertion in design decision 1. Test with a
  fetch that never answers and a fake assertion: the call returns at once with the assertion taken, and when its time is up
  the request is cancelled and the assertion ended once. It is also ended once when a check completes, and not taken when no check is due.
- [x] 2.6 Extend `check-ios-voice.py` and `scripts/tests/test_ios_voice.py` as in design decision 7. Confirm that each
  new rule fails when the forbidden thing is planted.

## 3. Start in the background

- [x] 3.1 Record how a start looks today. Then make the parts replaceable as in design decision 5, move the window, the pad and
  `AppAnalytics.start()` to `sceneWillEnterForeground`, keep links from both scene methods while there is no pad, and do
  nothing in `sceneDidEnterBackground` without a pad.
- [x] 3.2 Tests in `WordsHost` with the real `SceneDelegate`, a draft saved in a folder, and a counted pad, analytics start and
  request to Apple.
  - Connected but not in front, with the draft file unreadable as on a locked phone, and `sceneDidEnterBackground` called: no pad,
    no analytics, no request to Apple, and the draft file and the waiting count of finished words unchanged.
  - Then a newer word file is saved, the draft made readable and the scene brought to the front: the pad has the draft and uses the
    new revision. `neptype://voice` and `neptype://my-words`, each arriving before and after `sceneWillEnterForeground`,
    open their page once.
  - Ordinary starts: with and without a draft, first start with the setup guide, both links, a report saved in the keyboard, and
    a word check that never answers, where the pad still appears. No blank frame compared with 3.1's record.
  - Confirm that the checks of the first group and of the draft fail when the pad is made in `scene(_:willConnectTo:)`, and that the link tests fail when
    `scene(_:openURLContexts:)` does not keep its link.

## 4. Reports and text

- [x] 4.1 Add `words` to reports from the pad, Help and the keyboard, and use the saved version, as in design decision 9.
  Extend the checks in `ContainerHost.swift` and `Tests/SimulatorHost`: app and keyboard with different revisions, revision 0, a report without a
  number, `words` sent as a number, and the text the form shows.
- [x] 4.2 Add the Help line. Take screenshots of Help and the report form on a small and a large iPhone for the pull request.
- [x] 4.3 Update the privacy policy in English and Nepali, with a website test that both languages describe the check for
  iPhone and iPad, Background App Refresh and the IP address. Check that the voice typing rewording still finds its sentences.
- [ ] 4.4 Add the step "add this release to `engine/data/word-update-releases.json`" where iPhone release steps are
  kept, with the maintainer's approval if that is a Markdown file.
  Open: the steps are in `.claude/skills/build-release/SKILL.md`, which needs that approval.

## 5. Checks in the simulator

- [x] 5.1 Whole path in `WordsHost`: publish a test file on a local server, let `WordUpdates` fetch it, start the host again
  and see the corrected word in the keyboard and the pad.
- [x] 5.2 Nothing lost, in `WordsHost` with a draft store that saves to a folder, and a word update that removes a chosen spelling and changes a word nobody chose. In a
  new process the pad has the same Roman text, mode and chosen spelling, and shows the new first spelling
  for the other word. My words, learned words and settings are as before, and a My words entry still comes first when the update
  puts another word first. In the same process, saving a file leaves the pad's undo and an unsaved My words form alone.
- [x] 5.3 Measure the first keyboard's start and peak memory with and without a saved file, on a release build, against the limits in design decision 8.
  In the simulator, with an optimized test host: about 25 ms more until the keyboard's view is made (170 and 193 ms, median of 5),
  and no more memory (45.4 and 45.5 MB at most). The oldest phone is in 6.1.
- [ ] 5.4 Run the iOS test scripts, `swift test`, the website tests and `scripts/verify-local.sh`, and record
  the results in the pull request.
  Open: all were run on this change before the newest main was merged in. Run them again after that merge, and record them there.
  Not passing, and the same on main without this change: `popup_hides` in `Tests/SimulatorHost`, `live_document_above_keyboard` and
  `live_document_centered` in the app's tests on an iPhone SE, and "Bundled index shape" in `verify-local.sh`, whose input file
  is not in the repository.

## 6. On a real iPhone

- [ ] 6.1 Before the release, and before anything else here: put the signed trial file in the App Group from a debug build,
  turn Full Access off, and confirm that the real keyboard uses it. Repeat with Full Access on. Restart the phone and note
  whether NepType's keyboard can open before the first unlock and, if so, which revision it has. Measure start and memory on the
  oldest iPhone available. If the file cannot be read, stop and ask the maintainer.
  Also read back the protection of the folder and the file (2.3).
  Open before the release: the trial app reads the file in the simulator, which does not prove this. No iPhone has been tried.
  The maintainer chose to build the rest first.
- [ ] 6.2 How long the keyboard's process lives: note its process ID with `xcrun devicectl device info processes`
  over three days of normal use, across several apps, after closing the keyboard and after a night. Record whether each app gets its own process.
- [ ] 6.3 Background refresh: start the task once from the debugger, unlocked and locked. Record whether iOS connects the
  scene, and confirm that a saved draft is still there and that the app switcher card looks right. After such a start, open
  NepType once with "Add word" and once with voice typing in the keyboard: each opens its page. Then, for a week each,
  record when iOS runs it by itself with NepType opened daily and with only the keyboard used. Also after swiping the app away, in Low
  Power Mode, and after a restart. Correct the design where it differs.
- [ ] 6.4 Record the real requests of a release build and confirm the headers.

## 7. Manual, by the maintainer

- [ ] 7.1 Approve the Help, report form and privacy wording in English and Nepali.
- [ ] 7.2 Answer the open question in the design with the result of 6.2. Look again at the decision about people who
  never open NepType with the result of 6.3.
- [ ] 7.3 Before the release reaches people: publish the privacy policy, check what Netlify keeps of IP addresses, and go
  through the App Store answers in design decision 11.
- [ ] 7.4 After the release: publish a real word fix and confirm that it arrives in the keyboard on a phone.
