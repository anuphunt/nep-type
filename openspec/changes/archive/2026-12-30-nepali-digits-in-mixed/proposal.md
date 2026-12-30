## Why

In Nepali + EN the "Nepali digits (१२३)" switch is dimmed on the website, Mac, Windows and Linux, so the only way to write ०–९ there is to change to All Nepali, which also turns English words into Devanagari. Phones solved this by holding a digit key (#355, #360); computers and the website have no such gesture.

## What Changes

- The "Nepali digits (१२३)" switch can be turned on in Nepali + EN on the website, the Mac input method and typing pad, the Windows keyboard and typing pad, and the Linux keyboard and typing pad.
- It is off there until the person turns it on, so 0–9 stays the default in Nepali + EN.
- The Nepali + EN choice and the All Nepali choice are saved separately. A choice saved before this change stays the All Nepali choice.
- With it on, numbers in Nepali + EN follow the same rules as in All Nepali: `3 baje` gives `३ बजे`, while `5kg`, `covid19`, emails, links and inline code stay as typed.
- Dictated numbers on Mac and Windows follow the same choice. Voice practice, which always runs in Nepali + EN, follows the Nepali + EN choice.
- English mode keeps 0–9 and the switch stays off and dimmed there.
- iPhone and Android do not change: a held digit key types the other script, and their switch stays dimmed outside All Nepali.
- The website article that says the switch is greyed out in Nepali + EN is corrected in English and Nepali.

## Capabilities

### New Capabilities
- `nepali-digits-switch`: where the "Nepali digits (१२३)" switch applies on the website and on computers, its default in each mode, how each mode's choice is saved, and which numbers it changes.

### Modified Capabilities
- `voice-text`: digits in dictated text can be ०–९ in Nepali + EN when the frontend asks for them.
- `mac-voice-typing`: the digits flag follows the current mode's own choice instead of being off outside All Nepali.
- `windows-voice-typing`: the same for the Windows keyboard.

## Impact

- Engine: `engine/src/core.rs`, `engine/src/voice.rs`, their tests, and the flag comment in `shared/include/neptype_engine.h`. No change to the C ABI, the request format or the dictionary.
- Website: `landing-page/web-tool.mjs`, its tests and browser check, and one article.
- Mac: `Sources/NepaliCore/MacNepaliDigits.swift`, `Sources/NepTypeInput`, `Sources/NepaliKeyboard`.
- Windows: `include/nepali_digits.h`, `include/pad_document_worker.hpp`, `main.cpp`, `tsf/live_service.cpp`, `voice/practice_window.cpp`.
- Linux: `neptype_ibus/settings.py`, `neptype_ibus/engine.py`, `app.py`.
