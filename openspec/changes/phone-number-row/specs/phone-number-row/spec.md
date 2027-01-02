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
- **THEN** the number row sits above the letters and shows `०–९` when Nepali digits are on, and `0–9` when they are off

#### Scenario: Traditional letters
- **WHEN** the mode is Traditional, **Number row** is on, and the letters page is shown
- **THEN** the digit row sits above the Traditional letters, and the letters page still has no second digit row

#### Scenario: Symbols page
- **WHEN** **Number row** is on and the person opens Numbers and symbols
- **THEN** the page shows its own digit row and no second number row above it

### Requirement: Number row setting
Keyboard settings on iPhone and Android SHALL offer **Number row**, stored on the device and on by default. Turning it off SHALL hide the row on the letters page and restore the keyboard height without the row. Turning it on SHALL show the row again. The choice SHALL hold after the keyboard is closed and opened, in any app. A phone held on its side SHALL hide the row even when the setting is on, except on a tablet-width screen, matching Android today.

#### Scenario: Default
- **WHEN** the person has never used **Number row**
- **THEN** the switch is on and the letters page shows the number row

#### Scenario: Turned off
- **WHEN** the person turns **Number row** off
- **THEN** the letters page has no number row and the keyboard is the height it had without the row

#### Scenario: Remembered
- **WHEN** the person turns **Number row** off and opens the keyboard in another app
- **THEN** the letters page still has no number row

#### Scenario: Phone on its side
- **WHEN** **Number row** is on and the phone is held on its side
- **THEN** the letters page has no number row

### Requirement: Number-row keys type the mode's digits
A tap on a number-row key SHALL type the same digit the symbols-page digit key in that place types in the current mode. English, Nepali + EN and literal fields SHALL type `0–9`. All Nepali SHALL type `०–९` when Nepali digits are on, and `0–9` when they are off. Traditional SHALL type `०–९`. Holding a number-row key SHALL offer the other script, except in English and literal fields. In Traditional that hold SHALL offer `0–9`.

#### Scenario: Tap in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person taps `3` in the number row
- **THEN** `3` is typed

#### Scenario: Tap in All Nepali
- **WHEN** the mode is All Nepali with Nepali digits on and the person taps the third number-row key
- **THEN** `३` is typed

#### Scenario: Tap in Traditional
- **WHEN** the mode is Traditional and the person taps the first number-row key
- **THEN** `१` is typed

#### Scenario: Hold in Nepali + EN
- **WHEN** the mode is Nepali + EN and the person holds `5` in the number row and lifts
- **THEN** `५` is typed

### Requirement: A number finishes the word being typed
Typing a number-row digit while a word is being composed SHALL write that word as its current choice, with no extra space, and then the digit. The original Roman spelling SHALL stay available until the word is committed. On iPhone, an English marked word and the following digit SHALL be written together, so the word is not replaced by the digit.

#### Scenario: After a Nepali word
- **WHEN** the mode is Nepali + EN, the person types `ghar`, then taps `2` in the number row
- **THEN** the text is `घर2`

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
