# ios-keyboard-capital-keys Specification

## Purpose

Defines the iPhone and iPad Keyboard settings switch that mirrors iOS's **Show Lowercase
Keys** wording to keep capital letters drawn on the Roman letter keys without changing
what is typed, and the Shift key state that goes with it.

## Requirements

### Requirement: Show Lowercase Keys switch

Keyboard settings SHALL offer a local **Show Lowercase Keys** switch, on by default,
with accessibility identifier `keyboard-show-lowercase-keys`. On SHALL draw letters in
lower and upper case like iOS's setting of the same name and keep today's display; off
SHALL always draw capitals. The choice SHALL apply at once and persist locally with the
keyboard's other settings across keyboard reloads. It SHALL appear in Keyboard settings
on iPhone and iPad, grouped with the key appearance rows.

#### Scenario: On by default

- **WHEN** the keyboard runs for a new or existing install with no saved choice
- **THEN** the switch is on and the keys look and behave exactly as before

#### Scenario: Turn off applies at once

- **WHEN** the person turns Show Lowercase Keys off in Keyboard settings and closes the panel
- **THEN** the letter keys are drawn as capitals without restarting the keyboard or app

#### Scenario: Choice survives reload

- **WHEN** Show Lowercase Keys is off and iOS reloads the keyboard
- **THEN** the switch is still off and the letter keys are drawn as capitals

#### Scenario: Choice changed in another app

- **WHEN** the person changes Show Lowercase Keys in one app and returns to another app whose keyboard is still alive
- **THEN** when that keyboard appears, its letter keys, Shift key fill and settings switch match the new choice

#### Scenario: Turn on restores the default display

- **WHEN** the person turns Show Lowercase Keys on
- **THEN** letter keys switch between lowercase and uppercase with the effective capital state as before

#### Scenario: Narrow phone settings fit

- **WHEN** Keyboard settings is open at the narrowest supported phone width
- **THEN** the Show Lowercase Keys row fits and is readable and usable

### Requirement: Letter keys always draw capitals when lowercase keys is off

While Show Lowercase Keys is off, every letter key on the Roman letter pages SHALL draw
its uppercase letter in every typing mode (Nepali + EN, All Nepali and English) and in
normal and literal fields, regardless of Shift or automatic capitalization. The drawn
letter SHALL use the capital glyph size and lift, and the key preview and the key's
accessibility label SHALL match the drawn uppercase letter. Show Lowercase Keys being
off SHALL NOT change the layout, key order or frames.

#### Scenario: Shift off still draws capitals

- **WHEN** Show Lowercase Keys is off and Shift is off in Nepali + EN, All Nepali or English
- **THEN** the letter keys are drawn as `Q W E R T Y …` and their accessibility labels are those capitals

#### Scenario: Key preview shows the drawn capital

- **WHEN** Show Lowercase Keys is off, Shift is off, Key preview is on and the person presses the key drawn as `A`
- **THEN** the enlarged preview shows `A` while the tap types `a`

#### Scenario: Shift and automatic capitalization do not change labels

- **WHEN** Show Lowercase Keys is off and the next letter is capital from Shift, caps lock or the host's automatic capitalization
- **THEN** the letter keys are still drawn as capitals at capital size and lift

#### Scenario: Literal field draws capitals

- **WHEN** Show Lowercase Keys is off in a password, email, URL or number field
- **THEN** the Roman letter keys are drawn as capitals as in any other field

#### Scenario: On follows the effective case

- **WHEN** Show Lowercase Keys is on
- **THEN** letter keys draw lowercase when the next letter is lower case and capitals when Shift, caps lock or automatic capitalization makes it a capital, as before

#### Scenario: Changing the switch updates the drawn letters

- **WHEN** the person changes Show Lowercase Keys while the keyboard stays alive
- **THEN** the next keyboard view shows the labels for the new choice rather than stale labels

### Requirement: Typing is unchanged by the switch

With Show Lowercase Keys on or off, tapping a letter key SHALL type the same character
ruled by the real capital state that the Shift key shows; the case drawn on the key SHALL
NOT decide what is typed. Automatic capitalization, Shift, caps lock, composition, Nepali conversion,
English autocorrect and swipe typing SHALL behave as they do with the switch on.

#### Scenario: Tapping a drawn capital while Shift is off types lowercase

- **WHEN** Show Lowercase Keys is off, Shift is off and the person taps the key drawn as `A`
- **THEN** the keyboard types `a`, producing the same Nepali, English or literal text as with lowercase keys on

#### Scenario: Tapping a drawn capital while Shift is on types uppercase

- **WHEN** Show Lowercase Keys is off, the person turns Shift on and taps the key drawn as `A`
- **THEN** the keyboard types `A` and produces the same Nepali as with lowercase keys on, including `ट ठ ड ढ ण` for a capital inside a word, then Shift resets as before

#### Scenario: Caps lock and automatic capitalization still apply

- **WHEN** Show Lowercase Keys is off and caps lock is locked, or the host asks for sentence, word or all-character capitalization
- **THEN** typed output is exactly the same as with lowercase keys on, with keys staying drawn as capitals in both cases

#### Scenario: Changing the switch after typing keeps the text

- **WHEN** the person changes Show Lowercase Keys after text is typed
- **THEN** the existing text is unchanged and the next typed character follows the real capital state

#### Scenario: English and literal fields stay unchanged

- **WHEN** Show Lowercase Keys is off and the person types in English mode or a literal field with Shift off and on
- **THEN** typed text and corrections are the same as with lowercase keys on

### Requirement: Shift glyphs and spoken state show the real capital state

The Shift key SHALL show the real capital state independently of the letters drawn on
the keys. It SHALL keep the outline `shift` glyph when Shift is off, `shift.fill` when
Shift or automatic capitalization makes the next letter capital, and `capslock.fill`
when caps lock is locked. The Shift key SHALL keep spoken values `Off`, `On` and
`Caps lock`.

#### Scenario: Off state with capitals drawn

- **WHEN** Show Lowercase Keys is off and Shift is off
- **THEN** the keys draw capitals, the Shift key shows the outline glyph and its spoken value is `Off`

#### Scenario: On state is clear from Shift alone

- **WHEN** Show Lowercase Keys is off and the person turns Shift on
- **THEN** the keys stay drawn as capitals, the Shift key shows the filled glyph and its spoken value is `On`

#### Scenario: Caps lock is distinct

- **WHEN** Show Lowercase Keys is off and the person double-taps Shift, or caps lock is already locked
- **THEN** the Shift key shows the caps lock glyph and its spoken value is `Caps lock`, and stays so across typed letters until turned off

#### Scenario: Automatic capitalization shows on Shift

- **WHEN** Show Lowercase Keys is off and the host asks for a capital at the start of a sentence or word
- **THEN** the keys stay drawn as capitals and the Shift key shows the filled glyph and value `On` until the capital is consumed

#### Scenario: Arrow states remain when lowercase keys is on

- **WHEN** Show Lowercase Keys is on
- **THEN** the Shift key keeps its existing outline, filled and caps-lock glyphs and spoken values

### Requirement: Shift key fill shows when a capital will be typed

While Show Lowercase Keys is off, the Shift key SHALL use a distinct active key fill
whenever the next letter will be a capital (Shift on, caps lock locked or automatic
capitalization), and the resting key fill when Shift is off. In both light and dark
appearance the active fill SHALL have at least 3:1 contrast with the resting key fill and
with the Shift glyph. While Show Lowercase Keys is on, the Shift key fill SHALL
stay as before.

#### Scenario: Active fill with Shift on or caps lock

- **WHEN** Show Lowercase Keys is off and Shift is on or caps lock is locked
- **THEN** the Shift key has the active fill and remains visibly different from other keys in light and dark appearance

#### Scenario: Resting fill with Shift off

- **WHEN** Show Lowercase Keys is off and Shift is off
- **THEN** the Shift key has the resting key fill

#### Scenario: No fill change when lowercase keys is on

- **WHEN** Show Lowercase Keys is on and Shift is turned on
- **THEN** the Shift key fill does not change with the new setting

### Requirement: Traditional mode and other pages are unaffected

Turning Show Lowercase Keys off SHALL NOT change the Traditional typing mode, whose Shift
shows alternate letters instead of capitals, or the symbols and digit pages. Their labels, alternates, typing and Shift behavior SHALL stay as before.

#### Scenario: Traditional mode ignores the switch

- **WHEN** Show Lowercase Keys is off and the person switches to the Traditional typing mode
- **THEN** its Devanagari key labels and Shift alternate-letter layer behave exactly as with lowercase keys on, and the Shift key keeps the resting key fill

#### Scenario: Symbols and digits ignore the switch

- **WHEN** Show Lowercase Keys is off and the person opens the symbols or more-symbols page
- **THEN** labels, digits and typing are unchanged

