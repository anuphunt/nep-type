## MODIFIED Requirements

### Requirement: A pick adds to a score that fades
The engine SHALL keep, for each Roman spelling, a score for each word picked for it and the time of the last counted pick. A pick SHALL add 100 points to the picked word, up to 400. Before a pick is counted, every score of that spelling SHALL be halved for each 90 days since the last counted pick, in proportion for part of that time and rounded down. A pick less than 24 hours after the last counted pick SHALL fade nothing. The time SHALL be the Unix time in seconds given by the caller. A time earlier than the last counted pick SHALL fade nothing. A time before 1 January 2026 SHALL be taken as an unset clock: the pick is counted, nothing fades and the stored time stays. A spelling first picked with an unset clock SHALL be stored with no time, and the first pick with a set clock SHALL fade nothing and set it.

#### Scenario: Old picks count less
- **WHEN** a word has 400 points, and another word is picked for the same spelling 180 days later
- **THEN** the first word's 400 points count as 100 before that pick

#### Scenario: Recent picks keep their weight
- **WHEN** a word is picked twice on the same day
- **THEN** it has 200 points

#### Scenario: Seconds between picks
- **WHEN** a word is picked twice, three seconds apart, and the engine's own first word is picked four seconds later
- **THEN** the learned word has 150 points and still comes first

#### Scenario: A day between picks
- **WHEN** a word is picked twice, 24 hours apart
- **THEN** the first pick counts as 99 points and the word has 199

#### Scenario: The clock went back
- **WHEN** a pick arrives with a time in 2027 that is before the last counted pick
- **THEN** no score fades, the pick is counted, and that time becomes the time of the last counted pick

#### Scenario: The clock was unset
- **WHEN** a word has 200 points, a pick arrives with a time in 1970, and the next pick arrives a day after the first with the right time
- **THEN** the pick with the 1970 time is counted without fading and without changing the stored time, and the last pick fades the scores by one day only
