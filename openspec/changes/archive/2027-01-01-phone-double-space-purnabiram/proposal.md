# Proposal

## Why

People asked for the familiar double-space shortcut so a sentence can end with the Nepali full stop `।` without leaving the letters page. Both phone keyboards already try this, but Android checks only Java letters and digits, so a word that ends in a vowel sign or other mark (`हो`, `छु`, `नमस्ते`) never converts. The shortcut also fires after numbers, which is easy to hit by accident.

## What Changes

- Double-tapping Space on the iPhone and Android keyboards still writes `। ` after a Nepali word, and `. ` after an English word, including in Nepali + EN.
- A Nepali word character includes letters and the marks that belong to the word (vowel signs, virama, anusvara, chandrabindu, visarga, ZWJ, ZWNJ). Digits, danda, other punctuation, a space, and the start of the text do not trigger it.
- After a closing bracket or quote, the letter before it decides: `(घर)। `, `"ok". `. Without a letter there, as in `(5)`, the spaces stay.
- After an English word is corrected by the first Space, the second writes `. ` on both phones.
- A Roman word still being composed is committed first, so the word is not lost or converted twice.
- A new setting, **Double-space ।**, is on by default on both phone keyboards. Off, a second Space stays a space.
- Ordinary spaces and no-break spaces both count. Timing stays the keyboards' current 0.5 seconds.

Not in this change:

- Mac, Windows, Linux and the typing pads. They have no phone-style Space double-tap.
- Changing what a typed `.` becomes, or the **Space before ।** setting.
- Help-page wording.

## Capabilities

### New Capabilities

- `phone-double-space`: when a second Space tap on a phone keyboard becomes `। ` or `. `, and when it stays a space.

### Modified Capabilities

- `full-stop`: a purnabiram written from double Space, and the phone double-Space scenario with **Space before ।**, apply when **Double-space ।** is on.

## Impact

- Android: `NepTypeInputMethodService.spaceKey`, a small decision helper, `SettingsPanel`, `KeyboardSettings`, JVM tests.
- iPhone: `KeyboardViewController.spaceKey`, the same decision helper, `SettingsPanel`, simulator host checks, and the macOS core tests for the helper.
- No engine, dictionary, C ABI or accuracy-baseline change.
