## 1. iPhone

- [x] 1.1 Add `TypingMode` (name, short label, next, language, saved value) and make the keyboard hold it; in the simulator host check the four-step cycle, the labels, the default, an unknown saved value, a reload in Traditional, the letters page with Shift reset on entering and leaving Traditional, and the page kept between the other modes
- [x] 1.2 Reduce `NepaliKeyLayout` to its tables and remove the layout setting, its saved key, callbacks and branches; no reference to them remains under `platforms/ios`
- [x] 1.3 Give the settings picker four modes and show the Nepali digits switch on, dimmed and disabled in Traditional; in the simulator host check choosing Traditional closes the panel, all four names fit at 320, no layout picker exists, and the saved digit choice is untouched
- [x] 1.4 Move the existing Traditional host checks to the mode. Make every other host check that taps "Typing mode" a fixed number of times pick its mode by name, and make checks that only test "not English" test the exact mode. Check that `घर।` offers no marks in Traditional, and that switching with a word being typed writes the word first
- [x] 1.5 Update the voice host's bottom-row and flag checks to the mode

## 2. Android

- [x] 2.1 Add `TypingMode` with unit tests for the cycle, labels, saved values, the unknown value, and which mode changes reset the page and Shift
- [x] 2.2 Add `NepaliKeyLayout.kt` with a unit test against the Swift tables and one for keycap labels
- [x] 2.3 Lay out the eleven-column letter rows; unit-test that keys do not overlap and stay inside a 320 dp and a 411 dp keyboard
- [x] 2.4 Build the Traditional letters and extra-letters pages, relabel for Shift in place, and turn off automatic Shift
- [x] 2.5 Type directly, with `।`, digits, holds and joiners; unit-test the held menus with the number row on and off, the 0–9 hold and corner digit on digit keys, and the full stop key's label and text on each page
- [x] 2.6 Turn off suggestions at the caret in Traditional and make the preview label fit
- [x] 2.7 Use the mode in the top bar cycle, chip, Space label, settings picker and digits switch, and keep it in the saved choice
- [x] 2.8 Pass the Nepali digits flag for voice typing in Traditional, with a unit test
- [x] 2.9 Package the layout license in the app and extend the credit in `THIRD_PARTY_NOTICES.md`

## 3. Checks

- [x] 3.1 Run the simulator host, the voice host and the iPhone app build
- [x] 3.2 Run the Android unit tests and debug build
- [x] 3.3 On an iPhone simulator and on the small and large Android emulators, step through the four modes, type `नमस्ते`, use Shift, holds, digits and the extra-letters page, and open the settings; keep screenshots for the pull request. On the Android emulators also check:
  - switching to Traditional with `ghar` still being typed writes `घर` once
  - a password field, then a number field, then a normal field
  - a keyboard restart in Traditional
  - "Space before ।" on, `।` after `घर`, and `.` on the symbols page after `घर`
  - two overlapping taps after Shift
  - no Shift at the start of a sentence
  - ०–९ with the digits switch saved off, and `3` from holding `३` with the number row on
  - no suggestions or marks offered after `घर।`
  - leaving Traditional from the extra-letters page with Shift locked before it
  - all four mode names readable in the settings at 320 dp

## 4. Manual

- [ ] 4.1 Type in Traditional on a real iPhone and a real Android phone
- [ ] 4.2 Step through the modes with VoiceOver and TalkBack; with TalkBack in Traditional, press Shift, then read and type a letter
