## MODIFIED Requirements

### Requirement: Persistent mode chip in normal fields

In non-literal fields the left side SHALL show a compact, tappable mode chip with the
short mode label (`EN`, `ने+EN`, `ने` or `कख`) and the swap indicator at all times,
regardless of whether the content area is empty, shows suggestions or shows a paste
chip.

#### Scenario: Mode chip stays fixed across content changes

- **WHEN** the user is idle, starts typing to show suggestions, and returns to idle
- **THEN** the mode chip remains at the left with the same compact label while only the content area changes

#### Scenario: Tapping mode chip cycles modes

- **WHEN** the user taps the mode chip in a normal field
- **THEN** the typing mode advances to the next of English, Nepali + EN, All Nepali and Traditional, then English again, and the chip label and space indicator update immediately

#### Scenario: Full mode name is not the persistent bar title

- **WHEN** the bar is idle in a normal field
- **THEN** the bar does not switch to a centred full mode title and no visible mode-name popup appears; TalkBack announces the full mode name on a mode change and Keyboard settings shows the current mode
