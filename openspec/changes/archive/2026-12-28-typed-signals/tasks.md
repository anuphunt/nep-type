## 1. Capitals

- [x] 1.1 Add `engine/src/signals.rs` with the capital rules: which words are literal, agreement, reordering and the built reading
- [x] 1.2 Use it in `keeps_inner_capital`, `candidates`, `context_until` and `completions`
- [x] 1.3 Engine tests: capitals first, built words, other capitals, first capital, names and code, unfinished words, sentences, unchanged lowercase words

## 2. Learned words

- [x] 2.1 Form the learned key by the shape of the word (engine table, session and composer)
- [x] 2.2 Form the same key in `LearnedChoices.swift`, `Composer.swift`, `LearnedChoices.kt`, `Engine.kt` and `platforms/windows/include/learned_store.h`
- [x] 2.3 Engine tests for the new scenarios, and one Swift, one Kotlin and one C++ test (`learned_store_test.cpp`) that a word learned for a spelling with a capital is found and can be undone

## 3. Marks, pairs and numbers

- [x] 3.1 Split pairs of sure Nepali words and numbers with counting words in `tokens`; keep paths and names after `@`; let the digits of a counting word follow the digit setting in `nepali_digit_positions` and `Session::composing_text`
- [x] 3.2 Accept the longer mark lists in `Session::parts` and `learning::word_parts` from one list, and joined text in `Session` with the earlier part kept as shown
- [x] 3.3 Engine tests: marks, pairs, kept addresses and code, counting words, digits in All Nepali, that a document and a session agree, picks learned through marks, and a pick and a learned word kept before a mark; update the `3baje` case in `digit_keys.rs`, and drop `gAaDi` and `gAdI` from the kept text in `vehicle_spelling.rs`

## 4. Short forms and units

- [x] 4.1 Keep short forms and names before a Nepali ending
- [x] 4.2 Keep units after a number, `Rs`, and consonant-only words that spell nothing; remember a committed number in `Session`
- [x] 4.3 Engine tests for both modes and for a keyboard session

## 5. Spellings

- [x] 5.1 Add the respelling rules (`gny`, `r`, `nch`, stretched vowels) and ॐ
- [x] 5.2 Put a more common exact reading first, make `chin` चीन (update `nepali_words_that_look_english_come_first_in_nepali` in `mixed_english.rs`), and decide `chori` by its neighbours
- [x] 5.3 Keep a pick when an ending or a mark is added
- [x] 5.4 Engine tests for each rule and for the words that stay

## 6. Checks

- [x] 6.1 Compare first choices before and after for the common trusted words typed plainly, and read every change
- [x] 6.2 Correct the published article examples whose output changes
- [x] 6.3 Run the engine tests, `scripts/verify-accuracy.sh`, the conformance and safety corpora, `swift test`, the Android unit tests and the website tests

## 7. Manual

- [ ] 7.1 Manual: on an iPhone and an Android phone, type `gaNe`, `"ramro"`, `dai-bhai`, `ATMma` and `10 km`, and confirm the text in a chat app
