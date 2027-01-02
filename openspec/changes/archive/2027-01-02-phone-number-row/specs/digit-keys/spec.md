# digit-keys Specification

## ADDED Requirements

### Requirement: Literal fields keep 0–9
In password, number, phone, email and URL fields in every mode, a held digit key or top-row letter SHALL NOT offer a Nepali digit, and digit keys SHALL type 0–9. In English a held top-row letter on Android SHALL offer its 0–9 digit and accents and no Nepali digit.

#### Scenario: Literal field
- **WHEN** the field is a password, number, phone, email or URL field and the person holds `3`
- **THEN** no Nepali digit is offered and `3` is typed when the finger lifts

#### Scenario: Top-row letter in English
- **WHEN** the mode is English on Android, the number row is off and the person holds `e`
- **THEN** `3` and the accents of `e` are offered, and no `३`

## MODIFIED Requirements

### Requirement: A held digit key offers the other script
In every typing mode, outside literal fields, holding a digit key SHALL offer the same digit in the other script from the one the key shows: ०–९ when it shows 0–9, and 0–9 when it shows ०–९. A digit key SHALL show and type 0–9 in English and Nepali + EN, and ०–९ in All Nepali and Traditional; in All Nepali it SHALL show and type 0–9 while the word being typed has Roman letters. Lifting the finger without sliding SHALL type the offered digit. This applies to the digit keys on the symbols page and the number row on iPhone and Android. A choice saved by the Nepali digits switch that earlier phone versions had SHALL be ignored.

#### Scenario: Nepali digit in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person holds `3` and lifts
- **THEN** `३` is typed

#### Scenario: Plain tap in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person taps `3`
- **THEN** `3` is typed

#### Scenario: Nepali digit in English
- **WHEN** the mode is English and the person holds `3` and lifts
- **THEN** `३` is typed

#### Scenario: English digit in All Nepali
- **WHEN** the mode is All Nepali, the key shows `३`, and the person holds it and lifts
- **THEN** `3` is typed

#### Scenario: Switch saved off in an earlier version
- **WHEN** an earlier version saved Nepali digits as off, the mode is All Nepali and the person taps the third digit key
- **THEN** the key shows `३` and `३` is typed

#### Scenario: Android number row
- **WHEN** the Android number row is on, the mode is Nepali + EN, and the person holds `5` in that row and lifts
- **THEN** `५` is typed

#### Scenario: iPhone number row
- **WHEN** the iPhone number row is on, the mode is Nepali + EN, and the person holds `5` in that row and lifts
- **THEN** `५` is typed

#### Scenario: Traditional
- **WHEN** the mode is Traditional and the person holds `३` on the symbols page or in the number row and lifts
- **THEN** `3` is typed


### Requirement: A digit key shows its held digit in the corner
A digit key that offers the other-script digit when held SHALL show that digit small in its top corner. A digit key that offers none SHALL show no such digit.

#### Scenario: Nepali + EN
- **WHEN** the mode is Nepali + EN and the digit keys show
- **THEN** the `3` key shows a small `३` in its corner

#### Scenario: All Nepali
- **WHEN** the mode is All Nepali
- **THEN** the `३` key shows a small `3` in its corner

#### Scenario: English
- **WHEN** the mode is English
- **THEN** the `3` key shows a small `३` in its corner

#### Scenario: Literal fields
- **WHEN** the field is a password, number, phone, email or URL field
- **THEN** the digit keys show no small digit

#### Scenario: Traditional
- **WHEN** the mode is Traditional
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
- **WHEN** the mode is All Nepali and the person holds `e`
- **THEN** `३` is under the finger and `3` is next to it

### Requirement: The chosen digit is written as chosen
A digit chosen from a held key in the other script SHALL be written exactly as chosen. A word still being typed SHALL first be written as its current choice, with no space added, and the digit SHALL follow it. The choice SHALL NOT change what later taps type and SHALL NOT be saved.

#### Scenario: After typed digits
- **WHEN** the mode is Nepali + EN, the person taps `2` and `0`, then holds `8` and lifts
- **THEN** the text is `20८`

#### Scenario: After a word being typed
- **WHEN** the mode is Nepali + EN, the person types `ghar`, then holds `2` and lifts
- **THEN** the text is `घर२`

#### Scenario: After an English word being typed
- **WHEN** the mode is English, the person types `office`, then holds `2` and lifts
- **THEN** the text is `office२`

#### Scenario: The next tap is unchanged
- **WHEN** the mode is Nepali + EN, the person holds `2` and lifts, then taps `0`
- **THEN** the text is `२0`

#### Scenario: English digit stays English in All Nepali
- **WHEN** the mode is All Nepali, the person holds `३` and lifts, then types a space
- **THEN** the text is `3` and a space

## REMOVED Requirements

### Requirement: English mode and literal fields keep 0–9
**Reason**: A held digit key in English now offers the Nepali digit, like every other mode. Literal fields keep their rule in "Literal fields keep 0–9".
**Migration**: None.

### Requirement: The Nepali digits switch is inactive outside All Nepali
**Reason**: The typing mode decides the digits and a hold gives the other ones, so the switch is removed from the phone keyboards.
**Migration**: A saved choice is ignored. Someone who had the switch off in All Nepali holds a digit key for 0–9.
