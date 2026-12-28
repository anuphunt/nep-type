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
After a purnabiram or full stop right after a Nepali word, or right after an English word that the rule above would end with a purnabiram, the keyboard SHALL offer both marks, the written one first.

#### Scenario: Swap after an English word
- **WHEN** the text before the caret is `म office।`
- **THEN** `।` and `.` are offered in that order, and choosing `.` gives `म office.` with `.` and `।` offered

#### Scenario: English only
- **WHEN** the text before the caret is `I like coffee.`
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
