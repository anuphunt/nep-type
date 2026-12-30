# Tasks

## 1. Setting and storage

- [x] 1.1 Add `showLowercaseKeysKey = "neptype.keyboard.showLowercaseKeys"` and
  `savedShowLowercaseKeys` (default `true`) in `KeyboardViewController.swift`; mirror
  it into a controller property loaded at startup and again in `viewWillAppear` before its
  `updateKeyboard()`, and verify existing default-on behavior is unchanged.
- [x] 1.2 Add `showLowercaseKeys` init parameter, `onShowLowercaseKeys` callback and
  `showLowercaseKeysRow` ("Show Lowercase Keys", identifier
  `keyboard-show-lowercase-keys`) to `SettingsPanel.swift`, placed after the phone-only
  Haptics/Key preview block and before the "Space before ।" row; pass the saved value and
  wire the callback in `showSettings()` to save, update the property and
  call `updateKeyboard()`; verify the panel fits at 320pt.

## 2. Drawn case, typing and Shift state

- [x] 2.1 In `updateCase()`, keep Shift glyph/value from the real `uppercase`, cache it as
  `typesUppercase`, and drive
  letter titles, `letterSize`, `letterLift` and accessibility labels from
  `upper || !showLowercaseKeys`; leave `typesDirectly` and non-letter pages untouched;
  verify default-on labels/fonts are unchanged.
- [x] 2.2 Add `KeyboardColors.activeShift` (0.56 light, 0.53 dark). In `updateCase()`,
  outside the symbol guard, set the Shift key's resting fill to it when `upper` is true,
  the switch is off and `typesDirectly` is false, and to `KeyboardColors.key` otherwise.
- [x] 2.3 Make `typeKey(_:)` type a Roman letter key from its canonical lowercase letter and
  the cached `typesUppercase`, not the drawn `currentTitle`; leave digits, punctuation,
  direct text, held alternates and other pages on the existing path; verify tapped output
  matches the switch-on output with Shift off, Shift on, caps lock and automatic
  capitalization.

## 3. Tests and verification

- [x] 3.1 Add SimulatorHost checks for the default-on switch, turning it off and on,
  capital labels/font/lift/accessibility labels and key preview in Nepali + EN, All Nepali and English
  and literal fields, Shift Off/On/Caps lock values and glyph/fill states, and automatic
  capitalization; verify the new checks fail before the changes and pass after.
- [x] 3.2 Add SimulatorHost checks that typed text with the switch off matches the switch
  on for Shift off, Shift on (including capital Nepali forms), caps lock, English and
  literal fields, that a tap types the case Shift shows, and that toggling after text is
  typed keeps the text; add reload-persistence, changed-in-another-copy (`viewWillAppear`),
  Traditional mode and symbols-page checks.
- [x] 3.3 Run `platforms/ios/Tests/SimulatorHost/run.sh` on a simulator and any affected
  core tests; capture light and dark off-state Shift screenshots for the PR as required
  by `CLAUDE.md`.

## 4. Manual checks (a person, on real devices)

- [ ] 4.1 On a real iPhone and iPad: check Keyboard settings row placement at
  normal and large text sizes, off-state key labels and Shift fill in light and dark
  appearance, typing in all modes and literal fields, Traditional mode, and VoiceOver
  labels/values for keys and Shift.
