# bikram-sambat-date Specification

## Purpose

Defines how NepType turns a day into a Bikram Sambat or English date text, for which years, and where the calendar comes from.

## Requirements
### Requirement: Published calendar only
The shared engine SHALL convert an English calendar day to Bikram Sambat from a table of published years. For a day outside the table it SHALL give no date and SHALL NOT estimate one. The table SHALL have a documented source with reuse terms, kept with the table and in `THIRD_PARTY_NOTICES.md`.

#### Scenario: Nepali new year
- **WHEN** 13 April 2026 and 14 April 2026 are converted
- **THEN** they are 30 Chaitra 2082 and 1 Baisakh 2083

#### Scenario: Month end
- **WHEN** 15 December 2026 and 16 December 2026 are converted
- **THEN** they are 29 Mangsir 2083 and 1 Poush 2083

#### Scenario: Last day of the table
- **WHEN** the table ends with 2083 and 13 April 2027 and 14 April 2027 are converted
- **THEN** the first is 30 Chaitra 2083 and the second has no Bikram Sambat date

#### Scenario: Impossible day
- **WHEN** 30 February 2026 is converted
- **THEN** there is no date in either calendar

### Requirement: Same date on both phones
The iPhone and Android keyboards SHALL take the Bikram Sambat date and every date text from the shared engine. They SHALL give it the phone's own local day in the Gregorian calendar, whatever calendar, language or digits the phone is set to.

#### Scenario: Phone set to another calendar
- **WHEN** the phone's calendar is Buddhist and a date shortcut is tapped on 26 December 2026
- **THEN** the text is for 26 December 2026

### Requirement: Date formats
The engine SHALL offer these formats, in this order, with no other text around the date:

- Nepali date: `२०८३ पुस ११`, `२०८३/०९/११`, `2083/09/11`, `11 Poush 2083`
- English date: `26 December 2026`, `2026-12-26`, `२६ डिसेम्बर २०२६`

Months and days SHALL have two digits in the forms with only numbers and no leading zero in the others. The keyboard's digit setting SHALL NOT change a date's digits.

#### Scenario: Every format
- **WHEN** the formats are asked for 26 December 2026
- **THEN** the seven texts above are given

#### Scenario: Small numbers
- **WHEN** the formats are asked for 18 April 2026
- **THEN** they are `२०८३ वैशाख ५`, `२०८३/०१/०५`, `2083/01/05`, `5 Baisakh 2083`, `18 April 2026`, `2026-04-18` and `१८ अप्रिल २०२६`
