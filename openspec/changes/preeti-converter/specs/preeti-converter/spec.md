# preeti-converter

## ADDED Requirements

### Requirement: Convert Preeti text to Unicode Nepali

The converter SHALL change text typed for the Preeti font into Unicode Devanagari in
logical order, with conjuncts, half letters, vowel signs, reph, nasal signs, digits and
punctuation. Text converted from Preeti SHALL be in Unicode NFC.

#### Scenario: Words and conjuncts

- **WHEN** the input is `g]kfn`, `lzIff`, `/fi6«` or `k|wfgdGqL`
- **THEN** the result is नेपाल, शिक्षा, राष्ट्र or प्रधानमन्त्री

#### Scenario: Vowel sign typed before its letter

- **WHEN** the input is `lkmNd` or `l:yltdf`
- **THEN** the result is फिल्म or स्थितिमा

#### Scenario: Vowel sign after a nasal sign

- **WHEN** the input is `;+ljwfg` or `rfFlx`
- **THEN** the result is संविधान or चाँहि

#### Scenario: Reph typed after its syllable

- **WHEN** the input is `sfo{s|d` or `cGtu{t`
- **THEN** the result is कार्यक्रम or अन्तर्गत

#### Scenario: Digits and punctuation

- **WHEN** the input is `%÷!)÷@)*!` or `d g]kfnL x'F .`
- **THEN** the result is ५/१०/२०८१ or म नेपाली हुँ ।

### Requirement: Convert characters typed with Alt codes

The converter SHALL convert every character that the Preeti font draws outside the
normal keyboard keys, and the smart quotes that Word puts in their place, as listed in
`design.md`. This SHALL work both when a character is pasted and when it is typed in the
input with its Windows Alt code. The page SHALL NOT block or change Alt key
input.

#### Scenario: Pasted Alt code characters

- **WHEN** the input is `•`, `°`, `‹`, `›`, `„`, `´`, `‰`, `¡` or `ç`
- **THEN** the result is ड्ड, ड्ढ, ङ्घ, द्र, ध्र, झ, झ्, ज्ञ् or ॐ

#### Scenario: Smart quotes from Word

- **WHEN** the input is `s’s’/` or `;”rgf`
- **THEN** the result is कुकुर or सूचना

#### Scenario: Characters that the font does not draw

- **WHEN** the input is `»` or `Œ`
- **THEN** the result is the same as the input

#### Scenario: Word with Alt code characters

- **WHEN** the input is `cË`, `/fi6«` or `ljåfg`
- **THEN** the result is अङ्ग, राष्ट्र or विद्वान

#### Scenario: Typing an Alt code

- **WHEN** a visitor on Windows holds Alt, types 0176 on the number pad and releases Alt
  in the input
- **THEN** the input shows `°` and the result shows ड्ढ

### Requirement: Never lose or damage the visitor's text

The converter SHALL NOT drop any input character without representing it in the result.
Unicode Devanagari in the input, spaces, tabs and line breaks SHALL stay as they are, and
a character with no Preeti meaning SHALL pass through unchanged. The page SHALL NOT
change the input text.

#### Scenario: Unicode Nepali mixed with Preeti

- **WHEN** the input is `किताब g]kfn`
- **THEN** the result is किताब नेपाल

#### Scenario: Hook with no letter to join

- **WHEN** the input is `am`
- **THEN** the result is बm

#### Scenario: Layout is kept

- **WHEN** the input has tabs, repeated spaces and empty lines
- **THEN** the result has the same tabs, spaces and empty lines

### Requirement: Paste, convert and copy

Each converter page SHALL have a labelled input, a labelled read-only result, a
Clear button and a Copy button. The result SHALL update when the input changes, with no
Convert button. The controls SHALL work with a
keyboard and a screen reader, and SHALL fit a 320 px wide screen without sideways
scrolling.

#### Scenario: Convert and copy

- **WHEN** the visitor pastes Preeti text and presses Copy
- **THEN** the clipboard holds the Unicode result and the page announces that it was
  copied

#### Scenario: Clipboard is blocked

- **WHEN** the browser refuses the copy
- **THEN** the result is selected and the page tells the visitor to copy it

#### Scenario: Empty input

- **WHEN** the input is empty
- **THEN** the result is empty and Copy and Clear are disabled

#### Scenario: JavaScript is off

- **WHEN** the browser does not run JavaScript
- **THEN** the page says that the converter needs JavaScript

### Requirement: Converter privacy

Conversion SHALL run in the browser. The page SHALL NOT send, save or put in the address
the input or the result, and SHALL NOT add an analytics event.

#### Scenario: No request while converting

- **WHEN** the page has loaded and the visitor pastes, converts and copies text
- **THEN** the page makes no network request and stores nothing from the text

### Requirement: Converter pages and links

The site SHALL publish the converter at `/preeti-to-unicode/` and
`/ne/preeti-to-unicode/`, both in the sitemap and linked as translations of each other.
The titles SHALL be `Preeti to Unicode – Free Online Nepali Converter | NepType` and
`प्रीतिबाट युनिकोड – निःशुल्क अनलाइन कन्भर्टर | NepType`.
The FAQ, the typing guide and the two articles about Preeti text SHALL link to it.

#### Scenario: Titles

- **WHEN** the production site is built
- **THEN** both pages exist with the titles above and are in the sitemap

#### Scenario: Links from existing pages

- **WHEN** a visitor reads the FAQ, the typing guide, the Unicode and Preeti article or the
  Google Docs font article in either language
- **THEN** the page links to the converter in that language

### Requirement: Honest page text

Each converter page SHALL say that it supports the Preeti font only, that English text in
the input is read as Preeti, and that the visitor should check the result. No public page
SHALL say that NepType cannot convert Preeti.

#### Scenario: Limits are stated

- **WHEN** a visitor opens the converter page in either language
- **THEN** the page states the three points above in that language
