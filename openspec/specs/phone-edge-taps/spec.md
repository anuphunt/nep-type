# phone-edge-taps Specification

## Purpose
Describes how the iPhone and Android keyboards decide which letter a tap near the edge between two letter keys types, and which letter patterns each typing mode uses for that choice.

## Requirements

### Requirement: English mode uses English letter patterns
When the typing mode is English, the iPhone and Android keyboards SHALL settle a tap near the edge between letter keys using letter patterns learned from English words only.

#### Scenario: Edge tap in English mode
- **WHEN** the mode is English and a tap lands near the edge between two letter keys after some letters of a word
- **THEN** the keyboard picks between those letters with the English-only letter patterns

#### Scenario: Patterns differ between the modes
- **WHEN** the same word start and the same edge tap are given in English mode and in Nepali + EN mode, at a point where English and Roman Nepali disagree on the likelier letter
- **THEN** English mode types the letter English makes likelier and Nepali + EN types the letter Roman Nepali makes likelier

#### Scenario: Switching mode mid-session
- **WHEN** the person switches from Nepali + EN to English, or back, with the mode control
- **THEN** the next edge tap uses the patterns of the newly chosen mode

### Requirement: Nepali modes keep their letter patterns
In Nepali + EN and All Nepali, the keyboards SHALL settle edge taps exactly as before this change.

#### Scenario: Nepali + EN edge tap
- **WHEN** the mode is Nepali + EN or All Nepali and a tap lands near the edge between two letter keys
- **THEN** the keyboard types the same letter it typed before this change for the same tap and word start

### Requirement: English patterns weigh common words more
The English letter patterns SHALL be learned from the common English word list, with each word counted more the more often it is used, and SHALL leave out the same fifth of that list that the tap simulation uses as unseen English.

#### Scenario: Held-out words stay unseen
- **WHEN** the tap simulation types its held-out English words
- **THEN** none of those words is among the English words used to learn either table

### Requirement: Taps that are not settled by letter patterns
In every mode, a tap in the middle of a letter key SHALL type that key, a tap that starts inside a non-letter key SHALL stay on that key, and a tap where letters are not typed as words (another page, a literal field) SHALL go to the nearest key.

#### Scenario: Centre tap in English mode
- **WHEN** the mode is English and a tap lands in the middle of a letter key, after any word start
- **THEN** that key's letter is typed

#### Scenario: Literal field
- **WHEN** the field takes literal input, such as a password field, whatever the mode
- **THEN** the tap goes to the nearest key, with no letter patterns

### Requirement: Measured gain
The tap simulation SHALL report English typing with the current table and with the English table, and the English table SHALL give at least as many right words as the current table on held-out English in every simulated condition, while the Nepali sets show the same results as before the change.

#### Scenario: Simulation report
- **WHEN** `tools/tap-simulation/run.sh report` runs
- **THEN** it lists the English sets with both tables, the English table is not worse in any row, and the Nepali rows match the report from before this change
