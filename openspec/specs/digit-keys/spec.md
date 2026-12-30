# digit-keys Specification

## Purpose
How the digit keys on the iPhone and Android keyboards type 0–9 and ०–९ in each typing mode, and where the Nepali digits switch applies.

## Requirements
### Requirement: A held digit key offers the other script
In Nepali + EN and All Nepali, and on Android also in Traditional, outside literal fields, holding a digit key SHALL offer the same digit in the other script from the one the key shows: ०–९ when it shows 0–9, and 0–9 when it shows ०–९. Lifting the finger without sliding SHALL type the offered digit. This applies to the digit keys on the symbols page on iPhone, and to the digit keys on the symbols page and the number row on Android. On iPhone the digit keys of the Traditional number page SHALL offer nothing when held; there 0–9 come from holding the top letter row. A plain tap SHALL type what it typed before this change.

#### Scenario: Nepali digit in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person holds `3` and lifts
- **THEN** `३` is typed

#### Scenario: Plain tap in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person taps `3`
- **THEN** `3` is typed

#### Scenario: English digit in All Nepali
- **WHEN** the mode is All Nepali with Nepali digits on, the key shows `३`, and the person holds it and lifts
- **THEN** `3` is typed

#### Scenario: All Nepali with Nepali digits off
- **WHEN** the mode is All Nepali with Nepali digits off and the person holds `3` and lifts
- **THEN** `३` is typed

#### Scenario: Android number row
- **WHEN** the Android number row is on, the mode is Nepali + EN, and the person holds `5` in that row and lifts
- **THEN** `५` is typed

#### Scenario: Traditional on Android
- **WHEN** the mode is Traditional on Android, and the person holds `३` on the symbols page or in the number row and lifts
- **THEN** `3` is typed

#### Scenario: Traditional on iPhone
- **WHEN** the mode is Traditional on iPhone and the person holds `३` on the number page and lifts
- **THEN** no other digit is offered and `३` is typed

### Requirement: A digit key shows its held digit in the corner
A digit key that offers the other-script digit when held SHALL show that digit small in its top corner. A digit key that offers none SHALL show no such digit.

#### Scenario: Nepali + EN
- **WHEN** the mode is Nepali + EN and the digit keys show
- **THEN** the `3` key shows a small `३` in its corner

#### Scenario: All Nepali
- **WHEN** the mode is All Nepali with Nepali digits on
- **THEN** the `३` key shows a small `3` in its corner

#### Scenario: English mode and literal fields
- **WHEN** the mode is English, or the field is a password, number, phone, email or URL field
- **THEN** the digit keys show no small digit

#### Scenario: Traditional on Android
- **WHEN** the mode is Traditional on Android
- **THEN** the `३` key on the symbols page and in the number row shows a small `3` in its corner

### Requirement: A held top-row letter offers both digits on Android
On Android, in Nepali + EN and All Nepali outside literal fields, with the number row off, holding a letter q to p SHALL offer the digit it typed before this change and, next to it, the same digit in the other script. The digit it typed before this change SHALL be the choice under the finger on every one of these keys, including those at the right edge, and lifting without sliding SHALL type it.

#### Scenario: Lift without sliding
- **WHEN** the mode is Nepali + EN and the person holds `e` and lifts
- **THEN** `3` is typed

#### Scenario: Right edge
- **WHEN** the mode is Nepali + EN and the person holds `p` and lifts
- **THEN** `0` is typed

#### Scenario: Slide to the Nepali digit
- **WHEN** the mode is Nepali + EN and the person holds `e` and slides to `३`
- **THEN** `३` is typed

#### Scenario: All Nepali
- **WHEN** the mode is All Nepali with Nepali digits on and the person holds `e`
- **THEN** `३` is under the finger and `3` is next to it

### Requirement: The chosen digit is written as chosen
A digit chosen from a held key in the other script SHALL be written exactly as chosen. A word still being typed SHALL first be written as its current choice, with no space added, and the digit SHALL follow it. The choice SHALL NOT change what later taps type and SHALL NOT be saved.

#### Scenario: After typed digits
- **WHEN** the mode is Nepali + EN, the person taps `2` and `0`, then holds `8` and lifts
- **THEN** the text is `20८`

#### Scenario: After a word being typed
- **WHEN** the mode is Nepali + EN, the person types `ghar`, then holds `2` and lifts
- **THEN** the text is `घर२`

#### Scenario: The next tap is unchanged
- **WHEN** the mode is Nepali + EN, the person holds `2` and lifts, then taps `0`
- **THEN** the text is `२0`

#### Scenario: English digit stays English in All Nepali
- **WHEN** the mode is All Nepali with Nepali digits on, the person holds `३` and lifts, then types a space
- **THEN** the text is `3` and a space

### Requirement: English mode and literal fields keep 0–9
In English mode, and in password, number, phone, email and URL fields in every mode, a held digit key or top-row letter SHALL NOT offer a Nepali digit, and digit keys SHALL type 0–9.

#### Scenario: English mode
- **WHEN** the mode is English and the person holds `3` on the symbols page
- **THEN** no Nepali digit is offered and `3` is typed when the finger lifts

#### Scenario: Literal field
- **WHEN** the field is a password, number, phone, email or URL field and the person holds `3`
- **THEN** no Nepali digit is offered and `3` is typed when the finger lifts

### Requirement: The Nepali digits switch is inactive outside All Nepali
On iPhone and Android, when the typing mode is English or Nepali + EN, the Nepali digits switch in the keyboard settings SHALL be shown off, dimmed and not changeable. In Traditional, which always types ०–९, it SHALL be shown on, dimmed and not changeable. In all three the saved choice SHALL stay as it is. It SHALL show no line of explanation: the corner of each digit key already shows what a hold gives. In All Nepali the switch SHALL show the saved choice, or on when none is saved, and SHALL be changeable.

#### Scenario: Nepali + EN
- **WHEN** the settings open in Nepali + EN with Nepali digits saved on
- **THEN** the switch is off, dimmed and cannot be flipped, and the saved choice is still on

#### Scenario: English
- **WHEN** the settings open in English
- **THEN** the switch is off, dimmed and cannot be flipped

#### Scenario: All Nepali
- **WHEN** the settings open in All Nepali with Nepali digits saved off
- **THEN** the switch is off and can be flipped

#### Scenario: Traditional
- **WHEN** the settings open in Traditional with Nepali digits saved off
- **THEN** the switch is on, dimmed and cannot be flipped, and the saved choice is still off

### Requirement: VoiceOver reaches the other digit on iPhone
On iPhone, a digit key that offers the other-script digit SHALL expose it as an accessibility action named by that digit, and the action SHALL type it as a held choice does.

#### Scenario: Action on a digit key
- **WHEN** the mode is Nepali + EN and VoiceOver runs the `३` action on the `3` key
- **THEN** `३` is typed

