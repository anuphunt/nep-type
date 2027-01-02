# Proposal

## Why

People typing on the phone keyboards asked for a number row above QWERTY, as on Gboard. Android already has that row behind a **Number row** setting that is off until someone turns it on. iPhone has no number row. This change shows the row on both phones by default, with a setting to hide it, and keeps digit typing, composing words and keyboard height consistent with the rest of each keyboard. Part of #496; it does not add Gboard's toolbar. Keyboard height (#490) and the shortcuts bar (#482) stay as they are, apart from the extra row when the setting is on.

## What Changes

- Show a `1 2 3 4 5 6 7 8 9 0` row above the letter rows on the iPhone and Android keyboards in every typing mode that shows a letter layout, including Traditional. Traditional's letter pages do not already have a digit row; the symbols page keeps its own digits and does not get a second copy of the number row.
- Add **Number row** to the iPhone keyboard settings. Keep the existing Android **Number row** switch. Both are on by default. Turning the switch off hides the row and restores today's height.
- A tap on a number-row key types the same digit the symbols page types in that mode: `0–9` in English and Nepali + EN, `०–९` in All Nepali when Nepali digits are on and in Traditional, and `0–9` in literal fields. Holding a number-row key offers the other script, as the symbols-page digit keys already do.
- A number typed while a word is being composed commits that word first. On iPhone, an English marked word and a following digit are written in one `insertText`, so the word is not lost.
- Keep the row off the number and symbol pages, the Android keypad, and phone landscape, matching Android today. Letter keys keep their size; the keyboard grows by one shorter row on Android and by one key row on iPhone, and phone landscape stays at today's height.
- One-handed mode, swipe typing, the suggestion bar and shortcuts keep working with the extra row.

## Capabilities

### New Capabilities

- `phone-number-row`: the number row on the iPhone and Android letter layouts, the **Number row** setting, height, and when the row is hidden.

### Modified Capabilities

- `digit-keys`: held number-row keys on iPhone follow the same other-script rule as Android's number row.
- `phone-typing-modes`: Traditional on iPhone hides held digits on the top letter row while the number row is shown, as Android already does.
- `ios-one-handed-keyboard`: one-handed keys keep the number row when it is on.

## Impact

- iPhone: `KeyboardViewController.swift`, `KeyLayout.swift`, `SettingsPanel.swift`, `NepaliKeyLayout.swift`, simulator-host checks and `KeyLayoutTests.swift`.
- Android: default of `neptype.keyboard.numberRow` in `NepTypeInputMethodService.kt`; existing layout, hold and one-handed tests stay.
- Specs listed above. No engine, dictionary or Mac change.
