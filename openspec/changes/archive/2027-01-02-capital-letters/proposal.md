## Why

`typed-signals` reads some capitals inside a word (`gaNe` → गणे, `nepAl` → नेपाल). A test of about 130 capital-letter patterns on main found groups that still fail: the word stays in Roman letters with no Nepali suggestion, or is written wrongly.

| How people use capitals | Example | Today |
| --- | --- | --- |
| A capital for the breathy letter | `suKa`, `maJi`, `maCha` | stays Roman, no suggestions |
| Capitals at the end | `tapAI`, `timIlAI` | stays Roman, no suggestions |
| `R`, `M`, `H` in ऋ, ं and ः | `kRpA`, `aMgrejI`, `duHkha` | stays Roman, no suggestions |
| `GY` for ज्ञ | `viGYAn` | stays Roman, no suggestions |
| A slip of Shift | `saBai`, `ramRO` | stays Roman, no suggestions |
| Caps Lock on | `MERO GHAR` in Nepali + EN | stays Roman |
| Caps Lock with Shift | `mERO`, `gHAR` | stays Roman, no suggestions |
| A short form with its ending in capitals | `TVMA`, `USAMA` | त्व्म, उसमा first in All Nepali |
| A capital first letter | `Tal` for टल | टल is the fourth Nepali choice |
| Names with an English part | `isNepali`, `getDrawable` | इस्णेपाली, getDrawabले |

## What Changes

- `K`, `G`, `J`, `B`, `P` and `C` inside a word are read as ख, घ, झ, भ, फ and छ when a common Nepali word has that letter.
- `M` is also read as ं or ँ, `H` as ः, `R` before a consonant as ऋ, and `GY` as ज्ञ.
- A word that ends in capitals is Nepali when a common Nepali word agrees with them.
- Capitals that fit no word are taken as a slip when the small letters are a sure Nepali word.
- A Nepali sentence typed all in capitals is written in Nepali in Nepali + EN too. Words in capitals side by side convert together or not at all, so names and headlines (`ANUP DHAKAL`, `NEPAL RASTRA BANK`) stay as typed. Short forms stay.
- Picking the capitals for a word in capitals, or the usual word for its small letters, teaches nothing about the small letters.
- `mERO` is read as `MERO`.
- A well-known short form keeps its letters before an ending in capitals.
- A capital `T` or `D` at the start moves the matching ट, ठ, ड or ढ word up to second place. The first choice does not change.
- Names with an English part and a Nepali one, and names ending in `able` or `ible`, stay as typed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `typed-signals`: more capitals name a letter, words all in capitals and Caps Lock slips are read, and two kinds of name stay as typed.
- `learned-word-choices`: picking the letters as typed for a word in capitals, or the usual word of its small letters, is not learned.

## Impact

- `engine/src/signals.rs`, and small changes in `core.rs` and `learning.rs`. `translit.rs` looks up fewer chains for the same scores, which keeps these words about as fast as others.
- Every platform gets this from the engine. No app, C ABI, stored data or dictionary pack change.
