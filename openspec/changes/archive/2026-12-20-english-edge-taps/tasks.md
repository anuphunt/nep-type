## 1. Tables

- [x] 1.1 `scripts/build-key-model.py` builds the English table (held-out fifth left out, square-root count weights from `english-suggestions.tsv`, floor score for unscored words) and writes both tables into `KeyLetterModel.swift`, `res/raw/key_letter_model.bin` and `res/raw/key_letter_model_english.bin`; verify by running it and checking `git diff` shows `key_letter_model.bin` and the Nepali blob unchanged

## 2. iPhone

- [x] 2.1 `KeyLetterModel` holds one table with `nepali` and `english` instances, `KeyLetterModel+Language.swift` (keyboard target only, not the tap simulation) adds `forLanguage(_:)`, and `KeyDecoder.choose` takes the table; verify with `tools/tap-simulation/run.sh report` building
- [x] 2.2 The keyboard grid asks the controller for the table, which returns `KeyLetterModel.forLanguage(convertedSession.language)`; verify by building the app target with `xcodebuild`
- [x] 2.3 Add a decoder test to `Tests/run-core.sh`, which also compiles `KeyLetterModel.swift`, `KeyLetterModel+Language.swift` and `KeyDecoder.swift`: both tables have 18,954 entries, `forLanguage` returns the English table for English and the Nepali table for Nepali + EN and All Nepali, a centre tap types its key with either table after several word starts, and one edge tap types a different letter with each table; verify with `sh platforms/ios/Tests/run-core.sh`

## 3. Android

- [x] 3.1 `KeyLetterModel.load` loads both tables into `KeyLetterModels` with `forLanguage`, `KeyDecoder` holds no table and `choose` takes the chosen table; `KeyboardView` asks the listener for `letterModel()`, which the service answers with `forLanguage(convertedSession.language)`; verify with `./gradlew assembleDebug`
- [x] 3.2 `KeyboardLogicTest`: update `keyModelMatchesTheIphoneKeyboard` to read each Swift block after `static let nepali` and `static let english`, and check each Android file matches its block; the English table prefers an English pattern that the Nepali table does not; `forLanguage` returns the English table for English and the Nepali table for Nepali + EN and All Nepali; verify with `./gradlew testDebugUnitTest`

## 4. Simulation

- [x] 4.1 `words.py` writes `english-common` (10,000 held-out words drawn by count, fixed seed), and the report types English sets with both tables and runs the centre-tap check with both, while `tune` keeps the Nepali table; verify the English table is not worse in any English row and the Nepali rows equal the report from `origin/main`

## 5. Manual

- [ ] 5.1 Manual: on an iPhone and an Android phone, type English in English mode with quick taps near key edges and check nothing feels worse; switch to Nepali + EN and check typing feels as before
