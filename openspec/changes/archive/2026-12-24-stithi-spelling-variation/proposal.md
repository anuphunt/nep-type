## Why

People often type स्थिति as `stithi`, with the `h` after the second `t` instead of the first. The engine then writes स्तिथि, which is not a Nepali word, and does not offer स्थिति at all (GitHub issue 352). The same happens for `paristithi` and for both words with an ending such as `ma`.

## What Changes

- `stithi` gives स्थिति first and `paristithi` gives परिस्थिति first, in Nepali + EN and in All Nepali.
- The same holds with a case ending after the word (`stithima`, `paristithiko`).
- The spelling as typed (स्तिथि, परिस्तिथि) and the Roman letters stay among the choices.
- The usual Roman spellings `sthiti` and `paristhiti` behave as before.
- Word completions stay as they were: `sthi`, `paris` and `paristh` offer the same words in the same order.
- No general rule that moves an `h` between consonants is added. The design records why, with the measurement.

## Capabilities

### New Capabilities
- `reported-spellings`: Roman spellings people reported that the engine reads as the standard Nepali word, beginning with `stithi` and `paristithi`.

### Modified Capabilities

None.

## Impact

- `engine/data/common-spelling-preferences.json`: two keys under `forms` and a provenance note.
- `engine/data/manifest.json`: the hash of that file. The dictionary pack does not change.
- `engine/tests/suite/reported_words.rs`: one test.
- `engine/tests/suite/completions.rs`: one test that the completions are unchanged.
- No engine code, no platform code, no new data source.
