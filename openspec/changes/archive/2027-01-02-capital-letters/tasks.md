## 1. Baseline

- [x] 1.1 Record main's output for every code name in the repository's source, in both Nepali modes, outside the repository

## 2. Capitals inside a word

- [x] 2.1 Read `K G J B P C`, `M`, `H`, `R` before a consonant and `GY`, with the respelled lookups
- [x] 2.2 Let a word that ends in capitals be Nepali when a common Nepali word agrees
- [x] 2.3 Read a slip as the small letters after the rules for names
- [x] 2.4 Keep names with an English and a Nepali part, and names ending in `able` or `ible`
- [x] 2.5 Offer completions for unfinished words with the new capitals
- [x] 2.6 Engine tests in `typed_signals.rs` for each scenario of the changed requirements

## 3. All capitals

- [x] 3.1 Write a run of words in capitals in Nepali when one of them is plainly Nepali, and leave it as typed otherwise, in documents and sessions
- [x] 3.2 Read a small first letter with capitals after it as Caps Lock
- [x] 3.3 Keep listed short forms before an ending in capitals
- [x] 3.4 Learn nothing from picking the capitals as typed
- [x] 3.5 Keep names, companies and headlines in capitals whole, with tests in a document and word by word
- [x] 3.6 Engine tests for each scenario, in both modes, in a document and a session

## 4. Capital first letter

- [x] 4.1 Move the matching ट, ठ, ड or ढ word to second place, with an engine test

## 5. Checks

- [x] 5.1 Compare the code names with the baseline; none may newly become Nepali
- [x] 5.2 Run the engine tests, `scripts/verify-accuracy.sh`, `swift test`, the Android unit tests and the website tests
- [x] 5.3 Measure cold lookups of words with inner capitals against main, and keep them close
- [x] 5.4 Check published article examples that use capitals against the new output

## 6. Manual

- [ ] 6.1 Manual: on an iPhone and an Android phone, type `suKa`, `tapAI`, `MERO GHAR` with Caps Lock and `Tal` at a sentence start
