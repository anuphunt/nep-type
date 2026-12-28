## ADDED Requirements

### Requirement: Space before the purnabiram is a setting
Every NepType keyboard, and the typing pads on Mac, Windows, Linux and the website, SHALL offer a setting named "Space before ।". It SHALL be off until the person turns it on, and SHALL be kept on the device across restarts. With it off, everything NepType writes and offers SHALL be as the other requirements in this spec describe. On Mac, Windows and Linux the keyboard and the typing pad SHALL use the same saved choice.

#### Scenario: New install
- **WHEN** the person has never changed the setting and types `.` after `घर` and a space on a keyboard, or types `ghar.` in a typing pad
- **THEN** the text is `घर।` with no space

#### Scenario: Turned on and kept
- **WHEN** the person turns the setting on and the keyboard is restarted
- **THEN** the setting is still on

#### Scenario: Shared on a computer
- **WHEN** the person turns the setting on in the keyboard's menu on Mac, Windows or Linux and then uses the typing pad
- **THEN** the pad writes the space too

#### Scenario: Saved value missing or damaged
- **WHEN** the saved choice cannot be read
- **THEN** the setting is off and typing works

### Requirement: What the setting writes
With "Space before ।" on, in Nepali + EN and All Nepali, a purnabiram NepType writes from a full stop, a double Space or a keyboard's `।` key, including in suggestions, SHALL have exactly one no-break space (U+00A0) before it when it follows text on its line directly or after one space. After two or more spaces, at the start of a line, or after another purnabiram, only the mark SHALL be written. This SHALL replace "no space" wherever another requirement in this spec has the purnabiram take the place of a space. Whether a full stop becomes a purnabiram SHALL NOT depend on the setting. `,`, `?`, `!`, `॥` and a short form's full stop SHALL get no added space. English mode SHALL be unaffected.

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
- **WHEN** the text before the caret is `घर` and the person taps Space twice quickly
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

### Requirement: Either mark can be chosen with the space
With the setting on, the keyboard SHALL offer both marks after a purnabiram that follows a Nepali word, or an English word closing a Nepali sentence, with no space or one space between them, and after a full stop as before. Choosing `.` SHALL also remove that space, and choosing `।` SHALL write one no-break space before it. The two choices SHALL be shown as `।` and `.`, without the space.

#### Scenario: Swap there and back
- **WHEN** the setting is on, the text before the caret is `घर ।`, and the person chooses `.` and then `।`
- **THEN** the text is `घर.` and then `घर ।`

#### Scenario: Text written without the space
- **WHEN** the setting is on and the text before the caret is `घर।`
- **THEN** both marks are offered, and choosing `.` gives `घर.`

### Requirement: The setting leaves existing text alone
Turning the setting on or off SHALL NOT change text already in an app. NepType SHALL NOT add, remove or change spaces around a purnabiram that was typed as `।` in a typing pad, pasted, or already in the text, except that a `।` typed right after a pick or dictated words in a typing pad SHALL still take the place of the space NepType added there, with the setting on or off. A typing pad's output SHALL follow the setting for the full stops in its Roman text, and changing it SHALL NOT add an undo step.

#### Scenario: Pasted Nepali text
- **WHEN** the setting is on and `म घर जान्छु। भोलि आउँछु।` is pasted into a typing pad
- **THEN** the output is the same text

#### Scenario: Purnabiram typed after a pick in a pad
- **WHEN** the setting is on, the person picks पानी for `pani` at the end of the text, which adds a space, and types `।`
- **THEN** the output is `पानी।`, as with the setting off

#### Scenario: Flipped right before a full stop
- **WHEN** the text before the caret is `घर` and a space, the person changes the setting from the keyboard's menu and then types `.`
- **THEN** the full stop is written by the new setting

#### Scenario: Flipped with text in the pad
- **WHEN** the pad holds `ghar.` and the person turns the setting on and then off
- **THEN** the output is `घर ।` and then `घर।`, the Roman text is unchanged, and undo behaves as if the setting was never touched

### Requirement: Learning ignores the space
A learned word choice SHALL be stored without the purnabiram and without the space before it.

#### Scenario: Pick with a full stop
- **WHEN** the setting is on and the person picks `पानी ।` for `pani.`
- **THEN** the learned choice for `pani` is `पानी`
