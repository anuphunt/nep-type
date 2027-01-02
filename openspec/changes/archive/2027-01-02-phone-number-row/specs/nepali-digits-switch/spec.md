# nepali-digits-switch Specification

## MODIFIED Requirements

### Requirement: The switch works in both Nepali modes on computers and the website
On the website, the Mac input method and typing pad, the Windows keyboard and typing pad, and the Linux keyboard and typing pad, the "Nepali digits (१२३)" switch SHALL be available in Nepali + EN and in All Nepali. It SHALL show the choice in effect for the current mode. In English it SHALL be shown off and dimmed, SHALL NOT be changeable, and digits SHALL stay 0–9. The Windows tray menu is the exception: English on Windows is kept per app, so the tray's item SHALL always be available and SHALL show and change the choice of the keyboard's saved Nepali mode, while digits typed in an app in English stay 0–9. The iPhone and Android keyboards SHALL NOT have the switch: there the typing mode decides, as `digit-keys` says.

#### Scenario: Available in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person opens the place where the switch is shown
- **THEN** the switch is not dimmed and can be turned on

#### Scenario: Turned on in Nepali + EN
- **WHEN** the person turns the switch on in Nepali + EN and types `3 baje`
- **THEN** the text is `३ बजे`

#### Scenario: English words stay in English
- **WHEN** the switch is on in Nepali + EN and the person types `office 9 baje`
- **THEN** the text is `office ९ बजे`

#### Scenario: Applied to text already in a typing pad
- **WHEN** a typing pad or the website shows `3 बजे` in Nepali + EN and the person turns the switch on
- **THEN** the output becomes `३ बजे` and the Roman input stays `3 baje`

#### Scenario: Undo and redo of a mode change
- **WHEN** nothing is saved, the website shows `3 बजे` in Nepali + EN, and the person changes to All Nepali, undoes and then redoes
- **THEN** undo shows Nepali + EN with the switch off and `3 बजे`, and redo shows All Nepali with the switch on and `३ बजे`

#### Scenario: English
- **WHEN** the mode is English and the switch is on for both Nepali modes
- **THEN** the switch is shown off and dimmed, and `3` is typed as `3`

#### Scenario: Windows tray while an app is in English
- **WHEN** the keyboard's saved Nepali mode is Nepali + EN, an app is in English and the person turns the item on in the tray menu
- **THEN** the choice is saved as on for Nepali + EN, and `3` typed in that app stays `3`

#### Scenario: Phones
- **WHEN** the mode is Nepali + EN on iPhone or Android and the person taps `3`
- **THEN** `3` is typed, and the keyboard settings have no Nepali digits switch
