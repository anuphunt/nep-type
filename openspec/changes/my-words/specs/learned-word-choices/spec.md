## MODIFIED Requirements

### Requirement: A learned word comes first only when it clearly leads
For a spelling whose first suggestion does not come from My words, the word with the highest score SHALL come first in the suggestions when it has at least 150 points and at least 50 points more than every other word of that spelling. Otherwise the suggestions SHALL keep the engine's own order. Whether a word leads SHALL change only when a pick is counted, never by time passing alone. A pick or use of the word that already comes first SHALL leave it with at least 150 points. The learned word is looked up by the letters of the word being typed: punctuation typed before or after the word SHALL stay around it. A learned word SHALL be moved first only where it is among the suggestions for those letters, and never for a word taken up again from the text.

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

#### Scenario: The person saved a word for the spelling
- **WHEN** पानी is learned for `pani` and My words has `pani` → पनि
- **THEN** पनि comes first and पानी is the next suggestion

### Requirement: Picks that are not learned
A pick of the engine's own first word for a spelling with no stored words SHALL store nothing. The engine's own first word is the first suggestion for the spelling alone, in the typing mode of the pick, with nothing learned. A pick or use SHALL be ignored when the first suggestion for the spelling comes from My words, with or without an ending. A pick SHALL be ignored unless the spelling is 1 to 64 ASCII letters and the word is at most 1024 bytes with no control characters. A spelling SHALL be stored by the shape of what was typed: a word with a capital after its first letter and at least one small letter SHALL keep its capitals, with the first letter in lower case, and any other word SHALL be stored in lower case. So `guNa` and `guna` are two spellings, and a word learned for one SHALL NOT change the other. Every frontend that looks up a learned word SHALL use the same shape.

#### Scenario: Picking the first suggestion
- **WHEN** nothing is stored for `pani` and the first suggestion is picked
- **THEN** the table is unchanged

#### Scenario: The first suggestion depends on the mode
- **WHEN** nothing is stored for `office`, and अफिस, the first suggestion in All Nepali, is picked there
- **THEN** the table is unchanged

#### Scenario: A Nepali word for an English spelling
- **WHEN** `bus` is the first suggestion for `bus` in Nepali + EN, and बस is picked there twice
- **THEN** बस comes first for `bus`

#### Scenario: An email address
- **WHEN** a pick arrives for `name@example.com`
- **THEN** the table is unchanged

#### Scenario: Capitals inside the word
- **WHEN** गुण is picked twice for `guNa`
- **THEN** गुण comes first for `guNa` and `GuNa`, and the choices for `guna` keep the engine's own order

#### Scenario: Learned without capitals
- **WHEN** a table saved by an earlier version has गुण for `guna`
- **THEN** गुण comes first for `guna`, and the choices for `guNa` keep the engine's own order

#### Scenario: Undoing a word learned with capitals
- **WHEN** a word is learned for `guNa` on the Windows, Mac, iPhone or Android keyboard and the Roman word `guNa` is then picked twice on the same day
- **THEN** `guNa` comes first again

#### Scenario: A sentence start
- **WHEN** पानी is picked twice for `Pani`
- **THEN** पानी comes first for `pani`

#### Scenario: A spelling with a saved word
- **WHEN** My words has `pani` → पनि and पानी is picked twice for `pani`
- **THEN** the table is unchanged
