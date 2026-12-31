# Design

## Context

- All iOS key casing goes through `updateCase()` in
  `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift` (around lines 1590–1610).
  It reads the real `uppercase` property, sets the Shift glyph and
  `accessibilityValue` from it, then re-titles every Roman letter key and updates
  `letterSize(uppercase:)` (22pt capital / 25pt lowercase), `letterLift(uppercase:)`
  (1 / 2) and the button's accessibility label. `shownUppercase` stops redundant redraws.
- `uppercase` (lines 932–950) resolves `shift` (`.automatic`, `.on`, `.off`, `.locked`)
  plus host autocapitalization. It is only consulted for Roman letter keys; in the
  Traditional typing mode, Shift selects the `.shifted` Devanagari layer instead.
- `typeKey(_:)` (line 3268) currently types `sender.currentTitle` for Roman letter keys.
  So the title is both the drawn label and the source of typed case today; changing the
  drawn title alone would also change typed output.
- Settings use `static let <name>Key = "neptype.keyboard.<name>"` plus a `static var
  saved<Name>` default in `KeyboardViewController.swift` (around lines 296–318), passed
  into `SettingsPanel.init` from `showSettings()`, with a callback that saves and calls
  `updateKeyboard()`. Rows use `toggleRow(_:isOn:identifier:)` in `SettingsPanel.swift`.
- `SettingsPanel` is shared by iPhone and iPad; Haptics and Key preview rows are
  phone-only because those features are phone-only. The panel scrolls, so a new row does
  not affect key layout.
- Reference: iOS gives third-party keyboards no public API for the system Show Lowercase
  Keys setting, so the switch is local. Jyutping's iOS keyboard uses the same wording
  with its own toggle.
- A screen recording of Apple's keyboard with its setting off shows the keys and the
  enlarged key preview staying in capitals while typed text follows Shift, including at
  the start of a sentence.
- `showSettings()` returns early while a word is being composed, so the switch can only
  change between words.

## Decisions

### 1. Local preference, on by default, iOS wording and polarity

Add next to the other keys:

```swift
static let showLowercaseKeysKey = "neptype.keyboard.showLowercaseKeys"
static var savedShowLowercaseKeys: Bool {
    (UserDefaults.standard.object(forKey: showLowercaseKeysKey) as? Bool) ?? true
}
```

Mirror it in a controller property (`showLowercaseKeys`) initialized from the saved value,
as `mode` is, and updated by the settings callback. Persist with
`UserDefaults.standard.set(on, forKey: Self.showLowercaseKeysKey)`. Also set it from
`Self.savedShowLowercaseKeys` in `viewWillAppear`, before its existing `updateKeyboard()`,
as `savedPurnabiramSpace` is: the switch may have been changed in another app's copy of
the keyboard.

Toggling the switch stores the value, updates the property and calls `updateKeyboard()`.
`shownUppercase` holds the drawn case (Decision 2), so a change that alters the drawn
letters is redrawn and one that does not (turning it off while Shift is on) is skipped.

**Why on:** it matches iOS's default and polarity: on shows lower-case keys when Shift
is off, off always shows capitals. Existing installs with no stored key keep today's
behavior, so default on is also no visual change. No attempt is made to read iOS's own
setting because no public API exists; the switch mirrors its wording and behavior only
and does not claim to stay linked.

**Decided by the maintainer (2026-12-30):** the setting is called **Show Lowercase Keys**
and is on by default. The issue had proposed "Capital letters on keys", off by default;
that would behave the same with the opposite polarity, and was not chosen.

### 2. Drawn case and typed case are separate

`updateCase()` keeps two values: `typesUppercase`, the real capital state the Shift key
shows, and `shownUppercase`, the case drawn on the keys:

```swift
let upper = uppercase // real capital state
// Shift glyph and value from upper, as today; Shift fill (Decision 3)
guard !typesDirectly else { return }
typesUppercase = upper
let drawn = upper || !showLowercaseKeys
guard shownUppercase != drawn else { return }
shownUppercase = drawn
// titles, font, lift and labels from drawn, as today
```

`letterSize`/`letterLift` follow the drawn case, so always-capital keys use the 22pt
capital size and lift 1.

In `typeKey(_:)`, a Roman letter key (`directText == nil` and `NativeKeyButton.letter`
is set) types that letter in the cached `typesUppercase` case. Everything else keeps
typing `directText` or `currentTitle`. The cached value is used rather than reading
`uppercase` again, because the host's text can change between the last redraw and the
tap: typing must always match what Shift shows, as it does today through the title.
Swipe typing keeps its own case rule and its keys come from `NativeKeyButton.letter`,
which is always lowercase, so it is unaffected.

The enlarged key preview (`KeyPopup`) copies the key's title, so with the setting off it
shows a capital, as in Apple's keyboard. It needs no change.

**Why:** today the title is both label and typed input; decoupling them is the whole
feature. Changing only `typeKey` for letter keys leaves held alternates, direct text and
symbols alone.

### 3. Shift state stays driven by `upper`, with a fill when lowercase keys is off

Keep the existing SF Symbol mapping (`shift` / `shift.fill` / `capslock.fill`) and
`accessibilityValue` (`Off` / `On` / `Caps lock`, or `Alternate letters locked` in
Traditional) derived from `upper` and `shift`. Also set the Shift key's `restingFill`:

- `KeyboardColors.activeShift` when `upper && !showLowercaseKeys && !typesDirectly`;
- `KeyboardColors.key` otherwise.

This runs outside the `accessibilityIdentifier != symbol` guard, because the switch can
change while the glyph stays the same. Excluding `typesDirectly` keeps the Traditional
Shift key as it is. `NativeKeyButton` already restores `restingFill` on touch-up, so the
pressed state and its timing are not touched.

`KeyboardColors.activeShift` is a new neutral grey: `white: 0.56` in light mode and
`white: 0.53` in dark mode. Each has at least 3:1 contrast with the resting key colour
(white, and `white: 59/255`) and with the Shift glyph drawn on it (black, and white).
`KeyboardColors.pressed` is not used: at `white: 0.9` it is barely visible on a white key.

**Why:** with letters permanently capital, the Shift key is the only signal that the next
letter is a capital, and in the Nepali modes capitals type different letters
(`ट ठ ड ढ ण`). The fill makes the state readable at a glance; the glyph still tells Shift
from caps lock.

### 4. Settings row wording, placement and identifier

`SettingsPanel` gains `showLowercaseKeys: Bool = true`, `onShowLowercaseKeys: (Bool) ->
Void`, and a `showLowercaseKeysRow` using `toggleRow("Show Lowercase Keys",
isOn: showLowercaseKeys, identifier: "keyboard-show-lowercase-keys")`. It is added after
the phone-only Haptics/Key preview block and before the "Space before ।" row, so on
iPhone it sits with Key preview and on iPad after Swipe typing; it is present on both.
`showSettings()` passes `Self.savedShowLowercaseKeys` and wires
`panel.onShowLowercaseKeys` as in Decision 1.

**Why:** it is a key-appearance setting like Key preview, and it applies to all Roman
modes, so it is not grouped with phone-only rows. "Show Lowercase Keys" matches iOS's
setting name for people who know it from Settings → Accessibility → Keyboards & Typing,
and fits the narrowest settings width.

### 5. Accessibility matches the drawn key, Shift keeps real state

The letter key's accessibility label continues to be set to the drawn title, so with
the switch off it reads the uppercase letter. The Shift key's label, hint and
accessibility value remain as today, with the value reflecting the real capital state.
The Traditional layout's Shift value (`On`/`Alternate letters locked`) is untouched.

## Behaviour test matrix

Extend `platforms/ios/Tests/SimulatorHost/main.swift` near the Shift/settings checks:

- **Default on:** existing shift/caps checks still pass; `keyboard-show-lowercase-keys`
  switch exists and is on; keys show lowercase; switching it on/off does not change the
  existing `shift_off`/`shift_types_one_capital`/`double_tap_caps_lock` results.
- **Off, Shift off:** turn the switch off, close settings, assert `find("A")`,
  `find("Q")`, capital glyph font/lift, accessibility labels, and that Shift value is
  `Off`, glyph is `shift` and fill is the resting key fill. Tap `A`, assert typed `a`
  (and the Nepali conversion equals the same tap with lowercase keys on).
- **Off, Shift states:** tap Shift and assert keys stay capital, `shift.fill`, active
  fill and value `On`; tap a capital, assert the typed capital (`A`, and `ण` for `N` inside a word) and Shift
  returns to off; double-tap for `Caps lock` and assert value and fill persist across a
  letter; turn on.
- **Auto-capitalization:** with `testAutoCapitalization = .sentences`, assert keys stay
  capital and Shift shows the active state at a sentence start, then off after typing;
  typed word capitalizes as before.
- **English and literal:** repeat one off-state display/typing check in English mode and
  a literal field.
- **Toggle after text is typed:** type a word and Space, open settings, toggle the switch,
  close, assert the text is unchanged and the next letter follows the real capital state.
- **Typing matches Shift:** change the host's capitalization without a redraw so
  `uppercase` would differ, tap a letter, assert the typed case is the one Shift was showing.
- **Key preview:** press a letter with the switch off, assert the preview shows the capital.
- **Persistence:** reload `KeyboardViewController`, assert the switch and capital labels
  persist.
- **Changed in another copy:** with the controller alive, the switch on and Shift off,
  store `false` and call `viewWillAppear(false)`; assert capital labels, the active fill
  once Shift is on, and that the settings switch is off.
- **On again:** toggle on and assert labels follow `uppercase` and no Shift fill
  highlight remains.
- **Traditional and symbols:** turn off, switch to the Traditional typing mode, assert
  Devanagari labels, Shift alternate layer and Shift fill unchanged; open symbols and
  assert unchanged.
- **Narrow width and appearance:** open settings at 320pt and assert the row fits; render
  light and dark off-state Shift fill screenshots for review.

Run `platforms/ios/Tests/SimulatorHost/run.sh` on a simulator plus the core tests
(`platforms/ios/Tests/run-core.sh` if touched) and do a real-device check in light and
dark appearance and with VoiceOver.

## Risks / Trade-offs

- **Typing still uses the title** → explicitly change `typeKey(_:)` for Roman letters and
  cover tapped uppercase-with-Shift-off in tests; do not rely on title casing.
- **`shownUppercase` hides a needed redraw** → it holds the drawn case, not the typed one;
  test toggling while Shift is on and off.
- **Capital glyphs smaller than lowercase** → always switch size and lift with drawn case
  so capitals do not render at 25pt or sit low; verify screenshots against stock iOS.
- **Shift fill hard to see in one appearance** → test the 3:1 contrast in light and dark
  and capture both.
- **VoiceOver reads a capital while lowercase is typed** → acceptable, matches the drawn
  key; Shift's spoken value still tells the typing state.
- **People may expect it to follow iOS's system setting** → no public API; the local
  switch is the agreed behavior and the issue's fallback.

## Migration Plan

No data migration. New installs and existing installs with no key stored read `true`.
Removing the feature leaves an unused `UserDefaults` key, harmless. Revert is a normal
code revert.
