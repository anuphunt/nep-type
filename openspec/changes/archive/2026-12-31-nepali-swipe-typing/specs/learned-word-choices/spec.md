## MODIFIED Requirements

### Requirement: Using a learned word keeps it fresh
When a learned word that comes first is written without being picked (Space or punctuation accepts it), a system keyboard SHALL tell the engine. The engine SHALL count it as a pick that takes no points from other words, at most once in 24 hours for a spelling. It SHALL change nothing when the word is not the one that comes first for the spelling, or when the time is before 1 January 2026. Typing pads report picks only. A learned word that a swipe writes SHALL be reported as a use only when the person goes on (another key or swipe, Space, Return or punctuation), and SHALL NOT be reported when the word is replaced or the next key is Delete.

#### Scenario: A word used every day
- **WHEN** a learned word is accepted with Space once a day for a year
- **THEN** it keeps 400 points

#### Scenario: Many uses in one day
- **WHEN** a learned word is accepted twice within 24 hours of the last counted pick
- **THEN** the table is unchanged

#### Scenario: Accepting the engine's first word
- **WHEN** the engine's own first word is accepted with Space for a spelling with no learned word
- **THEN** the table is unchanged

#### Scenario: Learned word written by a swipe
- **WHEN** a swipe writes the learned word for its spelling and the person swipes the next word
- **THEN** one use is reported for that spelling

#### Scenario: Swiped learned word is replaced
- **WHEN** a swipe writes the learned word and the person taps another choice
- **THEN** no use is reported, and the tapped choice is reported as a pick

## ADDED Requirements

### Requirement: Swipe choices teach like suggestions
In Nepali + EN and All Nepali, tapping another choice after a swipe SHALL be reported as a pick of that choice for the Roman spelling it belongs to, under the same rules as a tap on a typed word's suggestion, including the rule for the Roman word on a keyboard. The word a swipe writes by itself SHALL NOT be a pick. Swipes in English mode SHALL teach nothing. Fields where the keyboard does not learn from typing SHALL NOT learn from swipes.

#### Scenario: Other reading picked twice
- **WHEN** `pani` is swiped with पनि written, and the person taps पानी, twice in one day
- **THEN** पानी comes first for `pani` both when swiped and when typed

#### Scenario: Choice with other letters
- **WHEN** a swipe writes मन and the person taps a choice whose Roman spelling is `mana`
- **THEN** the pick is counted for `mana`, and nothing is stored for `man`

#### Scenario: Two choices in a row
- **WHEN** the person taps one choice after a swipe and then another
- **THEN** each tap is reported as a pick, as for typed words

#### Scenario: English word
- **WHEN** nothing is learned for `office` and the person taps the English word `office` among the swipe choices
- **THEN** the table is unchanged

#### Scenario: Roman spelling with a capital
- **WHEN** nothing is learned for `janchu`, a swipe at the start of a sentence in Nepali + EN writes जान्छु, and the person taps `Janchu`, twice in one day
- **THEN** the table is unchanged

#### Scenario: Incognito field
- **WHEN** a swipe choice is tapped in an Android field that asks keyboards not to learn
- **THEN** the table is unchanged
