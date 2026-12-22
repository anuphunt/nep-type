## Why

On the iPhone and Android keyboards, a tap near the edge between two letter keys goes to the letter that more often comes next. The table behind that choice is 85% Roman Nepali, and it is used in every mode, so in English mode edge taps lean towards Nepali letter patterns and type more wrong letters than they need to (issue #284).

## What Changes

- Build a second next-letter table from English words only, weighted by how common each word is, next to the current table.
- In English mode, the iPhone and Android keyboards settle edge taps with the English table. Nepali + EN and All Nepali keep the current table, byte for byte.
- The tap simulation reports English typing with both tables, plus a set that types common English words as often as people do, so the gain can be measured.
- No change to how taps in the middle of a key, taps on non-letter keys, or taps in literal fields are handled.

## Capabilities

### New Capabilities

- `phone-edge-taps`: how the phone keyboards decide which letter a tap near the edge between letter keys types, and which letter patterns each typing mode uses.

### Modified Capabilities

None.

## Impact

- `scripts/build-key-model.py` writes both tables, for iPhone (`KeyLetterModel.swift`) and Android (`res/raw`).
- iPhone: `KeyLetterModel.swift`, `KeyDecoder.swift`, `KeyboardViewController.swift` (the grid asks which table to use), `Tests/run-core.sh` and a new decoder test.
- Android: `KeyDecoder.kt`, `KeyboardView.kt`, `NepTypeInputMethodService.kt`, a new raw resource, `KeyboardLogicTest.kt`.
- `tools/tap-simulation`: English runs with each table and a frequency-weighted English set.
- App size grows by one 18,954-byte table per platform. No new third-party data: the English words (SCOWL) and their counts (Google Books, via `engine/data/english-suggestions.tsv`) are already in the repository with their notices.
