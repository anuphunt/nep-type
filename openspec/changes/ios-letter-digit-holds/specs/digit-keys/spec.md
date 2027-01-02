# digit-keys Specification

## ADDED Requirements

### Requirement: A held top-row letter offers its digit on iPhone
On iPhone and iPad, in English, Nepali + EN and All Nepali, while the number row is not on screen, holding a letter `q` to `p` SHALL offer that key's digit, `1` for `q` to `9` for `o` and `0` for `p`. The digit under the finger SHALL be the one a tap on that digit key would type at that moment, on every one of these keys, including those at the edges, and SHALL stay the choice until the finger has moved at least 8 points from where it was when the choices opened. After that, sliding sideways SHALL choose between them, and sliding well away from them in any direction SHALL choose nothing. In Nepali + EN and All Nepali outside literal fields, the same digit in the other script SHALL be next to it. In English, and in password, number, phone, email and URL fields in every mode, only 0–9 SHALL be offered. While the number row is on screen these letters SHALL offer nothing when held. A tap SHALL type the letter as before. No other letter SHALL offer anything.

#### Scenario: Nepali + EN
- **WHEN** the number row is off, the mode is Nepali + EN and the person holds `e`
- **THEN** `3` is under the finger and `३` is next to it, and lifting types `3`

#### Scenario: Slide to the other script
- **WHEN** the number row is off, the mode is Nepali + EN, and the person holds `e`, slides to `३` and lifts
- **THEN** `३` is typed

#### Scenario: All Nepali
- **WHEN** the number row is off, the mode is All Nepali, no word is being typed and the person holds `e`
- **THEN** `३` is under the finger and `3` is next to it, and lifting types `३`

#### Scenario: English
- **WHEN** the number row is off, the mode is English and the person holds `e`
- **THEN** only `3` is offered, and lifting types `3`

#### Scenario: Edges
- **WHEN** the number row is off, the mode is Nepali + EN, and the person holds `q` and lifts, then holds `p` and lifts
- **THEN** `10` is typed

#### Scenario: Literal field
- **WHEN** the number row is off, the mode is All Nepali, the field is a password, email or URL field and the person holds `e`
- **THEN** only `3` is offered, and lifting types `3`

#### Scenario: Number row on
- **WHEN** the number row is on screen and the person holds `e` and lifts
- **THEN** no digit is offered and `e` is typed

#### Scenario: Number row hidden on its side
- **WHEN** **Number row** is on, the phone is held on its side, the mode is Nepali + EN and the person holds `e`
- **THEN** `3` and `३` are offered

#### Scenario: Turned while open
- **WHEN** **Number row** is on, the keyboard is open upright in Nepali + EN, and the person turns the phone on its side and back without pressing a key
- **THEN** on its side the row is gone and `q` to `p` show and offer their digits at once, and upright the row is back and they show and offer none

#### Scenario: Press beside the key
- **WHEN** the mode is Nepali + EN, the number row is off, and the person presses just past the right edge of `e` where `e` is still the key pressed, holds, moves by 1 point and lifts
- **THEN** `3` is typed

#### Scenario: Short drift before the digits open
- **WHEN** the mode is Nepali + EN, the number row is off, and the person presses `w`, drifts to either side or down by less than a swipe needs, rests until the digits open, moves by 1 point and lifts
- **THEN** `2` is typed

#### Scenario: Setting changed
- **WHEN** the person turns **Number row** on and later off again
- **THEN** the letters stop offering digits while the row shows, and offer them again after it is gone

#### Scenario: Shift
- **WHEN** the number row is off, Shift is on and the person holds `E` and lifts
- **THEN** the same digit is typed as with Shift off

#### Scenario: Finger lifted off the choices
- **WHEN** the choices are open and the person slides well away from them, also straight down with no sideways movement, and lifts
- **THEN** nothing is typed

### Requirement: A digit from a held letter is written like its digit key
On iPhone, a digit chosen from a held letter that is the one its digit key would type at that moment SHALL be written as if that digit key were tapped, and so SHALL NOT end a Roman word being typed. A digit in the other script SHALL follow "The chosen digit is written as chosen". The held letter itself SHALL NOT be typed.

#### Scenario: Digits at the end of a Roman word
- **WHEN** the mode is Nepali + EN, and the person types `covid`, holds `q` and lifts, holds `o` and lifts, then types a space
- **THEN** the text is `covid19` and a space

#### Scenario: Roman word in All Nepali
- **WHEN** the mode is All Nepali, and the person types `mp` and holds `e`
- **THEN** `3` is under the finger and `३` is next to it, and lifting leaves the word being typed as `mp3`

#### Scenario: Other script after a word
- **WHEN** the mode is Nepali + EN, and the person types `ghar`, holds `w`, slides to `२` and lifts
- **THEN** the text is `घर२`

#### Scenario: Letters typed just before the hold
- **WHEN** the mode is All Nepali, and the person types `mp` quickly and holds `e` before the letters have been converted
- **THEN** no letter is lost and the digit written is the one that was under the finger

### Requirement: A letter with a held digit shows it in the corner on iPhone
On iPhone, a letter that offers digits when held SHALL show the digit that lifting without sliding types, small in its top corner. It SHALL show no digit when it offers none. The key preview SHALL show the letter until the choices open, and then give way to them. The choices SHALL open also when **Key preview** is off.

#### Scenario: Corner in each mode
- **WHEN** the number row is off and no word is being typed
- **THEN** the `e` key shows a small `3` in English and Nepali + EN, and a small `३` in All Nepali

#### Scenario: Number row on
- **WHEN** the number row is on screen
- **THEN** no letter `q` to `p` shows a small digit

#### Scenario: Key preview
- **WHEN** the person presses `e` and keeps holding it
- **THEN** the enlarged `e` shows first and is gone when the digits open

### Requirement: Held letters and swipe typing do not mix on iPhone
On iPhone, a swipe that has started SHALL NOT open the choices of a held letter, however long it lasts. Once the choices are open, moving the finger SHALL choose between them and SHALL NOT start a swipe, draw a trail or write a swiped word.

#### Scenario: Slow swipe
- **WHEN** the number row is off, the mode is English with swipe typing on, and the person swipes `world` from `w`, taking longer than a hold
- **THEN** no digits are offered and `world` is written

#### Scenario: Slide after the digits open
- **WHEN** the number row is off, the mode is Nepali + EN with swipe typing on, and the person holds `e` until the digits open, then slides to `३` and lifts
- **THEN** `३` is typed, no trail is shown and no word is written

#### Scenario: One-handed keys
- **WHEN** the keys are at the left or the right in one-handed mode, and the person holds `q` or `p`
- **THEN** the choices are on screen with the key's own digit above the shown key, and lifting types it, also when the finger is in the space beside `p` that still counts as `p`

### Requirement: VoiceOver reaches the digits of a held letter on iPhone
On iPhone, each digit a letter offers when held SHALL be an accessibility action on that letter, named by the digit, and running it SHALL write the digit as choosing it does. Activating the letter SHALL still type the letter. A letter that offers no digit SHALL have no such action.

#### Scenario: Actions in Nepali + EN
- **WHEN** the number row is off, the mode is Nepali + EN and VoiceOver is on `e`
- **THEN** its actions are `3` and `३`, and running `३` types `३`

#### Scenario: Actions in English
- **WHEN** the number row is off and the mode is English
- **THEN** `e` has the action `3` and no Nepali digit

#### Scenario: Number row on
- **WHEN** the number row is on screen
- **THEN** `e` has no digit action
