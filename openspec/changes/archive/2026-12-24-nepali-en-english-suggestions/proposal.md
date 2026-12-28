# Proposal

## Why

In Nepali + EN, typing `its` to write `it's` shows no `it's` to tap (issue #354). English mode offers `it's` for `its`, `we'll` for `well` and `we're` for `were`, but the Nepali + EN bar shows English choices only while an automatic correction is pending (`teh` → `the`). The engine already returns these suggestions in Nepali + EN; it also returns English guesses for Roman Nepali and shared words (`pani` → `panic`, `the` → `they`, `sun` → `Sunday`), so the phone bars leave all of them out.

## What Changes

- The shared Rust engine names, for a Nepali + EN lookup, the suggestions that belong in that mode's bar: the `englishSuggestions` response gains an optional `nepaliEnglish` list. It holds only other ways to write the typed letters (`its` → `it's`, `well` → `we'll`, `were` → `we're`, `cant` → `can't`, `monday` → `Monday`), and only for a word with no automatic correction that Nepali + EN itself keeps in English letters. The keyboards tell the engine what their Nepali + EN session writes for the word (new optional request field `written`), so the engine judges "keeps it in English letters" from the same context the bar uses. The rest of a word (`office` → `officer`) and near words (`the` → `they`) are never in it, and words Nepali + EN writes in Devanagari (`pani`, `sita`, `khaen`, `hel`) never get it.
- When the list is not empty, the iPhone and Android Nepali + EN bars show its first word in the third slot of the first page. The typed word and the highlighted choice Space writes stay as they are today. The Nepali choice that slot showed moves to the next page; next pages hold Nepali choices only. The All suggestions list shows the typed word, the English suggestions, then the Nepali choices.
- Tapping the English suggestion writes it with a space and offers the typed word back with one tap, through the same owned-span path as a tapped pending correction.
- Nothing new is corrected automatically: Space, Return and punctuation write exactly what they write today, on every page.
- The slot follows the **Auto-correct English** switch and the same field rules as the pending correction: off, protected fields and suggestions-off fields keep today's Nepali + EN bar. All Nepali and English modes are unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `keyboard/english-autocorrect`: the Nepali + EN bar also offers another way to write a word that stays English, without any new automatic correction.

## Impact

- `engine/src/english.rs` (`Suggestions`, `suggestions_with`) and `engine/tests/suite/english_suggestions.rs`.
- `Sources/NepaliCore/Transliterator.swift` (`EnglishWord`), `Tests/NepaliCoreTests/EnglishSuggestionsTests.swift`.
- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`, `Completions.swift`, `platforms/ios/Tests/SimulatorHost/main.swift`.
- `platforms/android/app/src/main/java/app/neptype/keyboard/core/Engine.kt`, `ime/EnglishAutocorrect.kt`, `ime/NepTypeInputMethodService.kt` and their JVM tests.
- No dictionary data, accuracy baseline, digit keys or settings screens change.
