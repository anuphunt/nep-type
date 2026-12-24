## Context

The digit keys send their 0–9 to the engine with a `localizeDigit` flag. The engine shows ०–९ only in All Nepali (`Session::append_key`, `digit_keys`, `render_with_spellings` all check the mode), and the flag covers every digit of the word being typed, not one digit.

Both phone keyboards already have held-key choices:

- Android: `KeyboardView` asks `heldMenu(key)` after a hold and reports `onHeldChoice`. Menus exist for letters (the digit on q to p, accents in English), the full stop and the comma. Digit keys have none, and no key on the symbols page except the full stop and comma has one. A menu with one choice types it when the finger lifts.
- iPhone: `KeyGridView` shows `DirectAlternatePopup` for any key with `directAlternates`, after 0.4 s. Only the Traditional layout fills them in. The first choice is selected, so lifting types it.

Settings: Android's switch is already unchecked, disabled and at 40% opacity outside All Nepali. iPhone's shows the saved choice and can be flipped in every mode.

## Goals / Non-Goals

**Goals:** type ०–९ in Nepali + EN without leaving the mode; keep a plain tap as it is; make the switch honest about where it applies.

**Non-Goals:** a new setting; engine changes; changing which digits a tap types anywhere.

## Decisions

### Hold for the other script, not a second meaning for the switch

The issue offers two designs. This change takes the first: hold a digit key for its other-script digit.

- It needs no setting. Letting the switch apply to Nepali + EN means either one switch with a different default per mode, or two switches. Both are harder to explain than "hold the key".
- Most Nepali + EN chat uses 0–9 with an occasional Nepali number. A switch moves every number; a hold picks one digit without changing what the next tap does.
- Both keyboards already teach holding a key, and both have the popup code. No new control is drawn.
- The engine stays as it is. Its rule that Nepali + EN keeps 0–9 is checked by `scripts/verify-accuracy.sh` and shared with Mac, Windows, Linux and the website.

Cost: a long Nepali number in Nepali + EN is one hold per digit. For that, All Nepali is still the better mode, and the settings line says so.

### The chosen digit is written as text, after the word being typed

The engine cannot hold a word with digits in both scripts, so a held choice does not join the word being typed. The keyboard finishes that word as it stands (its current choice, no space added) and inserts the chosen digit after it, the same path a held punctuation mark takes on Android (`typeMark`) and `commitAccepted(adding:)` on iPhone.

A pending English correction is not applied by a held digit: the word is written as the engine has it, as when Auto-correct English is off. A correction applied there could not be undone with Backspace.

Consequences, all intended:

- `20` typed, then `८` held: `20८`.
- `२` held, then `0` tapped: `२0`. The tap follows the key's label, as before.
- In All Nepali a held `3` stays `3`; the engine never sees it as a key to localize.

The choice goes through the key only when it equals what a tap would type (Android's q-to-p digit), so that path is unchanged.

### Which keys, and when

The other-script digit is offered when all of these hold: the typing mode is Nepali + EN or All Nepali, the field is not a literal field (`literalField`: password, number, phone, email, URL and the app's own Roman box), and the key is

- iPhone: a digit key on the symbols page of the Roman layout;
- Android: a digit key on the symbols page or the number row, or a letter q to p while the number row is off.

"Other script" is relative to what the key shows now. In All Nepali the keys show 0–9 inside a Roman word or inline code; there the hold offers ०–९.

English mode offers nothing new: it types English.

### Android menu shape

- Digit key: one choice, the other-script digit. Lifting types it, like holding q for 1 today.
- Letter q to p in a Nepali mode: the digit it types today under the finger, and the other script next to it on the side that has room. `KeyboardView.openMenu` pushes a box that does not fit back inside the keyboard, which would move a second cell under the finger on `p`. So q to t open to the right (`[today, other]`, today's first) and y to p open to the left (`[other, today]`, today's last), and the choice under the finger is always today's digit. Lifting without sliding still types it. English mode keeps its accents and adds nothing.

`HeldKeys` gets the pure functions (`digit`, and a `bothScripts` argument on `letter`), so unit tests cover the menus.

### iPhone reuses the alternates popup

Digit keys get `directAlternates` set in `updateKeyboard`, where their labels are already refreshed, and cleared when nothing is offered. A new callback path types the choice; the Traditional layout's path is not touched. VoiceOver gets the same choice as a custom action on the key, as the Traditional layout does.

### The corner shows what a hold types

A digit key that offers the other-script digit shows it small in its top right corner, and shows nothing when it offers nothing. Android sets `Key.hint`, which `KeyboardView` already draws for q to p. iPhone's key button gets a small label in the same place, set together with the held choice so the two cannot disagree. The q to p hints on Android stay as they are: one digit, the one a lift types.

### The switch outside All Nepali

Both phones: unchecked, disabled, dimmed, saved choice untouched, with a second line under the name:

- Nepali + EN: `All Nepali only. Hold a number key for ०–९.`
- English: `All Nepali only.`

In All Nepali there is no second line and the switch shows the saved choice or the default. iPhone closes the panel when the mode changes, so it sets this once when the panel opens; Android updates it in `showDigits`, which already runs on a mode change.

## Risks / Trade-offs

- A hold is hidden until someone tries it → the corner of each digit key shows the digit it gives, and the settings line names it.
- Mixed scripts in one number (`२0`) are possible → intended; the label on the key always shows what a tap types.
- iPhone's simulator host checks are built on the old switch: `settings_digits_default_on` and `settings_digits_same_in_nepali_en` expect it on in Nepali + EN, `settings_digits_usable_in_nepali_en` and `settings_digits_usable_in_english` expect it enabled, and two flows flip it from Nepali + EN and English. The helper sets `isOn` and sends `.valueChanged`, which works on a disabled switch, so those flows would keep passing while testing what a person can no longer do → the flips move into All Nepali and the checks assert the inactive state.
- Android has only plain JUnit tests, so its menus and the settings line are unit-tested and the typed text is checked by hand; the text path is the existing held-punctuation path.
