## Why

Typing with one thumb is hard on a wide iPhone. Apple's keyboards can move their keys to one side, but NepType stays full width, so the keys also change place on every switch between English and NepType ([issue 421](https://github.com/anuphunt/nep-type/issues/421)). iOS does not tell other keyboards which side is chosen, so NepType needs its own setting.

## What Changes

- The keyboard's settings (the gear) get **One-handed keyboard** with three choices: Left, Off and Right. Off is the default.
- With Left or Right, the key rows become 320 points wide and sit against that side of the screen. That is the size of Apple's one-handed keyboard, which is the same on every iPhone. The keys also take Apple's margins there, so each key is as wide as Apple's and in the same place.
- An arrow in the empty space beside the keys goes back to full width.
- The choice is remembered, and applies in every typing mode and every field.

### Decisions

- **The suggestion bar stays full width**, as on Apple's keyboard. Suggestions keep their room, and the gear, microphone, Undo and Redo stay where they are.
- **Emoji, voice and settings pages stay full width.** Apple's emoji page moves to the side too; NepType's stays wide so that it shows as many emoji as before. Only the voice page's Cancel and Done move with the keys, to stay near the thumb. The full list of suggestions takes the place of the keys, so it is as wide as they are.
- **Not in the wide layout**, which the keyboard uses when the phone is on its side or a folding iPhone is opened. There it is full width and the setting is dimmed. The choice is kept and applies again when the phone is upright or closed.
- **Not on iPad**, which has its own floating keyboard. The setting is not shown there.
- **Not on screens under 375 points wide**, which today means an iPhone with Display Zoom. Its keys are already 320 points wide. The setting is not shown there.
- A tap just past the keys, within 8 points, still types the nearest key. In full width the edge of the phone stops the thumb there; one-handed, nothing does.

### Not in this change

- Android, a keyboard height setting, and following Apple's own one-handed setting, which iOS does not share.
- Buttons in the menu that opens from the globe. iOS draws that menu.

## Capabilities

### New Capabilities

- `ios-one-handed-keyboard`: the setting, where the keys go, the arrow, and where it applies.

### Modified Capabilities

None. Typing, edge taps and swipe typing work from the places of the keys, whatever they are.

## Impact

- `platforms/ios/NepTypeKeyboard`: `KeyboardViewController.swift`, `SettingsPanel.swift` and a small `OneHanded.swift`.
- `platforms/ios/Tests`: the core tests and the simulator host.
- No engine, dictionary, network or privacy change. The choice is one value in the keyboard's own settings.
