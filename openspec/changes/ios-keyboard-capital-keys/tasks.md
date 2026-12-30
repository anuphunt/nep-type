# Tasks

## 1. Setting and storage

- [ ] 1.1 Add `showLowercaseKeysKey = "neptype.keyboard.showLowercaseKeys"` and
  `savedShowLowercaseKeys` (default `true`) in `KeyboardViewController.swift`; mirror
  it into a view property loaded at startup and verify existing default-on behavior is
  unchanged.
- [ ] 1.2 Add `showLowercaseKeys` init parameter, `onShowLowercaseKeys` callback and
  `showLowercaseKeysRow` ("Show Lowercase Keys", identifier
  `keyboard-show-lowercase-keys`) to `SettingsPanel.swift`, placed after the phone-only
  Haptics/Key preview block and before the "Space before ।" row; pass the saved value and
  wire the callback in `showSettings()` to save, update the property, reset
  `shownUppercase` and call `updateKeyboard()`; verify the panel fits at 320pt.

## 2. Drawn case, typing and Shift state

- [ ] 2.1 In `updateCase()`, keep Shift glyph/value from the real `uppercase` and drive
  letter titles, `letterSize`, `letterLift` and accessibility labels from
  `upper || !showLowercaseKeys`; leave `typesDirectly` and non-letter pages untouched;
  verify default-on labels/fonts are unchanged.
- [ ] 2.2 Add `KeyboardColors.shiftActive` (light `#AFC4F5`, dark `#5A678A`). In
  `updateCase()`, outside the symbol/glyph guard on every call, set the Shift key
  resting fill to `shiftActive` when `!typesDirectly && !showLowercaseKeys && upper`,
  otherwise `KeyboardColors.key`; verify the switch turning on, Shift state changes with
  the glyph unchanged, and Traditional mode all keep the right fill.
- [ ] 2.3 Cache the real capital state in `updateCase()` and make `typeKey(_:)` derive
  Roman letter-key typed case from the button's canonical lowercase letter and that
  cached state instead of the drawn `currentTitle`, so typing matches what Shift shows;
  leave digits, punctuation, direct text, held alternates and other pages on the
  existing title path; verify tapped output matches the switch-on output with Shift off,
  Shift on, caps lock and automatic capitalization.

## 3. Tests and verification

- [ ] 3.1 Add SimulatorHost checks for the default-on switch, turning it off and on,
  capital labels/font/lift/accessibility labels in Nepali + EN, All Nepali and English
  and literal fields, Shift Off/On/Caps lock values and glyph/fill states, and automatic
  capitalization; verify the new checks fail before the changes and pass after.
- [ ] 3.2 Add SimulatorHost checks that typed text with the switch off matches the switch
  on for Shift off, Shift on (including capital Nepali forms), caps lock, English and
  literal fields, and that toggling after text is typed keeps the text; add
  reload-persistence, Traditional mode (Shift fill unchanged) and symbols-page checks.
- [ ] 3.3 Run `platforms/ios/Tests/SimulatorHost/run.sh` on a simulator and any affected
  core tests; capture light and dark off-state Shift screenshots for the PR as required
  by `CLAUDE.md`.
- [ ] 3.4 Manual on a real iPhone and iPad: check Keyboard settings row placement at
  normal and large text sizes, off-state key labels and Shift fill in light and dark
  appearance, typing in all modes and literal fields, Traditional mode, and VoiceOver
  labels/values for keys and Shift.
