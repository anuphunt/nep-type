## 1. Engine data

- [x] 1.1 Add `stithi` → स्थिति and `paristithi` → परिस्थिति to `forms` (not `spellings`) in `engine/data/common-spelling-preferences.json`, with an `issue-352` provenance note
- [x] 1.2 Update the hash of that file in `engine/data/manifest.json` and confirm `python3 scripts/engine-data.py check` passes with the pack fingerprint unchanged

## 2. Tests

- [x] 2.1 In `engine/tests/suite/reported_words.rs`, one test for the first choice of `stithi`, `paristithi` and their forms with an ending, in both Nepali modes, with the Roman letters kept
- [x] 2.2 In the same test, the two sentences from issue 352 in both Nepali modes
- [x] 2.3 In the same test, स्तिथि and परिस्तिथि kept as choices
- [x] 2.4 In the same test, `sthiti`, `paristhiti`, their forms with an ending, `tithi` and `thiti` unchanged
- [x] 2.5 In `engine/tests/suite/completions.rs`, one test that the completions are as before the fix: `completions("sthi", 0)` is स्थित, स्थिति; `completions("paris", 0)` is परिषद्, परिसर; `completions("paristh", 0)` is परिस्थिति, पारिस्थितिक

## 3. Checks

- [x] 3.1 `cargo test --locked --release --manifest-path engine/Cargo.toml` passes
- [x] 3.2 `bash scripts/verify-accuracy.sh` passes with no fixed and no broken cases, and the baseline is left as it is
