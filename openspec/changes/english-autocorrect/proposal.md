# Proposal

## Why

People using NepType as their everyday phone keyboard still have to fix English typos by hand. English mode offers completions and spelling choices but never corrects a word on Space, and Nepali + EN keeps recognized English words without fixing a misspelled one. Issue #261 asks for cautious automatic English spelling correction in both modes, with the typed word always one tap away.

## What Changes

- The shared Rust engine identifies safe automatic corrections for the English word at the caret in **English** and **Nepali + EN** modes, using the existing English word list and ranking. It keeps existing suggestions and exposes whether the best choice is safe to apply automatically.
- Automatic correction applies only at a word boundary: Space, Return, and closing punctuation (`, . ! ? ; : )`). Typing mid-word never rewrites text. On iPhone and Android the current word stays uncommitted (marked or composing text) and the correction plus boundary stays in that owned span or commits as one host edit; previously committed text is never rewritten automatically.
- Phone suggestion bars show the pending correction as the word Space will write while keeping the typed word as an explicit one-tap choice. If no correction is safe or the correction is suppressed for the session, the typed word stays the highlighted middle choice and the engine's fix remains only a tappable suggestion.
- When a correction is applied, the original typed word is stored and offered as a one-tap restore choice while the keyboard's owned word span remains intact with the caret at the corrected word, including a trailing space, punctuation, or newline. Tapping it restores the typed word through that owned span (without the space after Space, preserving punctuation/newline otherwise) and suppresses that automatic correction for the rest of the session; editing the word clears the offer and host loss of the span fails closed without rewriting committed text.
- The decision stays conservative: real English words, completions, shorthand, acronyms, mixed-case identifiers, likely names, and ambiguous slips are not changed automatically. Protected fields (including autocorrection/suggestions-off fields), literal input, URLs, emails, code, paths, numbers, emoji, and existing Devanagari are left alone. **All Nepali** mode never applies English autocorrection.
- No new model, word list, network access, or third-party data is added. Desktop pads and system keyboards are not changed by this change.

## Capabilities

### New Capabilities

- `keyboard/english-autocorrect`: cautious automatic spelling correction for English words on the iPhone and Android keyboards, including Nepali + EN disambiguation and one-tap restore of the typed word.

### Modified Capabilities

None.

## Impact

- `engine/src/english.rs` and the engine JSON operation(s) it exposes.
- `Sources/NepaliCore/Transliterator.swift` and `platforms/android/app/src/main/java/app/neptype/keyboard/core/Engine.kt` adapters.
- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`, `platforms/ios/NepTypeKeyboard/Completions.swift`, and `platforms/ios/Tests/SimulatorHost/main.swift`.
- `platforms/android/app/src/main/java/app/neptype/keyboard/ime/NepTypeInputMethodService.kt`, `platforms/android/app/src/main/java/app/neptype/keyboard/ime/Completions.kt`, and Android JVM tests.
- Existing English suggestion tests that expect the typed word to be the default Space choice will change for safely correctable typos.
