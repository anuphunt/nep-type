# Proposal

## Why

The maintainer agreed on 2027-01-01 that the phone number row is off unless someone turns it on. With the row off, Android users can hold `q` to `p` for a digit, but iPhone users outside Traditional must open the `123` page for every digit. This change gives the iPhone letters the same holds.

## What Changes

- On iPhone, holding a letter `q` to `p` offers its digit (`q` is 1, `p` is 0) in English, Nepali + EN and All Nepali, only while the number row is off or hidden.
- Lifting without sliding types the digit under the finger: 0–9 in English and Nepali + EN, ०–९ in All Nepali. In the two Nepali modes the other script is next to it. English offers only 0–9.
- Password, email, link and number fields offer 0–9 only.
- Each of the ten letters shows its digit small in the corner, as on Android.
- VoiceOver gets each offered digit as an action on the letter.
- A slide that becomes a swipe never opens the choices, and once the choices are open the slide picks a digit instead of swiping.
- **Changed for people who press slowly:** holding one of these letters for 0.4 seconds or longer now types a digit. Today it types the letter.

Out of scope: accented letters on hold, holds on other letters, Traditional (it has its own), the number row and `123` page, a new setting, and any Android, Mac, engine or dictionary change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `digit-keys`: adds the digits a held top-row letter offers on iPhone, when they are offered, how they are written, and how they work with swiping and VoiceOver.

## Impact

- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift` and the checks in `platforms/ios/Tests/SimulatorHost/main.swift`.
- Needs the follow-up to `phone-number-row` first: row off by default, no Nepali digits setting on phones, and a tapped digit that no longer ends the word. It edits the same files, as does pull request 495.
