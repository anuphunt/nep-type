## MODIFIED Requirements

### Requirement: Deterministic content precedence

The content area SHALL show at most one content state, chosen in this order:
(1) composition suggestions, (2) full-stop choices, (3) caret-word alternatives,
(4) English suggestions including pending correction and emoji, (5) restore typed
letters or an auto-correct restore chip, (6) emoji-only English, (7) undo and redo when
one of them is available (`phone-undo-redo`), (8) fresh clipboard paste, (9) empty.
In states 7 and 9 the saved shortcuts SHALL be shown in the space that is left
(`phone-text-shortcuts`); no other state SHALL show them.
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
- **THEN** the content area is empty, or shows the saved shortcuts, while the mode chip and right action remain laid out consistently

#### Scenario: Paste wins over shortcuts

- **WHEN** a fresh clipboard offer is shown and there are saved shortcuts
- **THEN** the paste chip is shown and no shortcut

### Requirement: Literal field label

The bar SHALL show a non-interactive `English` label centred in the bar, as today, in
literal fields where typing mode switching is disabled (password, email, URL, number and
other literal fields). There it SHALL NOT show mode swap, settings, paste, suggestions,
emoji or overflow controls. In an email or link field with saved shortcuts
(`phone-text-shortcuts`) the label SHALL be at the left end, where the mode chip is in other
fields, and the shortcuts SHALL be the only controls.

#### Scenario: Password field shows only static label

- **WHEN** a password, number, phone, date or time field is focused, or an email or link field without saved shortcuts
- **THEN** the bar shows a static `English` label and no interactive bar controls are available to touch or accessibility

#### Scenario: Returning to a normal field restores controls

- **WHEN** focus returns from a literal field to a normal text field
- **THEN** the interactive mode chip and normal content and right-action rules apply again

### Requirement: Touch handling follows visible controls

Bar taps SHALL act on the drawn control under the finger. Except for a horizontal
suggestion-paging swipe, a control SHALL act only when press and release occur on the
same control; dragging away or cancelling SHALL cancel its tap. A horizontal swipe
across the suggestion area SHALL page suggestions and suppress any suggestion tap,
including when the swipe starts on an empty suggestion cell. A horizontal drag that
starts on the saved shortcuts SHALL scroll them and suppress any shortcut tap.

#### Scenario: Tap inside inset pill pastes

- **WHEN** the paste pill is drawn inset inside the bar and the user taps within the pill's visible bounds
- **THEN** the paste action fires

#### Scenario: Press and drag off is cancelled

- **WHEN** a bar control is pressed and the finger moves away from that control before release without starting a suggestion-paging swipe
- **THEN** its action does not fire

#### Scenario: Suggestion swipe does not trigger a choice

- **WHEN** the user swipes horizontally across the suggestion area beyond the paging threshold
- **THEN** suggestions page and no suggestion tap is fired
