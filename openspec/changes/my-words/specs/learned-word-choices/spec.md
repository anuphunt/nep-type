## MODIFIED Requirements

### Requirement: A learned word comes first only when it clearly leads
For a spelling, the word with the highest score SHALL come first in the suggestions when it has at least 150 points and at least 50 points more than every other word of that spelling. Otherwise the suggestions SHALL keep the engine's own order. Whether a word leads SHALL change only when a pick is counted, never by time passing alone. A pick or use of the word that already comes first SHALL leave it with at least 150 points. The learned word is looked up by the letters of the word being typed: punctuation typed before or after the word SHALL stay around it. A learned word SHALL be moved first only where it is among the suggestions for those letters, and never for a word taken up again from the text. Where a My words entry, or a Text Replacement entry the iPhone keyboard passes with them, gives words for the same letters, those words SHALL stay ahead of the learned word, which comes right after them.

#### Scenario: One pick is not enough
- **WHEN** a word other than the first suggestion is picked once
- **THEN** the suggestions keep the engine's own order

#### Scenario: Two picks
- **WHEN** the same word is picked twice within 90 days
- **THEN** it comes first for that spelling

#### Scenario: Two picks far apart
- **WHEN** the same word is picked twice, 91 days apart
- **THEN** the suggestions keep the engine's own order

#### Scenario: A pick after a long time
- **WHEN** a word that comes first is picked or used again three years later
- **THEN** it still comes first

#### Scenario: A comma after the word
- **WHEN** पानी is learned for `pani` and the person types `pani,`
- **THEN** `पानी,` comes first, on the keyboards and in the pads

#### Scenario: Not offered here
- **WHEN** a learned word is not among the suggestions for the word being typed
- **THEN** the suggestions are unchanged

#### Scenario: The Roman word as typed
- **WHEN** the Roman word itself is picked twice for a spelling in a typing pad
- **THEN** the Roman word as typed comes first for that spelling

#### Scenario: A My words entry for the same letters
- **WHEN** पाणि is learned for `pani` and My words has `pani` → `पानी`
- **THEN** `पानी` comes first and `पाणि` second
