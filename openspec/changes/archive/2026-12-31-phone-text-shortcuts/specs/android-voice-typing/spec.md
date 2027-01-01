## MODIFIED Requirements

### Requirement: Mic key in the top bar

In normal fields the top bar SHALL show a mic key at its far right end whenever voice
typing is available, both when the bar is idle and while suggestions show, including
while a word is being composed. The key SHALL be a slot of its own, 44dp wide, ending at
the bar's right inset, the full height of the bar for touch and accessibility, with a mic
icon drawn inside it. While voice typing stays available the slot SHALL NOT move, change
width or be left out when the bar's content changes.

While the mic key is shown, the right action area of `android-keyboard-top-bar` (the gear,
the suggestions arrow, or its empty reserved space) SHALL sit directly left of the mic
slot, with the content and rules that change gives it. While the mic key is hidden, the
right action area SHALL be at the far right end and the bar SHALL look exactly as it does
without this change, with no empty space where the key would be. The mic key SHALL NOT be
shown in literal fields or in `EN` mode.

#### Scenario: Idle bar shows the mic key

- **WHEN** a normal text field is focused, voice typing is available and the content area is empty
- **THEN** the bar shows, from left to right, the mode chip, the settings control and the mic key at the far right end

#### Scenario: Mic key stays put while a word is typed

- **WHEN** the user types a word letter by letter, suggestions appear, and the user finishes the word with Space
- **THEN** the mic key is shown with the same bounds before, during and after, and directly left of it is the gear, then the suggestions arrow or an empty reserved space, then the gear or the suggestions arrow as the new content calls for

#### Scenario: Mic key stays put beside other content

- **WHEN** the content area shows a paste chip, full-stop choices, caret-word alternatives, a pending correction, English suggestions for the word at the caret, a restore chip or an emoji-only suggestion
- **THEN** the mic key has the same bounds as on the idle bar

#### Scenario: All-suggestions panel open

- **WHEN** the all-suggestions panel is open under the bar
- **THEN** the mic key keeps its place and the arrow that closes the panel is directly left of it

#### Scenario: Literal field has no mic key

- **WHEN** a password, email, URL, number or other literal field is focused
- **THEN** the bar shows the static `English` label, and in an email or link field the saved shortcuts, with no mic key and no gear

#### Scenario: English mode has no mic key

- **WHEN** the user taps the mode chip until it shows `EN`
- **THEN** the mic key is not drawn, not tappable and not exposed to accessibility, the settings control or suggestions arrow is at the far right end, and the mic key returns to the far right end when the chip shows `ने+EN` or `ने`

#### Scenario: Voice typing off leaves today's bar

- **WHEN** the "Voice typing" setting is off, or voice typing is unavailable for another reason, in a normal field
- **THEN** every slot of the bar has the bounds it has without this change

#### Scenario: Tapping the mic key

- **WHEN** the user presses and releases on the mic key
- **THEN** the voice panel opens, and a press that is dragged off the key or cancelled does nothing
