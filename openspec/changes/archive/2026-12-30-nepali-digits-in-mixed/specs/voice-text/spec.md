## MODIFIED Requirements

### Requirement: Digits follow the typing mode

Digits in the output SHALL stay 0–9 in English mode. In Nepali + EN mode and in All
Nepali mode they SHALL be written ०–९ when flag bit 2 (value 4) is set and SHALL stay
0–9 when it is clear. The frontend SHALL pass its effective Nepali digits setting for
the current mode in that bit. Digits inside a word that also has Latin letters, an email
address or inline code SHALL NOT be changed.

#### Scenario: All Nepali with Nepali digits on

- **WHEN** the transcript contains `5`, the mode is All Nepali and flag bit 2 is set
- **THEN** the output contains `५`

#### Scenario: All Nepali with Nepali digits off

- **WHEN** the transcript contains `5`, the mode is All Nepali and flag bit 2 is clear
- **THEN** the output contains `5`

#### Scenario: Nepali + EN with Nepali digits on

- **WHEN** the transcript contains `5`, the mode is Nepali + EN and flag bit 2 is set
- **THEN** the output contains `५`

#### Scenario: Nepali + EN with Nepali digits off

- **WHEN** the transcript contains `5`, the mode is Nepali + EN and flag bit 2 is clear
- **THEN** the output contains `5`

#### Scenario: English keeps ASCII digits

- **WHEN** the transcript contains `5`, the mode is English and flag bit 2 is set
- **THEN** the output contains `5`

### Requirement: Inserted voice text is protected in the composer

The composer SHALL accept a `voice` action, carrying the transcript, the flags, the
caret and the end of the selection, that applies the same processing as
`neptype_engine_voice_text`, replaces the selected range and records one history entry.
Each Latin-letter word of the inserted text SHALL keep its own spelling in every mode
until that word itself is edited, deleted or given another spelling by the person, whatever
else is typed, chosen or inserted in the document. The caret and the end of the selection
SHALL count UTF-16 units of the document's source, and the response SHALL give the caret in
the same unit at the end of the inserted text, its trailing space included. The action SHALL NOT remove a spelling choice the person made on any
other word, or a learned spelling already applied to one. A word of the inserted text SHALL
take its spelling from this protection before any choice or learned spelling. The action SHALL
ignore flag bit 2 and keep 0–9 in the document; digits in the inserted text follow the pad's
mode and Nepali digits setting like other digits in the document.

#### Scenario: Later typing does not rewrite voice text

- **WHEN** a transcript containing `ma office` was inserted and the person then types more Roman Nepali after it
- **THEN** the inserted `ma office` is unchanged

#### Scenario: The same word typed afterwards

- **WHEN** a transcript containing `ma` was inserted and the person then types `ma` and a space elsewhere in the document
- **THEN** the typed word becomes `म` and the inserted `ma` is unchanged

#### Scenario: The same word typed before

- **WHEN** the person types a new `ma` earlier in the document than an inserted voice `ma`
- **THEN** the inserted `ma` is unchanged

#### Scenario: An earlier choice survives a voice insertion

- **WHEN** the person had chosen a spelling for a typed `ma` and a transcript containing `ma` is then inserted
- **THEN** the typed word keeps the chosen spelling, whether it stands before or after the insertion

#### Scenario: Learned spelling and a dictated word

- **WHEN** the person has a learned spelling for `office` and a transcript containing `office` is inserted
- **THEN** the inserted word stays `office`, and a typed `office` elsewhere keeps its learned spelling

#### Scenario: Digits in a pad

- **WHEN** a transcript containing `5` is inserted in All Nepali mode with Nepali digits on, and the mode is then changed to Nepali + EN with Nepali digits off
- **THEN** the pad shows `५` before the change and `5` after it

#### Scenario: Mode change does not rewrite voice words

- **WHEN** the typing mode is changed after a voice insertion
- **THEN** every word of the inserted text is unchanged; only its digits may change script

#### Scenario: Editing a voice word ends its protection

- **WHEN** the person changes a letter inside an inserted Latin word
- **THEN** that word is converted like typed text and the other inserted words are unchanged

#### Scenario: Choosing a spelling for a voice word

- **WHEN** the person chooses another spelling for one inserted Latin word
- **THEN** that word shows the chosen spelling, the other inserted words are unchanged and still protected, and one undo brings the word back as it was inserted, protected again

#### Scenario: Caret after an insertion

- **WHEN** a transcript is inserted after text that contains an emoji, with or without a selection
- **THEN** the response's caret is the start of the replaced range plus the UTF-16 length of the inserted text with its spaces

#### Scenario: Full stop after a dictated sentence

- **WHEN** a transcript ending in `जान्छु` was inserted with a trailing space and the person types a full stop
- **THEN** the text ends `जान्छु।` with no space before the mark

#### Scenario: Mark typed before a following word

- **WHEN** `phone` was inserted before the word `घर` and the person types a comma at the returned caret
- **THEN** the space between the inserted word and `घर` is still there

#### Scenario: Full stop after English only

- **WHEN** the document holds only the inserted `good morning` and the person types a full stop
- **THEN** the text ends `morning.` and not `morning।`
