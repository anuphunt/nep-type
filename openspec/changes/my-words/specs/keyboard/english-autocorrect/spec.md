## MODIFIED Requirements

### Requirement: Auto-correct English setting defaults on

The keyboard settings SHALL include an **Auto-correct English** switch, stored locally and on by default, applying to English and Nepali + EN modes. When off, automatic English corrections and pending/restore offers MUST NOT appear: English mode keeps its existing typed-word-centered bar with tappable suggestions and restorable typed word; Nepali + EN keeps existing Session conversion/candidates unchanged. A My words entry is a text replacement, not an automatic correction: its English phrase and restore offer in English mode SHALL NOT depend on the switch, and a word that matches an entry SHALL get no correction of the engine's own in either position of the switch, as the `my-words` capability defines.

#### Scenario: Fresh install defaults to on

- **WHEN** the person opens the keyboard settings on a fresh install with no saved switch value
- **THEN** the Auto-correct English switch is on and automatic correction is enabled

#### Scenario: Off keeps English typed word and tappable suggestions

- **WHEN** Auto-correct English is off, the person types `teh`, and presses Space in English mode
- **THEN** the text stays `teh `, the typed word is highlighted, and `the` is offered as a tappable suggestion

#### Scenario: Off preserves existing Nepali + EN behavior

- **WHEN** Auto-correct English is off, the person types `teh`, and presses Space in Nepali + EN mode
- **THEN** no English correction is applied and the existing Session conversion/candidate behavior is unchanged

#### Scenario: Turning the switch on enables automatic correction

- **WHEN** the person turns Auto-correct English on and types `teh` followed by Space in English mode
- **THEN** the text becomes `the ` with `teh` offered to restore

#### Scenario: A My words entry with the switch off

- **WHEN** Auto-correct English is off, My words has `iphone` → `iPhone`, and the person types `iphone` and presses Space in English mode
- **THEN** the text becomes `iPhone ` with `iphone` offered to restore
