# Tasks

## 1. The rule

- [x] 1.1 In `engine/src/voice_words.rs`, look a word up whole and then without an ending built from the spec's four parts in order (constants), and write the English word, a space and the ending as it was said; leave the exceptions, held in a constant (मेनुका), as they are, alone or with an ending
- [x] 1.2 Add अकाउन्ट, वाइफाई, सब्मिट and the 19 spellings of design.md Decision 5 to `engine/data/voice-loanwords.tsv`, and say in its header that a spelling which forms another Nepali word or name with an ending is left out, or that form is made an exception

## 2. Tests on text

- [x] 2.1 `cases.tsv`: change the results of `फोनमा`, `प्रोजेक्टको` and `पाँच सय एक प्लेटको`; the last one also with flags 2, where nothing changes
- [x] 2.2 `cases.tsv`: add `मेनुको`, `मेनुकानै`, a plural, a plural with an ending, मै, कै and अघि, बैंकसँगको, टिमहरूबीचको, फिल्महरुमा, फोननै and फोनकि, two case endings in a row that stay, `बैङ्कक` and `बैंकक` that stay, `अफिसर`, `कलको` and `स्कुलमा` that stay, an ending word after a number, and `फोनको` with flags 0 and 2 and in All Nepali and English mode
- [x] 2.3 `ordinary.tsv`: remove `फोनमा कुरा गरौँला` and `अफिसको काम सकियो`, which now change, and add ordinary sentences with कलको, स्कुलमा and जिम्मा, and `मेनुका दिदी आउनुभयो`
- [x] 2.4 `engine/tests/suite/voice_words.rs`: every listed spelling with every ending gives its English word, a space and that ending, except the exceptions, which stay, alone and with an ending; no form is a listed spelling or a number-table word; every ending of `fallback::ending_forms()` is accepted
- [x] 2.5 `engine/tests/suite/voice_words.rs`: typing `phone ko` gives `phone को` in Nepali + EN mode, the same text as dictating `फोनको`
- [x] 2.6 Run `bash scripts/verify-dictated-text.sh --update` and check that only `ड्राइभरको` and `कार्डहरू` were added to `baseline.tsv`

## 3. Checks

- [x] 3.1 Run the engine tests, `bash scripts/verify-dictated-text.sh`, `bash scripts/verify-accuracy.sh` (typing unchanged) and `python3 scripts/engine-data.py check`

## 4. The private recordings, on the maintainer's Mac

- [x] 4.1 Run `bash scripts/verify-voice-accuracy.sh`, compare with the figures in design.md, then run it with `--update` for the intended gain

## 5. Manual

- [x] 5.1 The maintainer looks over the 22 new spellings
