# full-stop Specification

## Purpose
Defines what a full stop typed on a NepType keyboard becomes after text that is already written, and how punctuation treats a suggestion the person has picked but not yet written.

## Requirements

### Requirement: Full stop after a finished Nepali word
In Nepali + EN and All Nepali, a full stop typed right after a finished Nepali word, or after that word and one space, SHALL be written as the purnabiram, or as a full stop after a Nepali short form. The mark SHALL take the place of the space. In every requirement here, "space" means an ordinary space or a no-break space (U+00A0). In English mode the full stop SHALL stay as typed.

#### Scenario: Ordinary space
- **WHEN** the text before the caret is `घर` and an ordinary space, and the person types `.`
- **THEN** the text becomes `घर।`

#### Scenario: No-break space in a web editor
- **WHEN** the text before the caret is `घर` and a no-break space, and the person types `.`
- **THEN** the text becomes `घर।`

#### Scenario: Short form
- **WHEN** the text before the caret is `डा` and a no-break space, and the person types `.`
- **THEN** the text becomes `डा.`

#### Scenario: Two spaces
- **WHEN** two spaces of either kind follow the word and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: An ellipsis puts the space back
- **WHEN** a desktop keyboard has just replaced a space with the purnabiram and the person types another `.`
- **THEN** the same kind of space and the typed full stops are put back

### Requirement: Full stop after an English word in a Nepali sentence
In Nepali + EN and All Nepali, a full stop typed after an English word and one space SHALL be written as the purnabiram in place of the space when the same sentence has a Nepali word earlier in the text the keyboard reads before the caret.

#### Scenario: Nepali sentence ending in English
- **WHEN** the text before the caret is `म office ` and the person types `.`
- **THEN** the text becomes `म office।`

#### Scenario: English word and a no-break space
- **WHEN** the text before the caret is `म office` and a no-break space, and the person types `.`
- **THEN** the text becomes `म office।`

#### Scenario: Suggestion tapped on a phone
- **WHEN** the person taps `office` after `म `, which writes the word and a space, and then types `.`
- **THEN** the text becomes `म office।`

### Requirement: Where the full stop after an English word stays
After an English word the full stop SHALL stay as typed in any of these cases: the sentence has no Nepali word, no space follows the word, the last token is not made only of English letters (after optional opening quotes or brackets), the word is an English abbreviation the engine knows or one it keeps as typed for its inner capital (iPhone), or the caret is inside inline code.

#### Scenario: English sentence
- **WHEN** the text before the caret is `I like coffee ` and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: No space, as in a web address
- **WHEN** the text before the caret is `म google` with nothing being composed, and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: Abbreviation and inner capital
- **WHEN** the text before the caret is `म Dr ` or `म iPhone ` and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: Inline code
- **WHEN** an opening backtick on the caret's line has no closing one and the person types `.` after an English word and a space
- **THEN** the full stop stays as typed

### Requirement: Where a sentence starts
For the English word rules, a sentence SHALL start after a purnabiram, `?`, `!`, a line break, or a full stop followed by a space. A full stop that belongs to a Nepali short form or an English abbreviation SHALL NOT end the sentence.

#### Scenario: English sentence after a Nepali one
- **WHEN** the text before the caret is `म घर गएँ। I like coffee ` and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: Full stop and a no-break space
- **WHEN** the text before the caret is `घर.`, a no-break space and `I like coffee `, and the person types `.`
- **THEN** the full stop stays as typed

#### Scenario: Short form inside the sentence
- **WHEN** the text before the caret is `वि.सं. office ` and the person types `.`
- **THEN** the text becomes `वि.सं. office।`

### Requirement: Full stop on its own
In Nepali + EN and All Nepali, a full stop that starts a new token, with no word being composed and no earlier rule writing a mark, SHALL offer `।` first and `.` second. Space SHALL write the one selected. In the requirements here, "stays as typed" means the full stop is not written as a mark at once and does not replace a space; it still offers both. Characters typed after it SHALL put the typed full stop back. Inside inline code only `.` SHALL be offered.

#### Scenario: Nothing before it
- **WHEN** the field is empty and the person types `.`, then Space
- **THEN** `।` and `.` are offered in that order, and the text is `। `

#### Scenario: Full stop picked
- **WHEN** the person types `.` on its own, picks `.`, then Space
- **THEN** the text is `. `

#### Scenario: More typed after it
- **WHEN** the person types `...` or `.5`, then Space
- **THEN** the text is written as typed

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

### Requirement: Punctuation keeps a picked suggestion
When the person has picked a suggestion that is neither the default one nor the letters or digits as typed, and it is still being composed, typing `.`, `,`, `?`, `!`, `;`, `:` or `)` SHALL keep the picked word. A full stop SHALL then become the mark it would become after that finished word and its space. The other marks SHALL follow the word as typed. A letter typed after a pick SHALL still continue the Roman word.

#### Scenario: Full stop after a pick
- **WHEN** the person types `pani`, picks पानी without writing it, and types `.`, then Space
- **THEN** the text is `पानी। `

#### Scenario: Comma after a pick
- **WHEN** the person types `pani`, picks पानी and types `,`, then Space
- **THEN** the text is `पानी, `

#### Scenario: The app does not share its text
- **WHEN** a pick is followed by `.` in an app that does not report the text before the caret
- **THEN** the picked word is kept, and a Nepali word still gets the purnabiram

#### Scenario: Space before suggestions arrive on Linux
- **WHEN** a pick is followed by `.` and then Space before the suggestions for the new text arrive
- **THEN** the picked word is written with the typed full stop, not the Roman word

#### Scenario: No pick
- **WHEN** the person types `ghar.` without picking a suggestion, then Space
- **THEN** the text is as it was before this change: `घर। ` on every keyboard but Linux, which writes `ghar. `

### Requirement: A joined word is left as before
A picked choice that joins the typed letters to the word after the caret SHALL behave on punctuation as it did before this change, and the word after the caret SHALL NOT be duplicated.

#### Scenario: Joined word
- **WHEN** the person types `m` right before `aile`, picks the choice that reads both as मैले, and types `.`
- **THEN** the text and choices are as they were before this change, and `aile` is not duplicated

### Requirement: A pick of the typed text stays one token
When the person has picked the letters or digits exactly as typed, typing one of those marks SHALL add it to the same token and keep the typed text as the choice. Later letters or digits SHALL continue that token.

#### Scenario: Web address
- **WHEN** the text is `म `, the person types `google`, picks it as typed, and types `.com`, then Space
- **THEN** the text is `म google.com `

#### Scenario: Decimal number
- **WHEN** Nepali digits are on and the person types `10`, picks it as typed, and types `.5`
- **THEN** `10.5` is still one token, and `10.5` with the typed digits is one of its choices

#### Scenario: Word as typed
- **WHEN** the person types `pani`, picks it as typed, and types `.`, then Space
- **THEN** the text is `pani. `

### Requirement: Sentence state after a written mark
Where a keyboard remembers whether the sentence has a Nepali word, a purnabiram, `?` or `!` it writes after a finished or picked word SHALL clear that memory. After a picked word, `,`, `;`, `:`, `)` and a short form's full stop SHALL keep it.

#### Scenario: English sentence after a purnabiram
- **WHEN** the person taps `office` after `म `, types `.`, and then types ` I like coffee.` and Space
- **THEN** the text ends with `coffee. `

#### Scenario: Comma inside a sentence
- **WHEN** the person types `pani`, picks पानी, types `,` and Space, and then types `office.` and Space
- **THEN** the text is `पानी, office। `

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
