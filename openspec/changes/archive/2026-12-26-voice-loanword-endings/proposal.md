# Voice typing: English words that carry a Nepali ending

## Why

The speech model often writes an English word with its Nepali ending as one Devanagari word:
`फोनको`, `फेसबुकमा`, `ल्यापटपमा`. The engine writes `फोन` as `phone`, but leaves `फोनको` alone,
so a person who chose Nepali + EN gets `phone` in one sentence and `फोनको` in the next. On the
505 read recordings this is the largest group of English words that the model heard correctly
and the engine left in Devanagari. The set scores 535 of 853 (62.7%); a release needs 70%.

## What Changes

- In Nepali + EN mode, with "English words in English" on, a word that is a listed loanword
  plus a Nepali ending is written as the English word, a space and the ending:
  `फोनको` becomes `phone को`, `फाइलहरूमा` becomes `file हरूमा`.
- An ending follows the written rule for joining: a plural (हरू, also हरु), a postposition
  (सँग, देखि, अनुसार, मार्फत, ...), a case ending (को, मा, लाई, ...) and a particle (नै, कि, ...),
  each optional and in that order. So `बैंकसँगको` becomes `bank सँगको`.
- 22 more spellings join the reviewed loanword list. Three are other spellings of listed words:
  अकाउन्ट, वाइफाई and सब्मिट. 19 come from the read sentences, which the list's rules allow:
  ब्याङ्क, चेन्ज, क्लिक, क्लाइन्ट, एरर, फिडब्याक, फ्लाइट, ज्याम, ज्वाइन, लोकेसन,
  प्रिजेन्टेसन, प्रेजेन्टेसन, रेकर्डिङ, रिसेट, स्यान्डविच, स्लाइड, स्लो, स्पिड and ट्रान्सफर. They add 17 English words and one more
  spelling of "bank". The maintainer looks over them.
- A form that is also a Nepali name or word stays as it is: `मेनुका` is not "menu का".
- This reverses one rule of `voice-text-normalization`, that a word with an ending is never
  changed. Typed text does not change: `phonema` still gives फोनमा.

Out of scope: guessing at spellings that are not in the list, words the
model misheard (`के` for "cake"), कल and other spellings that are also Nepali words, and any
change of the speech model.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `voice-text-normalization`: a listed loanword is also written in English when it carries one
  Nepali ending, with the ending kept after a space; the review rules of the list cover such forms; the example `पाँच सय एक प्लेटको` now keeps
  its number words but has `plate को`.

## Impact

- `engine/src/voice_words.rs` (the rule and its endings), `engine/data/voice-loanwords.tsv` (22 rows).
- `engine/tests/suite/voice_words.rs`, `evaluation/voice/normalization/` (cases, ordinary
  sentences, baseline) and `evaluation/voice/baseline.json`.
- No change to the C ABI, the flags, the settings, the dictionary pack, the speech model or any
  platform frontend. Every platform gets the rule with the engine.
