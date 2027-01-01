# Spec Delta

## MODIFIED Requirements

### Requirement: What the setting writes
With "Space before ।" on, in Nepali + EN and All Nepali, a purnabiram NepType writes from a full stop, a double Space with **Double-space ।** on, or a keyboard's `।` key, including in suggestions, SHALL have exactly one no-break space (U+00A0) before it when it follows text on its line directly or after one space. After two or more spaces, at the start of a line, or after another purnabiram, only the mark SHALL be written. A full stop typed on its own ("Full stop on its own") SHALL also write only the mark, since the text before it is not known then. This SHALL replace "no space" wherever another requirement in this spec has the purnabiram take the place of a space. Whether a full stop becomes a purnabiram SHALL NOT depend on the setting. `,`, `?`, `!`, `॥` and a short form's full stop SHALL get no added space. English mode SHALL be unaffected.

In the scenarios below the setting is on and the space shown before `।` in a result is a no-break space.

#### Scenario: Typed as one word
- **WHEN** the person types `ghar.` in a typing pad
- **THEN** the output is `घर ।`

#### Scenario: Space typed first in a pad
- **WHEN** the person types `ghar .` in a typing pad
- **THEN** the output is `घर ।` with one space

#### Scenario: Two spaces typed first in a pad
- **WHEN** the person types `ghar`, two spaces and `.` in a typing pad
- **THEN** the two spaces stay as typed and only the mark changes

#### Scenario: Full stop after a finished word on a keyboard
- **WHEN** the text before the caret is `घर`, or `घर` and one ordinary or no-break space, and the person types `.`
- **THEN** the text becomes `घर ।`

#### Scenario: English word ending a Nepali sentence
- **WHEN** the text before the caret is `म office ` and the person types `.`
- **THEN** the text becomes `म office ।`

#### Scenario: Picked suggestion
- **WHEN** the person types `pani`, picks पानी without writing it, and types `.`
- **THEN** the text is `पानी ।`

#### Scenario: Closing bracket or quote
- **WHEN** the person types `(ma ghar janchu.)` in a typing pad
- **THEN** the output is `(म घर जान्छु ।)`

#### Scenario: Suggestions on phones and the Mac
- **WHEN** `ghar.` is being typed on a phone or with the Mac input method
- **THEN** the first choices are `घर ।` and `घर.`, and the typed `ghar.` is still a choice

#### Scenario: Suggestions on Windows and Linux
- **WHEN** `ghar.` is being typed on Windows or Linux
- **THEN** the choices and their order are as with the setting off, except that the one ending in a purnabiram is `घर ।`

#### Scenario: Double Space on a phone
- **WHEN** **Double-space ।** is on, the text before the caret is `घर` and the person taps Space twice quickly
- **THEN** the text is `घर ।` followed by an ordinary space

#### Scenario: Purnabiram key on the iPhone
- **WHEN** the text before the caret is `घर`, or `घर` and one space, and the person taps the `।` key
- **THEN** the text is `घर ।`

#### Scenario: Purnabiram key with nothing to follow
- **WHEN** the caret is at the start of the text or a line, after two spaces, or after another purnabiram, and the person taps the `।` key
- **THEN** only `।` is written

#### Scenario: Ellipsis
- **WHEN** a desktop keyboard has just written the purnabiram for a typed full stop and the person types another `.`
- **THEN** the space as typed, if any, and the typed full stops are put back, with no added space

#### Scenario: Other marks
- **WHEN** the person types `ghar?`, `ghar!`, `ghar,` or `da. ram`
- **THEN** the output is `घर?`, `घर!`, `घर,` or `डा. राम`
