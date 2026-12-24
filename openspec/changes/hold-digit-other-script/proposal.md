## Why

In Nepali + EN on iPhone and Android there is no way to type ०–९ ([#355](https://github.com/anuphunt/nep-type/issues/355)). Nepali digits were added for All Nepali only (#25), so a person writing mostly Nepali + EN has to switch the typing mode to write one Nepali number. On iPhone the **Nepali digits (१२३)** switch can also still be flipped in Nepali + EN and English, where it changes nothing.

## What Changes

- Holding a digit key offers the same digit in the other script. In Nepali + EN, hold `3` and lift to type `३`. In All Nepali, where the key shows `३`, hold it to type `3`. A plain tap types what it types today.
- On Android, a held top-row letter (q to p, when the number row is off) offers both digits: the one it types today under the finger, the other script next to it.
- Each digit key shows that other-script digit small in its top corner, the way Android's q to p keys already show their digit, so the hold can be found without opening the settings.
- The chosen digit is written exactly as chosen. No setting is added and nothing is saved.
- English mode and password, number, phone, email and URL fields offer no Nepali digit and keep 0–9.
- The Nepali digits switch looks inactive outside All Nepali on both phones: off, dimmed, not tappable, with a line that says where it applies. The saved choice is kept. Android already dims it; iPhone does not.

Not in this change:

- The other choice in the issue: letting the switch apply to Nepali + EN. See design.md for why.
- Making the digits typed after a held Nepali digit follow its script (`२` held, then `0` tapped, still gives `२0`).
- The iPhone Traditional layout, which already has its own held digits.
- A TalkBack action for the other digit on Android. Its keys expose only a click today, for every held choice; iPhone already has custom actions and gets one here.
- Mac, Windows, Linux and the website.
- The engine. No conversion rule changes.

## Capabilities

### New Capabilities

- `digit-keys`: what the phone keyboards' digit keys offer when held, and when the Nepali digits switch can be used.

### Modified Capabilities

None.

## Impact

- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`, `SettingsPanel.swift`, and the simulator host checks.
- `platforms/android/.../ime/HeldKeys.kt`, `NepTypeInputMethodService.kt`, `SettingsPanel.kt`, and their unit tests.
- No engine, dictionary, saved-setting or data format change.
