## Why

The microphone key on the iPhone keyboard is in the bottom row, beside Space, so it is hit by mistake while typing. The maintainer first asked for the place of iOS's own microphone below the keyboard. That strip belongs to iOS and a keyboard cannot draw there, so they chose the right end of the bar above the keys, as in NepType for Android.

## What Changes

- The microphone key moves from the bottom row to the right end of the bar above the keys, right of the gear, on iPhone and iPad. It stays there while suggestions come and go.
- The bottom row is the same with and without voice typing. Space gets back the width the microphone took.
- While listening, the microphone stays in its corner in its active color, and Cancel and Done stand over the bottom row.
- Suggestions share a bar that is 44 points narrower. The emoji beside three suggestions is left out when it would leave less than 56 points for each word, as on Android. In Nepali + EN this is so on iPhones 320, 375, 390 and 393 points wide, and the emoji stays from about 395 points. With one or two suggestions it still shows, and it is always on the emoji page.
- The typing mode's name moves left only when it would reach the gear.
- While the microphone is shown, close on the keyboard's settings, "Wrong word?" and add-word pages stands directly left of its place, so a second tap on close does not start voice typing.
- The picture on the voice practice page of the app shows the top of the keyboard in place of its bottom row.
- When the key is offered, what it does and its label do not change. Undo and redo of typed words are a separate change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `ios-voice-typing`: where the microphone key is, what the bar leaves out beside it, the exception this makes to "typing is unchanged without voice", where the listening state puts its buttons, and the picture on the success page.

## Impact

- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`, `VoicePanel.swift`, `KeyboardPage.swift` and `SettingsPanel.swift`
- `platforms/ios/NepTypeMobile/VoicePracticePage.swift`
- `platforms/ios/Tests/VoiceHost/ScreenChecks.swift`
- No change to the engine, to stored settings or to analytics.
