# digit-keys Specification

## MODIFIED Requirements

### Requirement: A held digit key offers the other script
In Nepali + EN and All Nepali, and in Traditional on the number row, outside literal fields, holding a digit key SHALL offer the same digit in the other script from the one the key shows: ०–९ when it shows 0–9, and 0–9 when it shows ०–९. Lifting the finger without sliding SHALL type the offered digit. This applies to the digit keys on the symbols page and the number row on iPhone and Android. On iPhone the digit keys of the Traditional number page SHALL offer nothing when held; there 0–9 come from holding the top letter row while the number row is off. A plain tap SHALL type what it typed before this change.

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

#### Scenario: iPhone number row
- **WHEN** the iPhone number row is on, the mode is Nepali + EN, and the person holds `5` in that row and lifts
- **THEN** `५` is typed

#### Scenario: Traditional on Android
- **WHEN** the mode is Traditional on Android, and the person holds `३` on the symbols page or in the number row and lifts
- **THEN** `3` is typed

#### Scenario: Traditional on iPhone
- **WHEN** the mode is Traditional on iPhone and the person holds `३` on the number page and lifts
- **THEN** no other digit is offered and `३` is typed

#### Scenario: Traditional iPhone number row
- **WHEN** the iPhone number row is on, the mode is Traditional, and the person holds `३` in that row and lifts
- **THEN** `3` is typed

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

#### Scenario: Traditional iPhone number row corner
- **WHEN** the mode is Traditional on iPhone and the number row is on
- **THEN** the `३` key in the number row shows a small `3` in its corner
