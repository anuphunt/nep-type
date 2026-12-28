# Tasks

## 1. Evidence first

- [x] 1.1 Run the FLEURS Nepali clips whose reference contains numerals, and the
  read set of `voice-typing-core`'s mixed recordings as far as it exists, through the voice
  library, never the held-out set; record
  every spelling the model writes for a number word, a unit and a decimal, whether it
  writes `पोइन्ट`, `डबल` or English number words, and every English word that came out
  in Devanagari. If no read-set recording is available the loanword list starts from the seed
  only.
- [x] 1.2 Read how the engine treats an English word with a Nepali ending and note in the
  design whether the loanword rule could later cover फोनमा.

## 2. Data

- [x] 2.1 Write `engine/data/voice-loanwords.tsv` (MIT header): start from the 231
  reviewed pairs, drop every spelling that is also a Nepali word, has two English
  readings or is in the number vocabulary, add the spellings from 1.1 that pass review.
  Nepali spellings only.
- [x] 2.2 Write `engine/data/nepali-number-words.tsv` (MIT header): 0–99 with the
  variants seen in 1.1, the multipliers, and the decimal, blocking, unit, label, counter,
  span, joining-word, ending and lookalike lists exactly as the spec gives them. Nepali forms only.
- [x] 2.3 Compile both into the engine with `include_str!` and add the table tests to
  `cargo test`: no duplicate spelling (देखि alone is in two lists, endings and joining words), one English word per spelling, every value 0–99
  has a word, no word has two values, no word of the number table in the loanword list,
  and typing keeps every English word of the list in Latin letters.
  Confirm `python3 scripts/engine-data.py check` still passes with the manifest
  untouched.

## 3. Engine rules

- [x] 3.1 Add the flag constants to `shared/include/neptype_engine.h` and make the
  transcript processor and the composer `voice` action read them.
- [x] 3.2 Implement the number rule first in the processing order (maximal runs,
  compound grammar, unit and label patterns, digit runs, decimals, छ, endings, lookalikes,
  blocking words and the rules for partly heard numbers) with unit tests for every number scenario, including every "stays as words"
  case.
- [x] 3.3 Implement the loanword rule on the remaining words (whole words, Nepali + EN
  mode only, reviewed list only) with unit tests for every loanword scenario and for
  flags 3 on `कोठा नम्बर सात` and `पाँच मिनेट`.
- [x] 3.4 Set candidate 0 (and the composer's restore text) whenever a word changed;
  test restore for each rule and for both together, and digits in each mode with bit 2
  set and clear.

## 4. Check

- [x] 4.1 Create `evaluation/voice/normalization/cases.tsv` and `ordinary.tsv` covering
  every pattern in the design, every exclusion, छ, endings, both modes and each flag
  combination.
- [x] 4.2 Add the `unchanged` run over `ordinary.tsv` and the committed FLEURS reference
  sentences, with its committed baseline and `--update`.
- [x] 4.3 Add `scripts/verify-dictated-text.sh` and run it in the engine test job on Linux,
  which runs for pull requests that touch `engine/` or `evaluation/`. Prove the four failure
  scenarios and `--update` with unit tests of the check, which run in the same job.
- [x] 4.4 Run `bash scripts/verify-accuracy.sh` and confirm the typing baseline is
  unchanged.
- [x] 4.5 Re-run `scripts/verify-voice-accuracy.sh` with the rules in place (default
  flags), report both figures, and update `evaluation/voice/baseline.json` only if they
  improved, giving the reason in the pull request. Comparing the mixed sets waits for
  the recordings (see group 6).

## 5. Platforms

- [x] 5.1 Add the two setting names with their English and Nepali labels to
  `shared/voice/strings.json`, with their check. Storing the two settings, both on by default,
  and passing the flag bits belongs to each platform change; its scenarios ("Defaults", "A
  setting is turned off") are proved there.

## 6. Follow-ups, not part of this change

- As the read set grows (issue 362), review the English words it shows in Devanagari for
  the loanword list. The held-out set is never used for this.
- English number words in Latin letters (task 1.1 found `zero`, `one` and `three`).
- Ranges with one unit (दुई वा तीन बजे) and decimals before a multiplier (तीन दशमलव पाँच लाख).
- Compare the read and held-out scores with the rules off and on when the recordings exist:
  a gain on the read set alone means the list was fitted to it, and is reported to the maintainer.
