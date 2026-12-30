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

## Decisions

### 1. Local preference, on by default, iOS wording and polarity

Add next to the other keys:

```swift
static let showLowercaseKeysKey = "neptype.keyboard.showLowercaseKeys"
static var savedShowLowercaseKeys: Bool {
    (UserDefaults.standard.object(forKey: showLowercaseKeysKey) as? Bool) ?? true
}
```

Mirror it in a view property (`showLowercaseKeys`) loaded in `viewDidLoad` and updated
by the settings callback, as the other keyboard display choices are. Persist with
`UserDefaults.standard.set(on, forKey: Self.showLowercaseKeysKey)`.

Toggling the switch stores the value, updates the property, sets `shownUppercase = nil`
and calls `updateKeyboard()`. Resetting `shownUppercase` is required because the real
`uppercase` may be unchanged while the desired drawn case changes (for example turning
it off while Shift happens to be on).

**Why on:** it matches iOS's default and polarity: on shows lower-case keys when Shift
is off, off always shows capitals. Existing installs with no stored key keep today's
behavior, so default on is also no visual change. No attempt is made to read iOS's own
setting because no public API exists; the switch mirrors its wording and behavior only
and does not claim to stay linked.

**Alternative considered:** label it "Capital letters on keys" off by default, matching
the issue's first proposal. That naming and default are still open for maintainer
confirmation; the rest of the design works with either label.

### 2. Drawn case and typed case are separate

In `updateCase()`:

```swift
let upper = uppercase                    // real capital state for Shift and typing
let displayUpper = upper || !showLowercaseKeys
// Shift glyph/value from upper, as today (+ active fill, below)
// then compare/re-title/font/lift from displayUpper, as today
```

When `typesDirectly` is true, keys still skip recasing. `letterSize`/`letterLift` are
driven by `displayUpper`, so always-capitals keys use the 22pt capital glyph and lift 1;
uppercase Devanagari/Roman glyphs never get lowercase 25pt sizing.

Cache the real capital state that `updateCase()` just resolved on the view (for
example `typingUppercase`) and read that cache in `typeKey(_:)`: for a `.character`
key on the Roman letter page, derive the character from the button's canonical
lowercase `letter` and the cached capital state (`A` when capital, `a` otherwise), so
typing always matches what Shift shows; fall back to `sender.currentTitle` for digits,
punctuation and other pages. This keeps `A` drawn
while Shift is off typing `a`, and keys the engine already treats as capitals still type
`A`. Swipe geometry already uses `NativeKeyButton.letter` (lowercased), so it is
unaffected.

**Why:** today the title is both label and typed input; decoupling them is the whole
feature. Changing only `typeKey` for letter keys leaves held alternates, direct text and
symbols alone.

### 3. Shift state stays driven by `upper`, with a fill when lowercase keys is off

Keep the existing SF Symbol mapping (`shift` / `shift.fill` / `capslock.fill`) and
`accessibilityValue` (`Off` / `On` / `Caps lock`, or `Alternate letters locked` in
Traditional) derived from `upper` and `shift`. Add a named `KeyboardColors.shiftActive`
colour — light `UIColor` rgb `#AFC4F5`, dark rgb `#5A678A` — distinct from both
`KeyboardColors.key` and the Shift key's resting fill in both appearances. On every
`updateCase()` call, outside the symbol/glyph guard, set the Shift key's resting fill to
`KeyboardColors.shiftActive` when `!typesDirectly && !showLowercaseKeys && upper`, and
otherwise to `KeyboardColors.key`; excluding `typesDirectly` leaves Traditional mode's
alternate-letter Shift key on the resting fill, and setting it every call restores the
resting fill when the switch is turned on or the capital state changes even though the
glyph did not.
`NativeKeyButton` already restores `restingFill` on touch-up through its `isHighlighted`
handling.

**Why:** with letters permanently capital, the Shift glyph and fill are the only signal
that the next letter is a capital (and in Nepali + EN capitals produce different
Devanagari letters). Filled vs outline alone is Apple's pattern, but a fill makes state
readable at a glance and satisfies the issue's "Shift key alone makes it clear" bar.
Use existing palette rather than a new accent so light/dark continue to work.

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
  fill and value `On`; tap a capital, assert typed capital (`A`/`ट` etc.) and Shift
  returns to off; double-tap for `Caps lock` and assert value and fill persist across a
  letter; turn on.
- **Auto-capitalization:** with `testAutoCapitalization = .sentences`, assert keys stay
  capital and Shift shows the active state at a sentence start, then off after typing;
  typed word capitalizes as before.
- **English and literal:** repeat one off-state display/typing check in English mode and
  a literal field.
- **Toggle after typing:** type a word, open settings, toggle the switch, close, assert
  the existing text stays unchanged and the next letter follows the real capital state.
- **Persistence:** reload `KeyboardViewController`, assert the switch and capital labels
  persist.
- **On again:** toggle on and assert labels follow `uppercase` and no Shift fill
  highlight remains.
- **Traditional and symbols:** turn off, switch to the Traditional typing mode, assert
  Devanagari labels, Shift alternate layer and resting Shift fill unchanged; open symbols
  and assert unchanged.
- **Narrow width and appearance:** open settings at 320pt and assert the row fits; render
  light and dark off-state Shift fill screenshots for review.

Run `platforms/ios/Tests/SimulatorHost/run.sh` on a simulator plus the core tests
(`platforms/ios/Tests/run-core.sh` if touched) and do a real-device check in light and
dark appearance and with VoiceOver.

## Risks / Trade-offs

- **Typing still uses the title** → explicitly change `typeKey(_:)` for Roman letters and
  cover tapped uppercase-with-Shift-off in tests; do not rely on title casing.
- **`shownUppercase` hides a needed redraw** → reset it whenever the switch changes and
  test toggling while Shift is on and off.
- **Capital glyphs smaller than lowercase** → always switch size and lift with drawn case
  so capitals do not render at 25pt or sit low; verify screenshots against stock iOS.
- **Shift fill hard to see in one appearance** → name and use `KeyboardColors.shiftActive`
  (light `#AFC4F5`, dark `#5A678A`) distinct from `KeyboardColors.key` in both light and
  dark and capture both; fall back to the existing glyphs plus accessibility value if
  fill contrast is poor.
- **VoiceOver reads a capital while lowercase is typed** → acceptable, matches the drawn
  key; Shift's spoken value still tells the typing state.
- **People may expect it to follow iOS's system setting** → no public API; the local
  switch is the agreed behavior and the issue's fallback.

## Migration Plan

No data migration. New installs and existing installs with no key stored read `true`.
Removing the feature leaves an unused `UserDefaults` key, harmless. Revert is a normal
code revert.
