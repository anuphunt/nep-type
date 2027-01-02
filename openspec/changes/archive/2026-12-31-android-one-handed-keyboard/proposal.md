## Why

Typing with one thumb is hard on a wide phone. The iPhone keyboard got a one-handed mode ([issue 421](https://github.com/anuphunt/nep-type/issues/421)); the Android keyboard has none. Many Android users come from Gboard, so NepType should put the keys and buttons where Gboard's one-handed mode has them.

## What Changes

- The keyboard's settings (the gear) get **One-handed keyboard** with Left, Off and Right, the same name and choices as on iPhone. Off is the default and the choice is remembered.
- With a side on, the top bar and the keys shrink together and sit against that side, at the size Gboard uses on the same screen.
- Two round buttons stand in the empty strip where Gboard has them: full width at the top and switch side in the middle. The place of Gboard's third button, for resizing, stays empty.

### Decisions

- **Two sizes, as on Gboard.** Gboard picks its one-handed size by the height of the screen. Below about 795 dp the keys are about 85% of the screen's width and the bottom row stays where it is. On taller screens, which most current phones have, the keys are about 79% of the width and stand higher, with the top of the keyboard where it is at full width and an empty space below. The maintainer chose to follow Gboard on both.
- **On its side the phone uses full width**, as Gboard does. The setting is dimmed there and shows the saved choice.
- **Tablets and opened foldables** (600 dp or wider at the narrowest) use full width and do not show the setting. Gboard has no one-handed mode on an 800 dp wide tablet. A folding phone keeps the choice for its outer screen.
- **Narrow phones** get the mode, as on Gboard. Below about 350 dp the keys are up to half a dp narrower each than Gboard's, so that the round buttons keep a 44 dp wide touch area that covers no key.
- **Emoji, all suggestions, voice and the number keypad shrink with the keys**, and the round buttons stay beside them. Gboard's emoji page does this too. For voice it keeps Cancel and Done near the thumb.
- **The settings and Add word pages stay full width** and cover the round buttons.
- A tap within 8 dp of the keys, on the side of the empty strip, still types the nearest key. The rest of the strip, and the empty space below the keyboard's own bottom margin, do nothing.

### Not in this change

- Resizing, a floating keyboard, a keyboard height setting, and any iPhone change.

## Capabilities

### New Capabilities

- `android-one-handed-keyboard`: the setting, the size and place of the keys and bar, the two round buttons, the pages, and where the mode applies.

### Modified Capabilities

None. Typing, edge taps, swipe typing and the top bar work from the places of the keys and bar, whatever they are.

## Impact

- `platforms/android/app`: `KeyLayout.kt`, `KeyboardView.kt`, `SettingsPanel.kt`, `Icons.kt`, `NepTypeInputMethodService.kt`, `KeyboardSettings.kt`, a small `OneHanded.kt`, and their unit tests.
- No engine, dictionary, network or privacy change. The choice is one value in the keyboard's own settings.
