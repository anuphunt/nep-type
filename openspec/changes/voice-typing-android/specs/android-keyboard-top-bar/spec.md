# Spec Delta

## MODIFIED Requirements

### Requirement: Single top bar state and regions

The top bar SHALL render one deterministic state at a time from a left mode area, a
content area, a right action area and, only while voice typing is available, a mic slot at
the far right end (see `android-voice-typing`). Interactive controls SHALL use full-height slot
bounds for touch and accessibility, with inset visual rects living inside their slot.
Changing state SHALL leave no control from the previous state tappable or accessible.

#### Scenario: State change leaves no stale target

- **WHEN** the bar changes between idle, suggestions, paste offer and other visible states
- **THEN** no control from the previous state remains tappable or accessible

#### Scenario: Regions stay separate

- **WHEN** the bar is visible
- **THEN** the left, content and right areas and the mic slot, when shown, do not overlap and each interactive control uses its full-height slot bounds for touch and accessibility, with inset visuals such as the paste pill living inside that slot

### Requirement: Overflow and emoji placement

With more than one word choice or the all-suggestions panel open, overflow SHALL occupy
the right action area and toggle all suggestions. Beside words, an emoji SHALL use a
free third cell or the trailing slot before the right action area; alone, emoji-only
SHALL be centred in the content area. While the mic slot is shown, an emoji beside three
words SHALL be left out when it would make a word's cell narrower than 56dp. Tapping emoji replaces the word with it.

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
