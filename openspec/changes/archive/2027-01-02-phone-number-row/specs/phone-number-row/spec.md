# phone-number-row Specification

## Purpose

The optional number row above the letter keys on the iPhone and Android keyboards, the setting that shows it, and how its keys type digits.

## ADDED Requirements

### Requirement: Letter layouts show a number row
On iPhone and Android, while **Number row** is on, the letters page SHALL show a row of ten digit keys, `1` to `9` then `0`, above the letter rows. This SHALL hold in English, Nepali + EN, All Nepali and Traditional. The number and symbol pages, Traditional's extra-letters page, and Android's number keypad SHALL NOT show that extra row. Traditional's letter pages have no digit row of their own, so the number row is the only digit row there.

#### Scenario: Nepali + EN letters
- **WHEN** the mode is Nepali + EN, **Number row** is on, and the letters page is shown
- **THEN** `1` to `0` sit above `q` to `p`

#### Scenario: English letters
- **WHEN** the mode is English, **Number row** is on, and the letters page is shown
- **THEN** `1` to `0` sit above `q` to `p`

#### Scenario: All Nepali letters
- **WHEN** the mode is All Nepali, **Number row** is on, and the letters page is shown
- **THEN** the number row sits above the letters and shows `०–९`

#### Scenario: Traditional letters
- **WHEN** the mode is Traditional, **Number row** is on, and the letters page is shown
- **THEN** the digit row sits above the Traditional letters, and the letters page still has no second digit row

#### Scenario: Symbols page
- **WHEN** **Number row** is on and the person opens Numbers and symbols
- **THEN** the page shows its own digit row and no second number row above it

### Requirement: Number row setting
Keyboard settings on iPhone and Android SHALL offer **Number row**, stored on the device and off by default. A choice already saved SHALL be kept. Turning it off SHALL hide the row on the letters page and restore the keyboard height without the row. Turning it on SHALL show the row again. The choice SHALL hold after the keyboard is closed and opened, in any app. A phone held on its side SHALL hide the row even when the setting is on, except on a tablet-width screen, matching Android today.

#### Scenario: Default
- **WHEN** the person has never used **Number row**
- **THEN** the switch is off and the letters page has no number row

#### Scenario: Turned on
- **WHEN** the person turns **Number row** on
- **THEN** the letters page shows the number row

#### Scenario: Turned off again
- **WHEN** the row is on and the person turns **Number row** off
- **THEN** the letters page has no number row and the keyboard is the height it had without the row

#### Scenario: Remembered
- **WHEN** the person turns **Number row** on and opens the keyboard in another app
- **THEN** the letters page still shows the number row

#### Scenario: Phone on its side
- **WHEN** **Number row** is on and the phone is held on its side
- **THEN** the letters page has no number row, and it is back when the phone is upright again

### Requirement: Number-row keys type the mode's digits
A tap on a number-row key SHALL type the same digit the symbols-page digit key in that place types in the current mode. English, Nepali + EN and literal fields SHALL type `0–9`. All Nepali and Traditional SHALL type `०–९`. Holding a number-row key SHALL offer the same digit in the other script, except in literal fields, as `digit-keys` says for every digit key.

#### Scenario: Tap in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person taps `3` in the number row
- **THEN** `3` is typed

#### Scenario: Tap in All Nepali
- **WHEN** the mode is All Nepali and the person taps the third number-row key
- **THEN** `३` is typed

#### Scenario: Tap in Traditional
- **WHEN** the mode is Traditional and the person taps the first number-row key
- **THEN** `१` is typed

#### Scenario: Hold in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person holds `5` in the number row and lifts
- **THEN** `५` is typed

### Requirement: A tapped digit stays in the Roman word
A tap on a number-row key while a Roman word is being typed SHALL add the digit to that word, as a tap on the symbols page does, and SHALL NOT finish it. Words that mix letters and digits, such as names, file types and email addresses, SHALL stay as typed. In All Nepali the digit keys SHALL show and type `0–9` while the word being typed has Roman letters, and `०–९` again once it is finished.

#### Scenario: Digit after letters
- **WHEN** the mode is Nepali + EN and the person types `ghar`, taps `2` in the number row and then Space
- **THEN** the text is `ghar2` and a space

#### Scenario: Names and file types
- **WHEN** the mode is Nepali + EN and the person types `covid19` or `mp3` with the number row, then Space
- **THEN** the word is as typed

#### Scenario: Email address
- **WHEN** the mode is Nepali + EN and the person types `ram123@gmail.com` with the number row, then Space
- **THEN** the address is as typed

#### Scenario: All Nepali
- **WHEN** the mode is All Nepali and the person types `covid`
- **THEN** the number row shows `0–9`, `19` and Space then give `covid19` and a space, and the row shows `०–९` again

#### Scenario: After an English word
- **WHEN** the mode is English, the person types `office`, then taps `2` in the number row
- **THEN** the text is `office2`

### Requirement: Height stays usable
With **Number row** on, letter keys SHALL keep a tappable size. On Android the five rows SHALL share the extra height already used for the number row. On iPhone the keyboard SHALL grow by one key row and the letter keys SHALL keep today's size. With the setting off, height SHALL match today's keyboard. The suggestion bar and shortcuts SHALL stay above the number row.

#### Scenario: Setting off
- **WHEN** **Number row** is off
- **THEN** the keyboard height is the height without a number row

#### Scenario: Setting on
- **WHEN** **Number row** is on
- **THEN** the number row is above the letters and the suggestion bar is above the number row
