# ios-one-handed-keyboard Specification

## MODIFIED Requirements

### Requirement: Keys at one side
With Left or Right on, the key rows SHALL be 320 points wide against that side of the keyboard, with the same height and rows as in full width. That width SHALL be the same on every iPhone where the mode applies, and the ends of the longest key row SHALL be within half a point of those of Apple's one-handed keyboard. This SHALL hold in every typing mode, on the letter, number and symbol pages, with or without the number row, and in password and other protected fields. The suggestion bar and the emoji, voice, settings, report and add-word pages SHALL stay full width, except that the voice page's Cancel and Done SHALL take the places of the shown bottom-row keys, as they do in full width. The full list of suggestions SHALL take the width of the keys.

#### Scenario: Each side
- **WHEN** Left, then Right, is chosen on a 393-point wide iPhone
- **THEN** the key rows run from the left edge to 320 points, then from 73 points to the right edge, and the suggestion bar has the same width as before

#### Scenario: Same size as Apple's keyboard
- **WHEN** a side is on, on a 375, 402 or 440-point wide iPhone in Nepali + EN, with the number row off
- **THEN** `q` to `p` runs from 4 to 316 points at the left, or from 318 to 4 points before the right edge at the right, as on Apple's one-handed keyboard

#### Scenario: Traditional
- **WHEN** a side is on and the mode is Traditional
- **THEN** all eleven letter keys of a row are inside the 320 points

#### Scenario: Number row
- **WHEN** a side is on with the number row on
- **THEN** the number row is inside the 320 points with the letter rows

#### Scenario: Opening a page
- **WHEN** a side is on and the person opens the emoji, settings or voice page
- **THEN** the page is full width, and closing it brings the keys back at that side

#### Scenario: Cancel and Done on the voice page
- **WHEN** a side is on and the voice page is open
- **THEN** Cancel and Done are inside the 320 points at that side, over the same keys as in full width, and the rest of the page is full width

#### Scenario: Password field
- **WHEN** a side is on and the person moves to a password field
- **THEN** the keys stay at that side and the arrow still works
