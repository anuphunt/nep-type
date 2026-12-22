# Proposal

## Why

On Android, numeric input fields currently show the same QWERTY letter layout as
text fields, only with transliteration, suggestions and extra controls disabled
(issue #331 shows an Outlook "Enter the number shown to sign in" field with the
English QWERTY keyboard). The Android `EditorInfo.inputType` contract and the
keyboards people already use — Gboard, AOSP LatinIME, HeliBoard, FUTO Keyboard,
FlorisBoard and Unexpected Keyboard — show a dedicated number pad for
`TYPE_CLASS_NUMBER`, a phone dialpad for `TYPE_CLASS_PHONE` and a number pad with
date/time separators for `TYPE_CLASS_DATETIME`. NepType has no numeric or phone
keypad layout, so numeric fields require tapping letter keys.

## What Changes

- Automatically choose a keypad layout from the focused editor's `inputType`
  instead of always showing QWERTY:
  - `TYPE_CLASS_NUMBER` (normal, password, decimal and signed variations) and
    `TYPE_CLASS_DATETIME` show a 4×4 number pad.
  - `TYPE_CLASS_PHONE` shows a 4×4 phone dialpad with a phone-symbols page.
  - Text, URL, email, password, app typing-pad and `TYPE_NULL` fields keep the
    existing text keyboard unchanged.
- Match the Gboard/AOSP/HeliBoard 4×4 key positions that Android users already
  know: digits 1–9, function column with minus, space and Delete, bottom row
  with punctuation, `0` and the editor action key.
  - Number fields use `, 0 .`; date, time and datetime fields swap the
    punctuation for `/`, `:` and the combined datetime key.
  - Phone fields show dialer letter hints on 2–9, `*#` to open a phone-symbols
    page, `0`/`+` and `-`/`+` held choices, and the standard phone-symbol keys
    including Pause (comma) and Wait (semicolon).
- Preserve all existing literal-field protections in the keypads: no
  transliteration, no Devanagari digits, no suggestions, emoji, clipboard paste,
  typing-mode switch or settings; ASCII characters only, and the existing
  non-interactive literal bar remains unchanged.
- Reuse existing key behaviour: editor action labels/actions, Delete tap,
  repeat and slide, Space hold/slide cursor movement, haptic feedback and key
  preview, virtual-key accessibility, and responsive geometry for narrow,
  compact and sideways layouts. No new settings are added.
- Update the Android JVM tests for input-type selection, keypad rows and
  outputs, held choices, page transitions, geometry and accessibility labels,
  plus manual device checks for real number, phone, datetime and text fields.

The visual catalogue for these layouts is
[`visuals/numeric-keypad-variations.html`](visuals/numeric-keypad-variations.html)
with a rendered screenshot at
[`visuals/numeric-keypad-variations.png`](visuals/numeric-keypad-variations.png).

Out of scope: iOS, Windows, macOS and Linux keyboards; engine, dictionary or
website changes; a separate 3-column PIN/number-password layout; AM/PM popups;
custom user keypad layouts; overriding apps that declare a text input type for a
numeric field; Gboard's suggestion/autofill strip, speech or emoji toolbar.

## Capabilities

### New Capabilities

- `android-numeric-keypad`: Automatic number, phone and date/time keypad layout
  selection and behaviour for Android input fields.

### Modified Capabilities

None.

## Impact

- Android frontend only:
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/NepTypeInputMethodService.kt`
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/KeyboardView.kt`
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/Keypad.kt` (new
    pure keypad model and layout definitions)
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/HeldKeys.kt`
    (keypad held choices if not kept in the new model)
  - `platforms/android/app/src/test/java/app/neptype/keyboard/ime/` (new keypad
    tests and updates to keyboard logic tests)
- No engine, dictionary, data format, privacy, analytics or network changes.
- Visible change: numeric, phone and datetime fields open the appropriate
  keypad automatically; text fields keep the existing keyboard. The Android
  number-row preference no longer adds a row while a keypad is active.
