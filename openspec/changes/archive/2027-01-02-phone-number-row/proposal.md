# Proposal

## Why

People typing on the phone keyboards asked for a number row above QWERTY, as on Gboard. #506 added it, on by default, and made a tapped digit end the Roman word before it, so `covid19` became `कोभिड19` and `ram123@gmail.com` became `राम123@gmail.com`. The maintainer then agreed one simple rule for digits in every typing mode, with the row as a choice. This change finishes the row with those decisions. Part of #496; it does not add Gboard's toolbar. Keyboard height (#490) and the shortcuts bar (#482) stay as they are, apart from the extra row when the setting is on.

## What Changes

- Show a `1 2 3 4 5 6 7 8 9 0` row above the letter rows on the iPhone and Android keyboards in every typing mode when **Number row** is on. The symbols page keeps its own digits and does not get a second copy.
- **Number row** is in the keyboard settings on both phones and is **off** until the person turns it on. A saved choice is kept.
- The typing mode decides the digits, on the number row and on the `123` page: a tap types `0–9` in English and Nepali + EN, and `०–९` in All Nepali and Traditional. A hold types the same digit in the other script, now also in English on both phones and on Traditional's `123` page on iPhone. Literal fields type `0–9` with no Nepali digit on hold.
- A tapped digit never ends a Roman word, so `covid19`, `mp3` and `ram123@gmail.com` stay whole. A held digit ends the word first: `ghar`, then hold `2`, is `घर२`.
- **Removed on iPhone and Android:** the **Nepali digits (१२३)** switch. A saved choice is ignored, and dictated numbers follow the mode too. The Mac, Windows and Linux apps and the website keep the switch.
- Keep the row off the number and symbol pages, the Android keypad, and phone landscape. Letter keys keep their size.
- One-handed mode, swipe typing, the suggestion bar and shortcuts keep working with the extra row.

## Capabilities

### New Capabilities

- `phone-number-row`: the number row on the iPhone and Android letter layouts, the **Number row** setting, height, and when the row is hidden.

### Modified Capabilities

- `digit-keys`: the mode decides the digits, every digit key outside literal fields offers the other script when held, and the phone switch is gone.
- `phone-typing-modes`: Traditional on iPhone hides held digits on the top letter row while the number row is shown, as Android already does, and its digit keys offer `0–9` when held.
- `ios-one-handed-keyboard`: one-handed keys keep the number row when it is on.
- `nepali-digits-switch`: the phones have no such switch.
- `ios-voice-typing`, `android-voice-typing`: dictated numbers follow the typing mode.
- `phone-text-shortcuts`: one scenario no longer names the removed switch.

## Impact

- iPhone: `KeyboardViewController.swift`, `KeyLayout.swift`, `SettingsPanel.swift`, `NepaliKeyLayout.swift`, simulator-host and voice-host checks.
- Android: `NepTypeInputMethodService.kt`, `SettingsPanel.kt`, `HeldKeys.kt`, `NepaliKeyLayout.kt`, `KeyboardSettings.kt`, `Engine.kt` and their unit tests.
- People who had Nepali digits off in All Nepali now hold a digit key for `0–9`. The maintainer accepted that.
- No engine, dictionary, Mac, Windows, Linux or website change.
