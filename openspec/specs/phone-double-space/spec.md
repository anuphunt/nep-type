# phone-double-space Specification

## Purpose

Lets a person end a sentence on the iPhone and Android keyboards by tapping Space twice, writing the Nepali full stop after Nepali text and a period after English text.

## Requirements

### Requirement: Double Space after a Nepali word
On the iPhone and Android keyboards, with **Double-space ।** on, two Space taps within half a second SHALL replace the trailing space with `।` and an ordinary space when the character before that space is a Nepali word character: a Devanagari letter or a mark that belongs to the word. "Space" here means an ordinary space or a no-break space. The mark SHALL follow **Space before ।**.

#### Scenario: Word ending in a letter
- **WHEN** the text before the caret is `घर` and a space, and the person taps Space again within half a second
- **THEN** the text is `घर। ` with an ordinary space after the purnabiram

#### Scenario: Word ending in a vowel sign
- **WHEN** the person types `namaste`, Space, and Space again within half a second
- **THEN** the text is `नमस्ते। `

#### Scenario: Word ending in virama
- **WHEN** the text before the caret is `छन्` and a space, and the person taps Space again within half a second
- **THEN** the text is `छन्। `

#### Scenario: No-break space
- **WHEN** the text before the caret is `घर` and a no-break space, and the person taps Space within half a second of the previous Space
- **THEN** the text is `घर। ` with an ordinary space after the purnabiram

### Requirement: Double Space after an English word
With **Double-space ।** on, the same two Space taps SHALL replace the trailing space with `.` and an ordinary space when the character before that space is an English letter. This applies in English, Nepali + EN, All Nepali and Traditional.

#### Scenario: English mode
- **WHEN** the mode is English, the text before the caret is `ok` and a space, and the person taps Space again within half a second
- **THEN** the text is `ok. `

#### Scenario: English word in Nepali + EN
- **WHEN** the mode is Nepali + EN, the text before the caret is `म office` and a space, and the person taps Space again within half a second
- **THEN** the text is `म office. `

### Requirement: Double Space after a closing bracket or quote
With **Double-space ।** on, when one or more closing marks stand directly before the trailing space, the character before those marks SHALL decide as the two requirements above describe: a Nepali word character writes `।`, an English letter writes `.`, and anything else keeps the second space. The closing marks are `)`, `"`, `'`, `”` and `’`. They SHALL stay as typed, with the full stop after them.

#### Scenario: Nepali word in brackets
- **WHEN** the text before the caret is `(घर)` and a space, and the person taps Space again within half a second
- **THEN** the text is `(घर)। `

#### Scenario: Quoted English word
- **WHEN** the text before the caret is `"ok"` and a space, and the person taps Space again within half a second
- **THEN** the text is `"ok". `

#### Scenario: Several closing marks
- **WHEN** the text before the caret is `("घर")` and a space, and the person taps Space again within half a second
- **THEN** the text is `("घर")। `

#### Scenario: No letter before the closing mark
- **WHEN** the text before the caret is `(5)`, `घर।"` or `घर "` and a space, and the person taps Space again within half a second
- **THEN** a second space is written and no full stop is added

### Requirement: Double Space after an automatic correction
In English and Nepali + EN, when the first Space replaces an English word with its automatic correction, that Space SHALL count as a Space tap and the next Space SHALL NOT be swallowed. With **Double-space ।** on, a second Space within half a second SHALL write `.` and an ordinary space after the corrected word, and SHALL end the offer to restore the typed word. Otherwise the second Space SHALL write a space.

#### Scenario: Corrected word
- **WHEN** **Auto-correct English** is on and the person types `teh`, Space, and Space again within half a second
- **THEN** the first Space writes `the ` and the second makes it `the. `

#### Scenario: Delete after it
- **WHEN** the text has just become `the. ` this way and the person taps Delete
- **THEN** the text is `the.`

#### Scenario: Slow second tap or setting off
- **WHEN** the first Space wrote `the `, and the second comes after more than half a second or **Double-space ।** is off
- **THEN** the text is `the` and two spaces

### Requirement: Where double Space stays a space
The second Space SHALL stay a space when **Double-space ।** is off, the field types plain letters, the two taps are more than half a second apart, there is no space before the caret, or the character before that space is a digit, a danda, punctuation other than a closing mark, another space, or missing. It SHALL also stay a space after closing marks that do not directly follow a letter ("Double Space after a closing bracket or quote"). A Roman word still being composed SHALL be committed with its space on the first Space; the second Space then uses the finished word.

#### Scenario: Setting off
- **WHEN** **Double-space ।** is off, the text before the caret is `घर` and a space, and the person taps Space again within half a second
- **THEN** the text is `घर` and two spaces

#### Scenario: After a number
- **WHEN** the text before the caret is `३` or `5` and a space, and the person taps Space again within half a second
- **THEN** a second space is written and no full stop is added

#### Scenario: After punctuation or at the start
- **WHEN** the caret is at the start of the text, after two spaces, or after `।`, `.`, `,` or `(` and a space, and the person taps Space again within half a second
- **THEN** a second space is written

#### Scenario: Slow second tap
- **WHEN** the text before the caret is `घर` and a space, and the person taps Space again after more than half a second
- **THEN** a second space is written

#### Scenario: Pending Roman word
- **WHEN** the person types `namaste` with no space and then taps Space twice within half a second
- **THEN** the first Space writes `नमस्ते` and a space, and the second writes `नमस्ते। `

#### Scenario: Literal field
- **WHEN** a password, email, link or number field is focused and the person taps Space twice within half a second after a word
- **THEN** two spaces are written

### Requirement: A swallowed suggestion Space counts as a tap
When a suggestion has written a word and a space, the next Space tap on the iPhone and Android keyboards SHALL be swallowed and SHALL count as a Space tap. With **Double-space ।** on, one further Space within half a second SHALL then convert as the double-Space requirements above describe.

#### Scenario: After a Nepali suggestion
- **WHEN** the person taps a suggestion that writes `घर` and a space, then taps Space, then taps Space again within half a second
- **THEN** the first of those Space taps is swallowed and the text is `घर। `

#### Scenario: After an English suggestion
- **WHEN** the mode is English, the person taps a suggestion that writes `ok` and a space, then taps Space, then taps Space again within half a second
- **THEN** the first of those Space taps is swallowed and the text is `ok. `

#### Scenario: After a tapped correction
- **WHEN** **Auto-correct English** is on, the person types `teh`, taps the suggestion `the`, which writes `the `, then taps Space, then taps Space again within half a second
- **THEN** the first of those Space taps is swallowed and the text is `the. `

### Requirement: Double-space । is a setting
Both phone keyboards SHALL offer a setting named **Double-space ।**. It SHALL be on until the person turns it off, and SHALL be kept on the device across restarts. A missing or unreadable saved value SHALL read as on.

#### Scenario: New install
- **WHEN** the person has never changed the setting, the text before the caret is `घर` and a space, and the person taps Space again within half a second
- **THEN** the text is `घर। `

#### Scenario: Turned off and kept
- **WHEN** the person turns the setting off and the keyboard is restarted
- **THEN** the setting is still off
