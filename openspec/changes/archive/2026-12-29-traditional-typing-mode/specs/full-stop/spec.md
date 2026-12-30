## MODIFIED Requirements

### Requirement: Either mark can be chosen
After a purnabiram or full stop right after a Nepali word, or right after an English word that the rule above would end with a purnabiram, the keyboard SHALL offer both marks, the written one first. In the Traditional typing mode on iPhone and Android it SHALL offer neither.

#### Scenario: Swap after an English word
- **WHEN** the text before the caret is `म office।`
- **THEN** `।` and `.` are offered in that order, and choosing `.` gives `म office.` with `.` and `।` offered

#### Scenario: English only
- **WHEN** the text before the caret is `I like coffee.`
- **THEN** no marks are offered

#### Scenario: Traditional
- **WHEN** the mode is Traditional and the text before the caret is `घर।`
- **THEN** no marks are offered
