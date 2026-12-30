## MODIFIED Requirements

### Requirement: Deterministic content precedence

The content area SHALL show at most one content state, chosen in this order:
(1) composition suggestions, (2) full-stop choices, (3) caret-word alternatives,
(4) English suggestions including pending correction and emoji, (5) restore typed
letters or an auto-correct restore chip, (6) emoji-only English, (7) fresh clipboard
paste, (8) next words (see `next-word-suggestions`), (9) empty. A lower state SHALL NOT displace a higher state; pending corrections
and restore offers SHALL suppress emoji, paste and next words.

#### Scenario: Suggestions win over paste offer

- **WHEN** the user is composing a word and a fresh clipboard offer exists
- **THEN** the content area shows the word suggestions and does not show the paste chip

#### Scenario: Full-stop choices take priority before caret or paste

- **WHEN** the caret is just after a Nepali or English full stop and full-stop swap choices exist
- **THEN** the content area shows those choices instead of caret-word alternatives, English suggestions or a paste chip

#### Scenario: English emoji accompanies English suggestions

- **WHEN** the word at the caret in English mode has an emoji and English word suggestions
- **THEN** the content area shows the English suggestions and the emoji suggestion together

#### Scenario: Emoji-only bar appears without English suggestions

- **WHEN** the word at the caret in English mode has an emoji and no English suggestions are available
- **THEN** the content area shows the emoji-only state instead of an empty bar or a paste chip

#### Scenario: Pending correction and restore beat emoji and paste

- **WHEN** a pending Auto-correct English correction exists or a corrected word offers its restore chip and an emoji or fresh paste offer also exists
- **THEN** the bar shows the pending correction or restore chip and does not show the emoji or paste chip

#### Scenario: Paste appears only when no other content is active

- **WHEN** no composing word, full-stop choice, caret alternative, English suggestion, pending correction, restore offer, emoji-only suggestion or paste offer is active and a fresh clipboard offer exists
- **THEN** the content area shows the paste chip

#### Scenario: Empty content area

- **WHEN** no suggestion, paste or next-word content is active in a normal field
- **THEN** the content area is empty while the mode chip and right action remain laid out consistently

#### Scenario: Paste comes before next words

- **WHEN** a fresh clipboard offer exists and next words are available after the caret's word and space
- **THEN** the content area shows the paste chip and no next word

#### Scenario: Next words fill an otherwise empty bar

- **WHEN** next words are available and no higher content state is active
- **THEN** the content area shows them

### Requirement: Overflow and emoji placement

With more than one word choice or the all-suggestions panel open, overflow SHALL occupy
the right action area and toggle all suggestions. Beside words, an emoji SHALL use a
free third cell or the trailing slot before the right action area; alone, emoji-only
SHALL be centred in the content area. While the mic slot is shown, an emoji beside three
words SHALL be left out when it would make a word's cell narrower than 56dp. Tapping emoji replaces the word with it.
Next words SHALL show neither overflow nor an emoji.

#### Scenario: Overflow chevron reflects panel state

- **WHEN** active word-suggestion content has more than one total choice or the all-suggestions panel is open
- **THEN** the right action area shows a chevron pointing down when closed and up when open, and tapping it toggles the panel

#### Scenario: Emoji uses free suggestion cell

- **WHEN** one or two suggestion items leave the third cell free and an emoji suggestion exists
- **THEN** the emoji is shown in the free third cell and tapping it replaces the word with the emoji

#### Scenario: Emoji-only English state is centred

- **WHEN** the word at the caret in English mode has an emoji and no English word suggestions are available
- **THEN** the mode chip stays on the left, the emoji is centred in the content area, and the right action area shows the settings control when settings can open, with the update dot and spoken update notice if active

#### Scenario: Emoji uses trailing space when cells are full

- **WHEN** all three suggestion cells are used, an emoji suggestion exists and it is not left out for the mic slot
- **THEN** the emoji occupies a trailing space before the right action area and tapping it replaces the word with the emoji

#### Scenario: Emoji makes room for the mic slot

- **WHEN** all three suggestion cells are used, an emoji suggestion exists and the mic slot is shown on a 360dp wide bar
- **THEN** the three words, the right action area and the mic slot are shown and the emoji is not

#### Scenario: Two next words

- **WHEN** the content area shows two next words
- **THEN** the right action area shows the settings control, not overflow, and no emoji is shown
