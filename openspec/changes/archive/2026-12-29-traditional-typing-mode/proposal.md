## Why

The iPhone keyboard has a Traditional layout (#183), but it is a separate "Nepali layout" setting far down the settings panel, so people who look for it do not find it. The maintainer wants it to be the fourth typing mode, reached from the same top-bar button as the other three. The Android keyboard has no Traditional layout at all and needs the same.

## What Changes

- The typing modes on iPhone and Android become English, Nepali + EN, All Nepali and Traditional. Tapping the mode name in the top bar steps through them in that order and then starts again.
- The mode picker at the top of the keyboard settings has the same four choices.
- The "Nepali layout" setting is removed from the iPhone settings, with its saved value and the code that only served it. Traditional no longer combines with Nepali + EN or All Nepali.
- The Android keyboard gets the Traditional layout: the letters, Shift letters, held letters and extra-letters page that the iPhone has.
- In Traditional the Nepali digits switch is shown on, dimmed and not changeable, because Traditional always types ०–९. On iPhone it was hidden.
- The short mode label for Traditional is `कख`, so it can be told from All Nepali's `ने`.

Not in this change:

- Mac, Windows, Linux and the website.
- Suggestions or corrections while typing in Traditional.
- The app's own typing pad, setup guide and analytics, which use Roman typing.
- The engine. No conversion rule changes.

## Capabilities

### New Capabilities

- `phone-typing-modes`: the four typing modes on the phone keyboards, how they are switched and kept, and what Traditional types.

### Modified Capabilities

- `digit-keys`: how the Nepali digits switch looks in Traditional, and which digit keys offer the other script there.
- `full-stop`: the two marks are not offered as choices in Traditional.
- `android-keyboard-top-bar`: the mode chip has a fourth label.
- `ios-voice-typing`: the Nepali digits flag follows Traditional as a mode, not as a layout inside All Nepali.
- `android-voice-typing`: the Nepali digits flag is also passed in Traditional.

## Impact

- iPhone: `KeyboardViewController.swift`, `SettingsPanel.swift`, `NepaliKeyLayout.swift`, and the simulator and voice host checks.
- Android: `NepTypeInputMethodService.kt`, `KeyboardView.kt`, `SettingsPanel.kt`, `HeldKeys.kt`, a new `NepaliKeyLayout.kt`, the packaged layout license, and unit tests.
- `THIRD_PARTY_NOTICES.md`: the layout credit also covers Android.
- Saved choices: the iPhone key `neptype.keyboard.nepaliLayout` is no longer read. It was never in an App Store version, only in TestFlight builds.
