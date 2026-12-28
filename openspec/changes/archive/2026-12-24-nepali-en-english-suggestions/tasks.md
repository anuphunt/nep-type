# Tasks

## 1. Shared Rust engine

- [x] 1.1 Add optional `nepaliEnglish` to `english::Suggestions` (serialized only when not empty) and fill it in `suggestions_with` per design D1; unit tests in `engine/src/english.rs` prove it is `it's` for `its`, `ma its` and a second line after Devanagari, `we'll` for `well`, `we're` for `were`, `It's` for `Its`; empty for `pani`, `sita`, `khaen`, `ghamle`, `hel`, `wrold`; empty for `nepal`, `kathmandu`, `thats` and `ram r`, which have a same-letters form but are written in Devanagari (while `r` alone gives `are`); empty for `the`, `sun`, `ka`, `me`, `to`, `par`, `time`, `line`, `her`, `we`, `office`, `hello` although they have suggestions; empty with a correction (`teh`, `im`, `dont`); and empty in modes 1 and 2.
- [x] 1.3 Accept the optional `written` request field (`english::suggestions_for`) and let it alone decide rule 3 when given; unit tests prove `hello, london` names `London` with `written: london` and nothing with `written: लन्डन`, that `its` with `written: इट्स` names nothing, and that without the field a five-word line such as `sita where aama call christmas` names nothing.
- [x] 1.2 Extend `engine/tests/suite/english_suggestions.rs` to check the JSON operation returns `nepaliEnglish: ["it's"]` for `its` in mode 0 and omits the key for `pani`, `the`, `teh` and for modes 1 and 2.

## 2. Swift adapter and iPhone keyboard

- [x] 2.1 Decode `nepaliEnglish` into `EnglishWord` in `Sources/NepaliCore/Transliterator.swift` (default empty); an XCTest in `Tests/NepaliCoreTests/EnglishSuggestionsTests.swift` checks `its` in Nepali + EN mode decodes `["it's"]` and `pani` and English mode decode empty.
- [x] 2.2 Add pure helpers to `platforms/ios/NepTypeKeyboard/Completions.swift` for the offered words, the first page, the Nepali-only next pages and the page count (design D2); the simulator host checks cover order, duplicates, counts and a highlighted Nepali spelling keeping the middle slot.
- [x] 2.5 Send the session's first candidate as `written` from `englishLookup` in Nepali + EN (and key the lookup cache on it); a simulator host check types `hello,` then `london` and expects no `London` slot when the session's first choice is Devanagari.
- [x] 2.3 In `KeyboardViewController.swift` keep the Nepali + EN lookup when it has `nepaliEnglish`, and use the helpers for the bar, paging and All suggestions when the lookup word equals the composing Roman word and no correction is pending; tapping the suggestion goes through `chooseNepaliEnglish`.
- [x] 2.4 Simulator host checks in `platforms/ios/Tests/SimulatorHost/main.swift`: `its` in Nepali + EN shows `it's` in the third slot with `its` highlighted; Space writes `its `; tapping `it's` writes `it's ` and the restore chip brings back `its`; the next page shows no English suggestion and Space there writes the selected Nepali choice; All suggestions starts `its`, `it's`; `well` and `were` offer `we'll` and `we're` and Space keeps them; `pani`, `sita`, `khaen`, `hel`, `the`, `time`, `office` show no English guess; Auto-correct English off, an autocorrection-off field and All Nepali show no English slot; `teh` keeps the pending layout.

## 3. Android adapter and keyboard

- [x] 3.1 Decode `nepaliEnglish` into `EnglishWord` in `core/Engine.kt` (default empty); extend `EnglishSuggestionsJsonTest` for present, absent and null keys.
- [x] 3.2 Add pure helpers to `ime/EnglishAutocorrect.kt` for the offered words, the first page, the Nepali-only next pages and the page count (design D2); JVM tests in `EnglishAutocorrectTest` cover order, duplicates, counts, a highlighted Nepali spelling keeping the middle slot, the All suggestions order, and that a correction, a lookup for other letters or a composition with a leading bracket gives no English slot.
- [x] 3.4 Send the session's first candidate as `written` from `updateEnglishWord` in Nepali + EN; `EnglishSuggestionsJsonTest` checks the request carries it only when given.
- [x] 3.3 Wire `NepTypeInputMethodService.kt`: bar, paging, selected word and All suggestions use the helpers when no correction is pending or paged; taps go through the existing `chooseNepaliEnglish`.

## 4. Checks

- [x] 4.1 `cargo test --locked --release --manifest-path engine/Cargo.toml`, `bash scripts/verify-accuracy.sh` (baseline unchanged) and `python3 evaluation/english-autocorrect/verify.py` pass.
- [ ] 4.2 `swift test`, the iPhone simulator host checks and the iOS build pass; Android `testDebugUnitTest` and `assembleDebug` pass.

## 5. Manual checks

- [ ] 5.1 On an iPhone simulator (small and large screen) type `its` in Nepali + EN and confirm `it's` is one tap; take before and after screenshots.
- [ ] 5.2 On an Android emulator type `its` in Nepali + EN and confirm `it's` is one tap; take before and after screenshots.
