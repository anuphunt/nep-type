## Context

The engine picks the first choice for a Roman word in this order: a reviewed or common spelling for that exact key (`engine/data/common-spelling-preferences.json`, and the private reviewed list), then generated spellings checked against the trusted word list, then the letter-by-letter reading. Typo tolerance comes from a prebuilt table of near spellings; it does not hold `stithi` for स्थिति, because the `h` moves across a vowel and a consonant, which is more than the table's small edits.

So `stithi` falls through to the letter-by-letter reading, स्तिथि. That is not in `engine/data/trusted-words.tsv`; स्थिति (831), परिस्थिति (106), स्थितिमा (260) and परिस्थितिमा (108) are.

Earlier reported words of this kind (issues 328 and 344: `udhyog`, `bidambana`) were fixed by adding the Roman key to `common-spelling-preferences.json`. A key listed there also covers the word with a case ending: `bidambanako` gives विडम्बनाको with only `bidambana` listed.

## Goals / Non-Goals

**Goals:**
- The four inputs and two sentences in issue 352 give the standard word first, in both Nepali modes.
- Nothing else changes rank, and word completions stay as they were.

**Non-Goals:**
- A general rule for an `h` typed on the wrong consonant.
- Other words with the same slip that nobody has reported.
- Any change to engine code, the dictionary pack or the platforms.

## Decisions

### Add two keys to the common spelling list, not a general rule

`stithi` → स्थिति and `paristithi` → परिस्थिति go into `forms` in `common-spelling-preferences.json` (the next decision says why not `spellings`), with a provenance note `issue-352` marked as awaiting review by a Nepali reader, as the other reported words are. Only the two base words are listed; the existing ending handling gives the suffixed forms.

The alternative was a rule: when a word has an unaspirated stop, a vowel, and the aspirated stop of the same pair (`t i th`), also try the two swapped (`th i t`), and prefer the result when it is a trusted word.

Measurements, on the tree at `5914e94`:

| What | Result |
| --- | --- |
| Accuracy check with the two keys added (`bash scripts/verify-accuracy.sh`, 101,366 cases, 8 rows) | 0 fixed, 0 broken, 0 fell out of the top five |
| Places in the trusted words where the two stops of a pair stand in either order with at most one vowel sign between them (ten pairs: क/ख ग/घ च/छ ज/झ ट/ठ ड/ढ त/थ द/ध प/फ ब/भ; signs ा ि ी ु ू े ै ो ौ ृ; no sign means the inherent `a`, as in तथ; matches counted left to right without overlap) | 828 places in 827 of 109,676 words; 580 of them have a vowel sign |
| Of those, places where the swapped spelling is also a trusted word | 6 (three pairs: तिथि 186 / थिति 15, तिथिमा 71 / थितिमा 3, काखी 12 / खाकी 3) |
| Cases in the three word-keyed accuracy sets whose Roman input has the pattern (`k`, `g`, `t`, `d`, `p`, `b` with and without `h`, one or two vowels between) | 167 of 86,664, almost all English words kept in Nepali + EN (`aesthetic`, `amphitheater`) |

What they show:

- The data fix changes no case the accuracy check measures. The check does not measure completions; the next decision covers those. The rule would be new behavior for 828 word shapes with one report behind it.
- The accuracy check cannot say whether the rule is right. It has no case where a person typed the `h` on the wrong consonant, so a rule could pass the check and still be wrong for people. The 167 cases it does touch can only stay the same or break.
- The nearest real conflict sits inside the reported word: तिथि (a date) and थिति are both Nepali words, one swap apart. A rule would need a way to leave `tithi` alone while changing `stithi`. Exact keys have no such problem.
- A rule of this size changes typing behavior across the engine. If more reports of the same slip arrive, it deserves its own change, with a set of real typed examples to measure it against.

### The keys go under `forms`, so completions stay as they were

The file has two maps. A key in either one sets the first choice for that Roman word: both go into the lexicon and into the set of settled keys (`engine/src/dictionary.rs`, where `forms` and `spellings` are loaded). Only the values under `spellings` also join the everyday word list, and an everyday word gets a bonus of 1000 on its count when completions are ranked (`EVERYDAY_BONUS` in `engine/src/completions.rs`). स्थिति and परिस्थिति were not a value of any `spellings` key before, so listing them there would also move them up in completions, which nobody asked for.

Measured with `cargo run --release --example complete` and `--example inspect`, on three builds: before the fix (`5914e94`), the two keys under `spellings` (`f4d24ad`), and the two keys under `forms`:

| Typed | Before | Keys under `spellings` | Keys under `forms` |
| --- | --- | --- | --- |
| `sthi` | स्थित, स्थिति | स्थिति, स्थित | स्थित, स्थिति |
| `paris` | परिषद्, परिसर | परिस्थिति, परिषद् | परिषद्, परिसर |
| `paristh`, `paristhi`, `paristhit` | परिस्थिति, पारिस्थितिक | परिस्थिति | परिस्थिति, पारिस्थितिक |

- Completions for every prefix of `sthiti`, `stithi`, `paristhiti` and `paristithi` (22 inputs, Nepali + EN) are the same under `forms` as before the fix.
- The choices for `stithi`, `paristithi`, `stithima`, `stithiko`, `paristithima`, `paristithile`, `paristithiko`, `sthiti`, `paristhiti`, `sthitima`, `tithi` and `thiti` are the same under `forms` as under `spellings`.

The earlier reported words (`udhyog`, `bidambana`) sit under `spellings`. This change does not move them.

### स्तिथि stays as the second choice

With the key listed, the choices for `stithi` are स्थिति, स्तिथि and `stithi`. The spelling as typed is kept, as the project requires. The three other guesses the engine made before (स्तिथी, स्टिथि, स्टिथी) are no longer offered; none is a Nepali word, and a listed key replaces generated guesses for every word in the list.

### Manifest hash updated by hand

`python3 scripts/engine-data.py refresh` rebuilds the pack from private exports that a clean checkout does not have. `common-spelling-preferences.json` is not part of the pack: earlier fixes of this kind changed only its hash line in `engine/data/manifest.json` and left the pack fingerprint alone. This change does the same, and `python3 scripts/engine-data.py check` confirms that every source hash and the pack fingerprint match.

## Risks / Trade-offs

- [The accuracy figures in the table were first measured with the keys under `spellings`] → The check was run again with the keys under `forms`, the data that ships: the same 101,366 cases, 0 fixed, 0 broken, 0 fell out of the top five.
- [Other words with the same slip stay wrong] → They can be added as keys when reported; a later change can add a rule once there are typed examples to measure it.
- [The two spellings have not been read by a Nepali reader] → Both targets are in the trusted word list with high counts, the typed forms are not, and the provenance note says review is pending.
- [The private accuracy sets (`reviewed`, `variants`, `typos`) cannot run in a clean checkout] → The change adds two keys no list held before, and under `forms` they do not join the everyday word list, so no other key's choices and no completion change; CI and the maintainer's machine run the public sets.
