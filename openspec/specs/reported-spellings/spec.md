# reported-spellings Specification

## Purpose
Defines the Roman spellings people reported that the engine reads as the standard Nepali word, what stays among the choices for them, and what they must leave unchanged.

## Requirements
### Requirement: stithi and paristithi give the standard word
In Nepali + EN and in All Nepali, the engine SHALL give स्थिति as the first choice for `stithi` and परिस्थिति as the first choice for `paristithi`. The same SHALL hold when a case ending follows the word: the first choice is the standard word with that ending.

#### Scenario: The word alone
- **WHEN** the person types `stithi` or `paristithi` in either Nepali mode
- **THEN** the first choice is स्थिति or परिस्थिति

#### Scenario: The word with an ending
- **WHEN** the person types `stithima`, `stithiko`, `paristithima` or `paristithile` in either Nepali mode
- **THEN** the first choice is स्थितिमा, स्थितिको, परिस्थितिमा or परिस्थितिले

#### Scenario: In a sentence
- **WHEN** the person types `deshko stithi kasto cha` or `ahileko paristithi kasto cha` in either Nepali mode
- **THEN** the text is `देशको स्थिति कस्तो छ` or `अहिलेको परिस्थिति कस्तो छ`

### Requirement: The typed spelling stays a choice
For each input in the requirement above, the engine SHALL keep the Roman letters as typed among the choices. For `stithi` and `paristithi` the choices SHALL also include the spelling as typed, स्तिथि and परिस्तिथि.

#### Scenario: Roman letters
- **WHEN** the person types `stithi`, `paristithi`, `stithima` or `paristithima` in either Nepali mode
- **THEN** the choices include the same Roman letters

#### Scenario: Spelling as typed
- **WHEN** the person types `stithi` or `paristithi`
- **THEN** the choices include स्तिथि or परिस्तिथि, after the standard word

### Requirement: Nearby words are not changed
The engine SHALL give the same first choice as before for the usual Roman spellings of these words and for the words तिथि and थिति.

#### Scenario: Usual spelling
- **WHEN** the person types `sthiti`, `paristhiti`, `sthitima`, `sthitiko` or `paristhitima`
- **THEN** the first choice is स्थिति, परिस्थिति, स्थितिमा, स्थितिको or परिस्थितिमा

#### Scenario: तिथि and थिति
- **WHEN** the person types `tithi` or `thiti`
- **THEN** the first choice is तिथि or थिति

### Requirement: Word completions are not changed
The engine SHALL offer the same word completions, in the same order, as before `stithi` and `paristithi` were given their standard words. Listing the two spellings SHALL NOT move स्थिति or परिस्थिति up among completions or remove another word from them.

#### Scenario: Completions while typing sthiti
- **WHEN** the person has typed `sthi` in Nepali + EN
- **THEN** the completions are स्थित, then स्थिति

#### Scenario: Completions while typing paristhiti
- **WHEN** the person has typed `paris` in Nepali + EN
- **THEN** the completions are परिषद्, then परिसर

#### Scenario: A longer start of paristhiti
- **WHEN** the person has typed `paristh` in Nepali + EN
- **THEN** the completions are परिस्थिति, then पारिस्थितिक

