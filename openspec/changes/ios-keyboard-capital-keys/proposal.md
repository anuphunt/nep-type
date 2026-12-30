# Proposal

## Why

iOS has an Accessibility setting, **Show Lowercase Keys** (Settings → Accessibility →
Keyboards & Typing), on by default. When people turn it off, the stock keyboard always
draws capital letters on the keys (`Q W E R T Y`) whatever Shift is doing. iOS gives
third-party keyboards no public API to read that setting, so NepType's keys still switch
between small and capital letters with Shift and look different for those people. A
user asked for this on X (issue #316, iPhone Pro Max, NepType 0.1.5).

This is a display choice only. It is not caps lock (#262, already done): the letters
drawn on the keys change, while what a tap types stays the same. In Nepali + EN and All
Nepali Roman, capitals type `ट ठ ड ढ ण` (#95), so with lowercase keys off Shift must
still make it clear whether the next letter will be a capital.

## What changes

- Add a **Show Lowercase Keys** switch to Keyboard settings, on by default, using the
  same wording and polarity as iOS, saved with the keyboard's other settings and applied
  at once.
- While it is off, letter keys on the Roman letter pages draw capitals all the time in
  every typing mode and field, at capital size and lift, regardless of Shift or the
  host's automatic capitalization. Key preview and the key's spoken label match the
  drawn capital.
- Typing is unchanged: with lowercase keys off and Shift off, tapping a key drawn as `A`
  types `a`; with Shift on, caps lock, or automatic capitalization it types `A`, exactly
  as with lowercase keys on.
- Shift keeps showing the real capital state on its own. When lowercase keys is off, the
  Shift key uses the existing outline, filled and caps-lock glyphs plus a highlighted
  key fill whenever the next letter will be a capital, and keeps its spoken state.
- The Traditional typing mode (whose Shift shows a second set of letters, not
  capitals), symbols, digits and all non-iOS keyboards are unchanged.

### Visible changes

- Keyboard settings gains one row, **Show Lowercase Keys**, placed with the key
  appearance rows (after Haptics/Key preview on iPhone and Swipe typing on iPad, before
  Space before ।). On is the default and looks exactly as today.
- With the switch off, keys stay `Q W E R T Y` while Shift is off, on, locked or set
  automatically by the host. The Shift key itself changes glyph and fill to show whether
  the next letter is a capital.

Out of scope: reading iOS's own Show Lowercase Keys setting (including private APIs),
changing caps lock, changing Shift's Thai/Devanagari behavior, key layout or geometry,
typed output, engine behavior, and Android/desktop keyboards.

## Capabilities

### New Capabilities

- `ios-keyboard-capital-keys`: the Keyboard settings switch, the way letter keys draw
  capitals without changing typing, and how Shift shows the real capital state beside
  it.

### Modified Capabilities

None.

## Impact

- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`: preference, key label
  casing, letter typing source, Shift state fill.
- `platforms/ios/NepTypeKeyboard/SettingsPanel.swift`: new switch row.
- `platforms/ios/Tests/SimulatorHost/main.swift`: checks for the switch, display, typing,
  Shift state, persistence and Traditional layout.
- No engine, data format, network, analytics, permission, privacy or other-platform
  change. One local `UserDefaults` key is added.
