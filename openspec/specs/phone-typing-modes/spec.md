# phone-typing-modes Specification

## Purpose

The four typing modes of the iPhone and Android keyboards, English, Nepali + EN, All Nepali and Traditional: how people move between them, how the choice is kept, and how the Traditional keys type Devanagari letters directly.
## Requirements
### Requirement: Four typing modes in one cycle
The iPhone and Android keyboards SHALL have four typing modes: English, Nepali + EN, All Nepali and Traditional. In a normal text field, tapping the mode control in the top bar SHALL move to the next mode in that order, and from Traditional to English. The keys, the mode control and the label on Space SHALL change at once. The short label SHALL be `EN`, `ने+EN`, `ने` and `कख` in that order. A new install SHALL start in Nepali + EN. Entering or leaving Traditional SHALL show the letters page with Shift reset; switching between the other three modes SHALL keep the page.

#### Scenario: Full cycle
- **WHEN** the mode is English and the person taps the mode control four times
- **THEN** the modes are Nepali + EN, All Nepali, Traditional and English, in that order

#### Scenario: Traditional keys
- **WHEN** the mode changes from All Nepali to Traditional
- **THEN** the letter keys show Nepali letters, Space shows `कख`, and no Roman letter key is shown

#### Scenario: Leaving Traditional from another page
- **WHEN** the extra-letters page is open in Traditional with Shift locked before it, and the person taps the mode control
- **THEN** the mode is English and the Roman letters page shows with Shift not locked

#### Scenario: Other modes keep the page
- **WHEN** the symbols page is open in Nepali + EN and the person taps the mode control
- **THEN** the mode is All Nepali and the symbols page still shows

#### Scenario: Word being typed
- **WHEN** the person has typed `ghar` in All Nepali without a space and switches to Traditional from the top bar
- **THEN** the text holds `घर`, no word is still being composed, and the next key adds its Nepali letter after it

### Requirement: The typing mode is kept
The keyboard SHALL keep the last chosen mode across apps, fields and keyboard restarts. A password, email, link, number or phone field SHALL never show Traditional keys and SHALL NOT change the kept mode. Password, email and link fields SHALL show plain English keys; Android number and phone fields SHALL keep their numeric keypad. An unknown saved value SHALL read as Nepali + EN.

#### Scenario: Restart
- **WHEN** the mode is Traditional and the system starts the keyboard again
- **THEN** it opens in Traditional

#### Scenario: Password field
- **WHEN** the mode is Traditional and a password field is focused, and then a normal field
- **THEN** the password field has Roman keys that type plain letters, and the normal field has the Traditional keys

### Requirement: One mode picker in the settings
The keyboard settings SHALL offer the four modes in one picker, in the same order and with the same names as the top bar, with the current mode selected and every name fully readable on a 320 point (iPhone) or 320 dp (Android) wide screen. There SHALL be no separate layout setting. Choosing a mode SHALL apply it and return to the keys.

#### Scenario: Choosing Traditional
- **WHEN** the person opens the settings and taps Traditional
- **THEN** the panel closes and the Traditional keys show

#### Scenario: No layout setting
- **WHEN** the settings are open in any mode
- **THEN** there is no "Nepali layout" choice

### Requirement: Traditional types Nepali directly
In Traditional, each key SHALL write its Nepali text as final text, with no Roman conversion, suggestion, correction, completion or swipe typing. Shift SHALL show the second set of letters for one key, or until tapped again after a double tap, and SHALL never turn on by itself at the start of a sentence. Vowel signs and halant SHALL be drawn on a dotted circle that is never written. Both phones SHALL have the same letters in the same rows and columns, the same Shift letters, the same held letters and the same extra-letters page.

#### Scenario: A word
- **WHEN** the person taps न, म, स, ्, त, े
- **THEN** the text is `नमस्ते` and nothing is being composed

#### Scenario: One Shift letter
- **WHEN** the person taps Shift, then आ, then न
- **THEN** the text is `आन`

#### Scenario: Overlapping taps after Shift
- **WHEN** the person taps Shift and puts a second finger on another letter key before lifting the first
- **THEN** both keys write a letter: the first its Shift letter and the second its plain letter

#### Scenario: Start of a sentence
- **WHEN** an empty field that capitalizes sentences is focused in Traditional
- **THEN** the plain letters show, not the Shift letters

#### Scenario: Extra letters
- **WHEN** the person opens the extra-letters page from the second symbols page and taps ञ
- **THEN** the text is `ञ`

#### Scenario: Joiner
- **WHEN** the person holds ् and picks the zero-width non-joiner
- **THEN** only U+200C is written, not its label

### Requirement: Digits and full stop in Traditional
In Traditional the digit keys SHALL type ०–९ whatever an earlier version saved for Nepali digits. Holding a digit key SHALL offer its English digit. Holding one of the first ten keys of the top letter row SHALL offer that key's Nepali digit under the finger and the same English digit next to it, only while the number row is off. The full stop key on the letters page SHALL write `।` as is, following "Space before ।". On the first symbols page and the extra-letters page it SHALL show and write `.` as is, also after a Nepali word. On Android's second symbols page it SHALL stay `>`.

#### Scenario: Switch saved off
- **WHEN** an earlier version saved Nepali digits as off, the mode is Traditional and the person taps the first digit key
- **THEN** `१` is written

#### Scenario: Held digit
- **WHEN** the number row is off, the person holds the first key of the top letter row and lifts
- **THEN** `१` is written

#### Scenario: Purnabiram with a space
- **WHEN** "Space before ।" is on, the text is `घर` and the person taps `।` on the letters page
- **THEN** a no-break space and `।` are written after `घर`

#### Scenario: Full stop on the symbols page
- **WHEN** the text is `घर` and the person taps `.` in the bottom row of the first symbols page in Traditional
- **THEN** the text is `घर.`

#### Scenario: Android number row
- **WHEN** the Android number row is on in Traditional
- **THEN** it shows ०–९ above the letters, and a held top-row letter offers no digit, and holding `३` in the row types `3`

#### Scenario: iPhone number row
- **WHEN** the iPhone number row is on in Traditional
- **THEN** it shows ०–९ above the letters, a held top-row letter offers no digit, and holding `३` in the row types `3`

