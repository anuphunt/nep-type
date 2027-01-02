# nepali-digits-switch Specification

## Purpose

The "Nepali digits (१२३)" switch on the website and the Mac, Windows and Linux apps: where it can be used, its default in each typing mode, how each mode's choice is saved, and which numbers it changes.
## Requirements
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

### Requirement: Each mode has its own default
Until the person makes a choice in a mode, the switch SHALL be off in Nepali + EN and on in All Nepali. Showing the switch, changing the mode and typing SHALL NOT save a choice.

#### Scenario: Nothing chosen in Nepali + EN
- **WHEN** no choice was ever made and the person types `3 baje` in Nepali + EN
- **THEN** the switch is off and the text is `3 बजे`

#### Scenario: Nothing chosen in All Nepali
- **WHEN** no choice was ever made and the person types `3 baje` in All Nepali
- **THEN** the switch is on and the text is `३ बजे`

#### Scenario: Changing mode saves nothing
- **WHEN** no choice was ever made and the person changes from Nepali + EN to All Nepali and back
- **THEN** no choice is saved for either mode

### Requirement: Each mode's choice is saved separately
Turning the switch on or off SHALL save the choice for the current mode only and SHALL NOT change the other mode's choice or default. Each choice SHALL hold after a restart or a later visit. A choice saved before this change SHALL be the All Nepali choice and SHALL NOT turn the switch on or off in Nepali + EN. On Mac, Windows and Linux the keyboard and the typing pad SHALL share both choices. When the website cannot store a choice, it SHALL hold until the page is closed.

#### Scenario: On in Nepali + EN does not change All Nepali
- **WHEN** the switch was turned off in All Nepali and the person turns it on in Nepali + EN
- **THEN** it is on in Nepali + EN and still off in All Nepali

#### Scenario: Off in All Nepali does not change Nepali + EN
- **WHEN** the switch was turned on in Nepali + EN and the person turns it off in All Nepali
- **THEN** it is off in All Nepali and still on in Nepali + EN

#### Scenario: Choice saved by an earlier version
- **WHEN** an earlier version saved the switch as on and the person opens this version in Nepali + EN
- **THEN** the switch is off in Nepali + EN and on in All Nepali

#### Scenario: Kept after a restart
- **WHEN** the person turns the switch on in Nepali + EN and restarts the app or reloads the website
- **THEN** it is on in Nepali + EN

#### Scenario: Shared with the typing pad
- **WHEN** the person turns the switch on in Nepali + EN in the keyboard's menu and then goes to the typing pad in Nepali + EN
- **THEN** the pad's switch is on

### Requirement: The same numbers change in both Nepali modes
With the switch on, a number SHALL be written with ०–९ in Nepali + EN under the same rules as in All Nepali. Digits in a word with Latin letters that is not a counting word, in an email address, in a link and in inline code SHALL stay as typed. With the switch off, every digit SHALL stay 0–9. The keyboards SHALL keep the digits as typed available wherever they offer them in All Nepali.

#### Scenario: Times, dates and decimals
- **WHEN** the switch is on in Nepali + EN and the person types `3.5`, `10:30`, `2083/08/29` or `50%`
- **THEN** the text is `३.५`, `१०:३०`, `२०८३/०८/२९` or `५०%`

#### Scenario: Digits that stay
- **WHEN** the switch is on in Nepali + EN and the person types `5kg`, `covid19`, `ram123@gmail.com`, `http://a.com/5` or `` `12` ``
- **THEN** the text is as typed

#### Scenario: Counting word
- **WHEN** the switch is on in Nepali + EN and the person types `5jana`
- **THEN** the text is `५जना`

#### Scenario: Number right after letters already in the document
- **WHEN** the switch is on in Nepali + EN, the caret is right after `covid` in the document and the person types `19` with a keyboard
- **THEN** the text is `covid19`

