# ios-keyboard-return Specification

## Purpose
Defines what the Return key of the iPhone keyboard writes and sends, so that search boxes and forms can act on it while text boxes still get their new line.

## Requirements

### Requirement: Return finishes the word and is sent on its own
When Return is pressed while a word is being typed, the keyboard SHALL write the word that Space would accept and SHALL then send the line break as a separate insertion that the host does not join with the word or with the keys pressed after it.

#### Scenario: Search box on a web page
- **WHEN** a person types `ki` in Nepali + EN in a web search box that submits on the Enter key, and presses Return
- **THEN** the box holds `कि`, the page receives an Enter key and the search runs

#### Scenario: Text box with several lines
- **WHEN** a person types `ma` in Nepali + EN in a text box and presses Return
- **THEN** the text is `म` followed by one line break, in that order

#### Scenario: Last letters not converted yet
- **WHEN** Return is pressed before the suggestions for the last letters have arrived
- **THEN** the word is converted as it would be after slow typing, and one line break follows it

#### Scenario: Return pressed twice
- **WHEN** `ghar`, Return and Return are pressed without a pause
- **THEN** the host gets the word for `ghar` and two line breaks as three separate insertions

### Requirement: Return without a word is sent at once
When no word is being typed, or the field only takes text as typed, the keyboard SHALL send the line break immediately and write nothing else.

#### Scenario: English mode
- **WHEN** a person types `hd` in English mode and presses Return
- **THEN** the text is `hd` followed by one line break, with no delay

### Requirement: Keys after Return keep their order
Letters, Space, Delete, Return and mode changes pressed after Return, while its line break or earlier keys are still waiting, SHALL take effect after them, in the order they were pressed. None SHALL be lost while the field stays the same.

#### Scenario: Typing on without a pause
- **WHEN** `ghar`, Return, `ma`, Return, `na` and Space are pressed without a pause in Nepali + EN
- **THEN** the text is the words for `ghar`, `ma` and `na` in that order, with one line break after each of the first two and a space after the third

#### Scenario: Delete right after Return
- **WHEN** `ghar`, Return, Return and Delete are pressed without a pause
- **THEN** the text is the word for `ghar` followed by one line break

#### Scenario: A waiting letter changes a finished word
- **WHEN** `ghar`, Return, Delete, `m`, `a` and Space are pressed without a pause
- **THEN** the text is the same as when those keys are pressed slowly

### Requirement: A waiting Return is dropped when the field changes
If the field being typed in has changed, or has become a protected or literal field, since Return was pressed, the keyboard SHALL drop the waiting line break and every key still waiting behind it. The finished word SHALL stay where it was written.

#### Scenario: Field becomes protected
- **WHEN** `ghar`, Return, Return and `m` are pressed and the field becomes a protected field before the line break is sent
- **THEN** the field holds the word for `ghar`, with no line break and no `m`

#### Scenario: Another field takes over
- **WHEN** `ghar`, Return, Return and `m` are pressed and another field becomes active before the line break is sent
- **THEN** the first field holds the word for `ghar` and the other field is unchanged

#### Scenario: Field changes after the line break
- **WHEN** `ghar`, Return and `m` are pressed and another field becomes active after the first field has handled the line break but before `m` takes effect
- **THEN** the first field holds the word for `ghar` and one line break, and the other field is unchanged
