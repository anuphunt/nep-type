# Tasks

## 1. Android default

- [ ] 1.1 Change the missing **Number row** value to on in the Android keyboard and verify a unit test that a fresh install shows the row
- [ ] 1.2 Keep an explicit off choice hiding the row and verify the existing hold, Traditional and one-handed tests still pass with the row on and off

## 2. iPhone number row

- [ ] 2.1 Add the **Number row** setting, on by default, and verify the settings switch is named Number row and starts on
- [ ] 2.2 Show the digit row above the letters in every typing mode and verify Nepali + EN, English, All Nepali with digits on and off, and Traditional letters pages show `1`–`0` or `१`–`०`
- [ ] 2.3 Type and hold number-row digits with the same rules as the symbols page and verify Nepali + EN tap `3`, All Nepali tap `३`, Traditional tap `१`, and hold `5` types `५`
- [ ] 2.4 Commit a composing word before a number-row digit, including one `insertText` for an English marked word plus the digit, and verify `ghar` then `2` is `घर2` and `office` then `2` is `office2`
- [ ] 2.5 Grow iPhone height by one key row, hide the row in phone landscape, keep one-handed keys 320 points wide, and verify `KeyLayoutTests` still match Apple with the row off
- [ ] 2.6 Pass number-row visibility into Traditional letter holds, rebuild cached Traditional rows when the setting changes, and verify a held top-row letter offers no digit while the row is on
- [ ] 2.7 Update simulator-host Traditional coordinate checks so a prepended number row does not shift `directPoint` onto the wrong keys, and verify those checks still pass with the row on

## 3. Integration

- [ ] 3.1 Run Android unit tests and the iPhone core and simulator-host checks that this environment can run, and record the results
- [ ] 3.2 Capture real keyboard screenshots of the number row in Nepali and English on iPhone and Android, light mode, small and large screens where the environment allows

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result.
