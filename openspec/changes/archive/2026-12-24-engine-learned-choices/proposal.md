## Why

When someone picks a word other than the first suggestion, what NepType learns depends on the platform, and it is all or nothing ([issue 273](https://github.com/anuphunt/nep-type/issues/273)):

- The iPhone and Android keyboards save the word on the second pick. The Mac, iPhone, Android and Windows typing pads save it after one. The Mac and Windows system keyboards do not learn.
- A saved word stays first for ever, one pick of the engine's own first word deletes it, and a full list (256 words) drops the alphabetically first key, which can be a word used every day.
- The rule is copied into `KeyboardViewController.swift`, `NepTypeInputMethodService.kt`, `LocalExperience.swift`, `LocalExperience.kt`, `shared/cpp/local_experience.hpp` and `shared/python/local_experience.py`, and the copies have drifted apart.

## What Changes

- The shared Rust engine owns learning. It keeps a small score for each Roman spelling and chosen word, and the time of the last pick.
- Old picks fade: a score halves every 90 days, so recent picks count more.
- A word moves to the top only when it clearly leads: at least 1.5 picks' worth of score and half a pick ahead of every other word. Two picks within 90 days are enough. This replaces the phones' "pending" step.
- Picking a different word lowers the other words' scores by half a pick instead of deleting them. One stray tap does not erase a word picked in the last few months, and three picks of another word replace even the strongest one.
- When the table is full (256 spellings), the spelling used least recently is dropped.
- Frontends store the table as opaque text on the device and pass it to the engine with the current time. Nothing is sent anywhere.
- The iPhone and Android keyboards and the Mac, iPhone, Android and Windows typing pads use the engine's rule. The Mac input source and the Windows keyboard learn for the first time.
- Saved spellings from earlier versions are converted on first run and keep their place.
- **BREAKING** for the C ABI: version 3 adds three `neptype_learned_*` functions. Adapters built for ABI 2 must be rebuilt with the engine, as they already are in every package.

Not in this change:

- Using the previous word as context (point 6 of the issue).
- Learning in the website pad, the Linux typing pad and the Linux IBus keyboard, which do not learn today. `shared/python/local_experience.py`, used only by a test, is left as it is.
- Learning a tap on the Roman word on the system keyboards where nothing is learned for the spelling. The phones do not learn it today, and the new keyboards follow them. A tap on the Roman word does count against a learned word. The pads keep learning it.
- Sharing one table between a platform's keyboard and its typing pad. They keep separate tables, as they keep separate saved spellings today.

## Capabilities

### New Capabilities

- `learned-word-choices`: how NepType learns from the words a person picks, when a learned word comes first, how the choices are stored, and where learning is switched off.

### Modified Capabilities

None.

## Impact

- `engine/src/learning.rs` (new), `engine/src/core.rs` (`Session` orders by learned words), `engine/src/lib.rs` (`learned` query, `learned` words on the `session` query), `engine/src/ffi.rs`.
- `shared/include/neptype_engine.h` (ABI 3), `shared/cpp/engine.hpp`, `shared/cpp/local_experience.hpp`, `shared/cpp/neptype_jni.cpp`, `shared/python/neptype_engine.py` (ABI check only).
- `Sources/NepaliCore` (`LearnedChoices`, `LocalExperience`, `InputSession`), `Sources/NepaliKeyboard`, `Sources/NepTypeInput`.
- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`, `platforms/android` (`LearnedChoices.kt`, `LocalExperience.kt`, `Engine.kt`, `NepTypeInputMethodService.kt`), `platforms/windows` (pad and TSF).
- Default ranking for a person with no learned choices does not change, so `scripts/verify-accuracy.sh` and its baseline are untouched.
