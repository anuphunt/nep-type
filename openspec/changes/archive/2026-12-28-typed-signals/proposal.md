## Why

People type some things on purpose that the engine drops. A capital N in `gaNe` means ण, but the word is lowercased before every lookup, so गणे is never offered (issue #393). The same happens to quotes and hyphens around a word, short forms with a Nepali ending (`ATMma` is written आत्मा), units after a number (`10 km` is written 10 काम) and several common spellings. The person gets the wrong word, or Roman letters with no suggestions.

## What Changes

- Capitals inside a word are read as the letter they stand for (`gaNe` → गणे, `paTi` → पाटी, `nepAl` → नेपाल, `bhaSha` → भाषा), also while the word is unfinished. Names and code (`iPhone`, `getData`) stay as typed.
- A learned word belongs to the spelling with its capitals, so picking गुण for `guNa` no longer changes `guna`.
- A word keeps its Nepali suggestions when a quote, colon, hyphen, slash or similar mark follows it, and pairs such as `dai-bhai` are written in Nepali.
- A short form or name with a Nepali ending keeps its letters (`ATMma` → ATMमा, `iPhoneko` → iPhoneको).
- Units after a number, and words of consonants only that spell nothing, stay in Roman letters.
- A counting word joined to a number is written in Nepali (`5jana` → 5जना).
- `gny` is read as ज्ञ, a plain `r` between consonants as ऋ, `nch` as ञ्च, and stretched letters (`ramrooo`) as the plain word, when that gives a common word.
- A spelling read exactly as typed goes before a rarer word that changes it (`kar` → कर, `rok` → रोक), `chin` is चीन, and `chori` is चोरी in sentences about stealing.
- A word picked before an ending is typed keeps the pick (कम, then `ko` → कमको).
- `om` and `aum` offer ॐ.

## Capabilities

### New Capabilities
- `typed-signals`: how the engine reads capitals, marks, endings, numbers and exact spellings that people type on purpose.

### Modified Capabilities
- `learned-word-choices`: the key of a learned word keeps the capitals inside the word.

## Impact

- `engine/src/`: a new module for typed signals, and `core.rs`, `completions.rs`, `learning.rs`.
- Learned-word lookups in `Sources/NepaliCore`, the Android `core` package and `platforms/windows/include/learned_store.h`.
- Four published articles in `landing-page/content/articles/` whose examples show the old output.
- No change to the dictionary pack, the C ABI or the stored table's version.
