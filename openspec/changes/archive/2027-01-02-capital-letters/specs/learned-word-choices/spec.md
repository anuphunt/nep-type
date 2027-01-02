## MODIFIED Requirements

### Requirement: Picks that are not learned
A pick of the engine's own first word for a spelling with no stored words SHALL store nothing. The engine's own first word is the first suggestion for the spelling alone, in the typing mode of the pick, with nothing learned. A pick SHALL be ignored unless the spelling is 1 to 64 ASCII letters and the word is at most 1024 bytes with no control characters. A spelling SHALL be stored by the shape of what was typed: a word with a capital after its first letter and at least one small letter SHALL keep its capitals, with the first letter in lower case, and any other word SHALL be stored in lower case. A pick of the letters as typed for a word of two or more letters all in capitals SHALL add nothing, because it says nothing about the small letters. It SHALL take points from the other words stored for them as any pick does, so a learned word can be undone, and a spelling left with no word SHALL be removed. For such a word the engine's own first word SHALL be that of its small letters, so picking नेपाल for `NEPAL` SHALL store nothing either. So `guNa` and `guna` are two spellings, and a word learned for one SHALL NOT change the other. Every frontend that looks up a learned word SHALL use the same shape.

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

#### Scenario: Keeping capitals
- **WHEN** the person types `MERO` twice in Nepali + EN and picks `MERO` each time
- **THEN** nothing is learned and `mero` still gives मेरो first

#### Scenario: Undoing with the capitals
- **WHEN** कम is learned for `kam` by two picks and the person picks `KAM` for `KAM` twice
- **THEN** कम no longer comes first for `KAM`, and `kam` has the engine's own order again

#### Scenario: Picking the usual word for capitals
- **WHEN** the person types `NEPAL` in Nepali + EN and picks नेपाल twice
- **THEN** nothing is learned, and `NEPAL` still stays as typed the next time
