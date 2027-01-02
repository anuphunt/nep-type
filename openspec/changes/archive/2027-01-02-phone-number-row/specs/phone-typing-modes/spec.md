# phone-typing-modes Specification

## MODIFIED Requirements

### Requirement: Digits and full stop in Traditional
In Traditional the digit keys SHALL type ०–९ whatever an earlier version saved for Nepali digits. Holding a digit key SHALL offer its English digit. Holding one of the first ten keys of the top letter row SHALL offer that key's Nepali digit under the finger and the same English digit next to it, only while the number row is off. The full stop key on the letters page SHALL write `।` as is, following "Space before ।". On the first symbols page and the extra-letters page it SHALL show and write `.` as is, also after a Nepali word. On Android's second symbols page it SHALL stay `>`.

#### Scenario: Switch saved off
- **WHEN** an earlier version saved Nepali digits as off, the mode is Traditional and the person taps the first digit key
- **THEN** `१` is written

#### Scenario: Held digit
- **WHEN** the number row is off, the person holds the first key of the top letter row and lifts
- **THEN** `१` is written

#### Scenario: Purnabiram with a space
- **WHEN** "Space before ।" is on, the text is `घर` and the person taps `।` on the letters page
- **THEN** a no-break space and `।` are written after `घर`

#### Scenario: Full stop on the symbols page
- **WHEN** the text is `घर` and the person taps `.` in the bottom row of the first symbols page in Traditional
- **THEN** the text is `घर.`

#### Scenario: Android number row
- **WHEN** the Android number row is on in Traditional
- **THEN** it shows ०–९ above the letters, and a held top-row letter offers no digit, and holding `३` in the row types `3`

#### Scenario: iPhone number row
- **WHEN** the iPhone number row is on in Traditional
- **THEN** it shows ०–९ above the letters, a held top-row letter offers no digit, and holding `३` in the row types `3`
