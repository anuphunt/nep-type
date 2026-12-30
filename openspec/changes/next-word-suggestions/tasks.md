## 1. Engine

- [ ] 1.1 Add `engine/src/next_words.rs`: stored text, word rule, counting, fading, ranking and limits, with unit tests, including a new pair surviving in a full table
- [ ] 1.2 Add the `nextWords` query to `engine/src/lib.rs`, with tests in `engine/tests/suite/next_words.rs`

## 2. iPhone

- [ ] 2.1 Add `Sources/NepaliCore/NextWords.swift`: the file excluded from backup, one queue and `clear()`, with XCTests
- [ ] 2.2 Report, hold and drop pairs in `KeyboardViewController.swift`, skipping excluded fields and dropping the waiting pair when the switch is turned off
- [ ] 2.3 Show next words last in `updateBar` and write one on a tap, with a VoiceOver hint; keep the gear visible beside them, with a simulator test and a layout check on an iPhone SE simulator
- [ ] 2.4 Add the switch and the clear row to `SettingsPanel.swift`
- [ ] 2.5 Cover the spec's iPhone scenarios in `platforms/ios/Tests/SimulatorHost`

## 3. Android

- [ ] 3.1 Add `core/NextWords.kt` with the file in `noBackupFilesDir`, safe before the first unlock, with JVM tests
- [ ] 3.2 Report, hold and drop pairs in `NepTypeInputMethodService.kt`, skipping excluded fields and dropping the waiting pair when the switch is turned off
- [ ] 3.3 Add next words after paste in `BarState.kt` and write one on a tap, with a TalkBack description and `BarStateTest.kt` cases
- [ ] 3.4 Add the switch and the clear row to `SettingsPanel.kt` and `KeyboardSettings`
- [ ] 3.5 Test that no file exists after typing with the switch off or in an excluded field, and after clearing

## 4. Privacy

- [ ] 4.1 Add the phone section to `landing-page/legal-pages.mjs`, published with the first phone release that has the feature
- [ ] 4.2 Check that no analytics event, log line or word report can hold a learned word

## 5. Checks

- [ ] 5.1 Engine tests, `bash scripts/verify-accuracy.sh`, `swift test`, and the iOS and Android builds and tests pass
- [ ] 5.2 (manual) Measure the time and memory limits with a full table on a physical iPhone, its model recorded with the results, and a Samsung Galaxy F62; an emulator does not count
- [ ] 5.3 (manual) On both phones, with Full Access off on iPhone: learn a pair, tap it, send a message right after its last word, and clear
- [ ] 5.4 (manual) Check password and email fields, an Android incognito tab, an iPhone backup and an Android phone-to-phone transfer
- [ ] 5.5 (manual) The maintainer checks the store listings and data forms before the release
