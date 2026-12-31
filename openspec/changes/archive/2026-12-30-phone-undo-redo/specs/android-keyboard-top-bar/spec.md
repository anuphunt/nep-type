## MODIFIED Requirements

### Requirement: Deterministic content precedence

The content area SHALL show at most one content state, chosen in this order:
(1) composition suggestions, (2) full-stop choices, (3) caret-word alternatives,
(4) English suggestions including pending correction and emoji, (5) restore typed
letters or an auto-correct restore chip, (6) emoji-only English, (7) undo and redo when
one of them is available (`phone-undo-redo`), (8) fresh clipboard paste, (9) empty.
A lower state SHALL NOT displace a higher state, except that after a tap on Undo or Redo
state 7 SHALL come right after state 1 until the next key, cursor move or field change;
pending corrections and restore offers SHALL suppress emoji and paste.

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

- **WHEN** no composing word, full-stop choice, caret alternative, English suggestion, pending correction, restore offer, emoji-only suggestion or step to undo or redo is active and a fresh clipboard offer exists
- **THEN** the content area shows the paste chip

#### Scenario: Undo and redo win over paste

- **WHEN** a step can be undone, no higher state is active and a fresh clipboard offer exists
- **THEN** the content area shows Undo and Redo and not the paste chip

#### Scenario: Undo and redo stay after a tap

- **WHEN** the user taps Undo and the word now at the caret has alternatives
- **THEN** the content area still shows Undo and Redo until the next key, cursor move or field change

#### Scenario: Empty content area

- **WHEN** no suggestion, undo or redo, or paste content is active in a normal field
- **THEN** the content area is empty while the mode chip and right action remain laid out consistently
