# Design

## Context

See `proposal.md` for the reasons and `specs/` for the behavior.

English swipe typing is live (`openspec/specs/phone-swipe-typing`). `engine/src/swipe.rs` matches a path against about 40,800 English words, with the path resampled to 32 points and scored for shape, location, length and frequency. The keyboards own the touch handling, the trail and the edit. In Nepali modes `swipeEligible` is false, so a drag slides from key to key.

Two parts make Nepali harder than English. People spell one word many ways in Roman (`janchu`, `janchhu`, `jaanchu`), and one spelling can be several words (`pani`: पनि, पानी). The engine already solves the second part for typed letters with context rules and learned words, so this design keeps two stages: find the Roman letters, then let the existing conversion write them.

### What was measured for this spec

These numbers come from a throwaway copy of the engine on one Mac. No phone was used, the paths were computer-made, and the weights were not tuned. They show that the approach is worth a prototype. They are not results.

**Word lists**, as the share of 2,733 different (path, word) pairs in the real-text test sentences that a list can reach:

| List | Reached |
| --- | --- |
| Reviewed spellings in the dictionary pack, about 62,000 | 53.7% |
| Reviewed, plus common words from the 9.5 million generated rows | 63.4% |
| Common words with rule-made everyday spellings, plus the hand-set spellings, about 67,000 | 76.6% |
| The same, plus Nepali spellings of English words | 79.9% |
| The same, plus all reviewed spellings, or plus every stem with every ending | no gain |

**Rough decoder**, first choice / first three choices:

| Set | All Nepali | Nepali + EN |
| --- | --- | --- |
| Nepali words, 2,000 most common | 69.0 / 91.6% | 67.2 / 91.6% |
| Nepali words, ranks 2,000 to 10,000 | 67.6 / 87.4% | 66.2 / 86.4% |
| Nepali words, rarer | 59.2 / 84.2% | 57.6 / 82.4% |
| English words | not measured | 62.6 / 78.5% (English mode floor: 64.0 / 80.5%) |
| General Nepali sentences | 68.4 / 81.0% | 68.3 / 81.0% |
| Mixed sentences, all words | 48.8 / 57.9% | not measured as one figure |
| Mixed sentences, English words | | 76.3 / 83.2% |
| Mixed sentences, Nepali words | | 62.2 / 77.4% |

**Cost:** decoding about 110,000 rows took 1.7 to 2.5 ms at the median and 4.5 to 10 ms at the 95th percentile. Converting a spelling not seen before took 1.7 to 4 ms at the median, 4 to 13 ms at the 95th percentile and up to 60 ms. The dictionary uses about 27 MB and the English swipe list about 6 MB more.

## Goals / Non-Goals

**Goals:**

- Swiping in both Nepali modes that writes what typing the same letters would write.
- One ranking for both languages in Nepali + EN, with the runner-up in easy reach.
- English mode unchanged, down to the order of its candidates.
- All language decisions in the engine, and the smallest possible change in the keyboards.
- An early answer, from the engine alone, on whether this is good enough to ship.

**Non-Goals:**

- Joining a separately swiped ending (`ram` then `ko`), or several words in one swipe.
- Swiping in Traditional, or on Mac, Windows, Linux or the website.
- Words outside the list, a personal word list, a neural decoder, or a preview while the finger moves.
- Better typed conversion. If typing `ma` gives the wrong word, swiping it does too.

## Decisions

### 1. A prototype and a go/no-go point come first

Task group 1 builds only the word list, the engine ranking and the accuracy check. Nobody starts on the keyboards until the maintainer has seen the report and said go. The suggested bar, on the prototype's own measurements:

| Set | Mode | First choice | First three |
| --- | --- | --- | --- |
| Nepali word sample | All Nepali | 65% | 85% |
| General Nepali sentences | All Nepali | 65% | 78% |
| Nepali word sample | Nepali + EN | 62% | 83% |
| English word sample | Nepali + EN | 60% | 76% |
| Mixed sentences, all words | Nepali + EN | 62% | 76% |

The prototype must also meet the limits in decision 10 that can be measured on a Mac. Mixed sentences in All Nepali are reported with no bar, because English words in Nepali letters were the weakest part of the trial.

Passing the bar is advice, not permission: the maintainer decides. On a no-go nothing ships. The choices then are more engine work, All Nepali only, or closing the change.

### 2. The word list is a new generated file

`engine/data/nepali-swipe.tsv` has one line per word: the word, its count, and its Roman spellings with the most usual first. `scripts/build-nepali-swipe.py` builds it from files already in the repository:

- words and counts from `trusted-words.tsv` (Nepali Wikipedia), starting at 10 appearances;
- spellings from a small set of rules for how people really write Roman Nepali: final `a` dropped or kept, inner `a` dropped, `ch`/`chh`, `b`/`w`, `f`/`ph`, `s`/`sh`, and endings such as `ko` and `ma`;
- hand-set spellings from `common-spelling-preferences.json`, with their word even when it is below 10 appearances;
- English words with a Nepali spelling, from `english-nepali.tsv`, where the English word is in `english-everyday-words.txt`, or the Nepali spelling is in the trusted list and the English word is a common one (`english-common-words.txt`) or a name that `english-suggestions.tsv` writes with a capital (`London`). The other pairs stay out, because many only sound like a Nepali word (`mah` and मा). A hand-set word with 1,000 appearances or more takes no English spelling (`calm` and काम);
- without anything in `non-nepali-words.txt`.

A spelling is dropped if the engine does not offer that word for it, so the list never promises a word that typing cannot reach. The expected result is about 70,000 spellings, 42,000 words and 2 MB. The file starts with a header that records its rules version and a hash of each input. CI rebuilds nothing. It checks those hashes, the format and the exclusions, and it converts a fixed sample to confirm that the engine still offers at least 99% of the rows. If an engine change breaks that, the list is built again.

**This differs from the starting idea** of using the roughly 62,000 reviewed spellings. They are easy to list, but they are mostly long, rare verb forms: they reach 53.7% of real words against 76.6%, they lack `nepalko`, and adding them to the new list gains nothing.

Other options: reading spellings out of the pack at run time (too slow, noisy, and still only 63.4%), using `resume::spelling` (one way only, and unnatural: `nepalako`, `garchh`), and building the list on the phone at first use (tens of thousands of conversions at a few milliseconds each).

The counts come from CC BY-SA 4.0 text, so the new file is under CC BY-SA 4.0 too. `data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt` and `THIRD_PARTY_NOTICES.md` name it. The pack and its manifest are untouched.

### 3. The index stays small

Rows point into the file's static text and store numbers only, with no string per row. Rows are grouped by first and last key as today. Doubled letters fold into one path, so `janchu`, `janchhu` and `jaanchu` are one path. The English index is not rebuilt or changed. The Nepali index is built once per process, only when a mode needs it. English mode never loads it. All Nepali loads only the Nepali index, because the Nepali spellings of English words are rows in it. Nepali + EN loads both.

The website build (`wasm32`) leaves the file out, and a Nepali swipe request there returns no candidates.

### 4. The engine contract grows without changing for English

`swipe` gains optional fields:

- `mode`: 0 Nepali + EN, 1 English, 2 All Nepali, as elsewhere. Missing means English.
- `state`: the typing session, in the form the `session` operation uses.
- `learned`: the learned words, as passed to `session`.

In English the answer stays `{ "candidates": [text] }`. In the Nepali modes it is `{ "choices": [{ "text", "roman" }] }`, in the order the bar shows. `roman` is the spelling a choice belongs to: in lower case for a Nepali word, and the same as `text`, capitals included, for a choice in Roman letters. The keyboards' rule for picking the Roman word compares the two exactly, so it works at the start of a sentence with no change. An unknown mode, or a bad path, layout or state, returns an empty list. So does a state inside inline code, counting the letters being typed: the keyboards then change nothing and need no check of their own. `swipeWarm` takes `mode` too and prepares that mode's lists.

If `state` holds a word still being typed, the engine works on a copy in which that word is accepted, so the swipe is ranked and converted with it as the previous word. The caller's state never changes in `swipe`.

The Swift and Kotlin adapters live on `InputSession`, which already holds the state and the learned words.

### 5. Ranking

For a spelling *s*, the path score is today's shape, location and length score. Then:

1. **Word score.** Each word has one prior, from its count per million words of its own corpus, on the same logarithmic scale for both languages. Everyday words get a boost, as in completions. The path scores of its spellings are combined (log of the mean of their likelihoods), so extra spellings help a word that several of them fit but do not win by number alone.
2. **Same path.** Words whose best spelling has the same folded path form one group, ranked by its best word. The group's spelling is, in order: one that has a learned word, else the best word's most usual spelling. If two spellings have learned words, the more usual spelling wins.
3. **Same letters in both languages** (`din`, `man`): one group. The conversion rules decide, as they do for typed letters.
4. **Different letters.** Path and prior decide. In Nepali + EN the previous words add a small bonus to their own language, with a cap. The trial showed why it must be small: a strong lean to Nepali cut English from 62.6% to 25.3% and gained almost nothing for Nepali. The prototype starts at no bonus and keeps one only if the development set improves without losing English.

Weights are tuned on a development set written for this project, never on `evaluation/realtext` or the Nepalipi sets, which the repository keeps for measuring only.

### 6. Conversion decides the word

The spelling of the winning group is converted in the session's context, with learned words, and the word written is the one Space would write. This is what makes `pani` after `tato` give पानी. The rule is checked directly by a test that swipes and types the same letters and compares.

There are two exceptions. A swiped word is never corrected by Auto-correct English, as in English mode. And in All Nepali, where Space would write Roman (a learned Roman word, or a unit after a number), the swipe writes the first Devanagari choice for those letters.

The engine converts at most four spellings per swipe, because an unseen spelling can take many milliseconds. Other choices use the word in the list, which the build has already checked against the engine.

### 7. Order of the choices

The engine returns up to ten choices:

1. The word to write.
2. In Nepali + EN, the best word of the other language, if it is within the margin.
3. A second reading of the same letters, if it is a word in the list or a learned word.
4. The next best groups.
5. Last, for a Nepali word, its Roman spelling, unless it is already listed as an English word, whatever its capitals (`man` for मन, `London` for लन्डन). Then it keeps that place.

If the other language's best word is also the second reading (`office` and अफिस), it is listed once. The phone bar shows the first three on page one, with the written word selected. The margin is one constant in the engine. The prototype sets it from how often the right word is the other language's best.

Otherwise the Roman spelling comes last, not on page one, because it is rarely what the person swiped for and the two places are worth more. It is always at most one page or "show all" away, so the person's own letters are never lost.

### 8. Writing, replacing and context

A result is applied only if every check that guards an English swipe passes, plus: the mode is the one the glide was made in, and the word being typed is the same as when the finger lifted. In order:

1. Keep a copy of the session.
2. If a word is being typed, finish it through the existing accept path, with a space if the leading-space rule asks for one after the finished text. An opening bracket or quote is also a word being typed here, and gets none. Letters still being converted are waited for, and a learned word counts as used. The selected choice is written, on any page. While an English correction is pending, the word is written in its Roman letters as typed, with no correction and no restore chip. That is what both keyboards write today when the person taps their own word, and what an English mode swipe does. The state sent with the swipe has the same choice selected. If no word is being typed but a restore chip is showing, keep the corrected word and its space through the path an English swipe uses (`releaseRestoreForBoundary` on iPhone, `forgetTapped` on Android). On iPhone that text is still marked, so a direct insert would replace it.
3. Insert the leading space if needed, the word and its space, in the same batch where the host allows it.
4. Tell the session with a new action, `swiped`, with `text` and `roman`. It uses the same word test as `commit` (`Session::parts`). For a word that passes, it adds the spelling to the previous words and notes whether the sentence has Nepali. For one that does not, such as `don't` or `iPhone`, it clears both, as `commit` does. The previous words are Roman spellings, so two readings of the same letters leave the same context. It does no conversion, so it is fast on the main thread, and it is refused while a word is being typed.
5. Remember the Roman spelling for the word, as `commit` does in both keyboards (`typedRoman`), so going back into it works.

If the edit in step 2 or 3 fails, nothing more is written and the session matches the text.

Another option was to `append` the letters, `select` the word and `commit`. That converts again on the main thread and fails when a choice came from the list and not from this context.

Replacing uses the existing safe replacement. The session goes back to the state right after step 2, then takes `swiped` with the new choice. The copy is dropped with the swipe choices: at the next key, a caret move, or a change of field or mode.

**Undo:** the choices in the bar are the way back, as in English. Delete removes the space, then letters, as it does after a tapped suggestion. No restore chip is shown.

### 9. Learning

- A tapped choice calls the existing `remember` with the choice's own `roman`. The engine and keyboard rules for picks apply unchanged, including "Roman word only against a learned word" and the Android no-learning flag. An English word such as `don't` is not plain letters, so the engine already ignores it.
- A learned word that a swipe writes counts as a use only when the person goes on. With typing, Space is the sign that the word is right. With a swipe the word is there before the person has looked, so counting at once would strengthen wrong words. The pending use is dropped on a replacement, Delete, a caret move, or a change of field or mode.
- English mode teaches nothing, as today.

### 10. Starting a glide, and limits

`swipeEligible` and `SwipeRules.canStart` allow the three modes and allow a word being typed, except when the caret is inside it (`tail` is not 0). The threshold does not change. By key geometry `ma`, `ho`, `cha`, `le` and `ra` pass it clearly and `ko` narrowly. Neighbours in one row (`po`, `sa`, `re`) and single-key words (`aa`) stay tap only, as in English.

A glide replaces slide-to-key in these modes because one drag cannot mean both. Slide-to-key stays wherever swiping is off.

| Limit | Value | Where measured |
| --- | --- | --- |
| Decode and convert, 95th percentile, warmed | 20 ms | Mac, in the accuracy check's report |
| Finger up to text, 95th percentile, warmed | 100 ms | iPhone and Android phone |
| Memory of the Nepali index | 5 MB | Mac, then the iPhone keyboard |
| Size of the list file | 2.5 MB | Build check |

The iPhone keyboard matters most for memory: iOS stops a keyboard that uses too much and does not publish the limit. A Nepali mode will now load what only English mode loaded before, plus the new index, so roughly 11 MB in Nepali + EN and 5 MB in All Nepali. The keyboard peaked near 51 MB in an earlier simulator test. Task 6.1 measures it on a real iPhone, voice typing included.

### 11. Accuracy checks

`evaluation/nepali-swipe/verify.py` imports the path generator from the English check, so both use the same finger noise, with fixed seeds. The sets are: Nepali words sampled by frequency band, in both modes; the English check's word sample in Nepali + EN; the real-text sentences in both modes, with the correct previous words as context; fixed examples from the specs; and, before release, paths recorded by hand on both phones. A word the list lacks counts as a miss.

Floors go in after the prototype, 1 to 2 points under the measured values. English mode keeps its own check and floors, and a test compares its candidates with a recorded output from before the change. `scripts/verify-accuracy.sh` must pass with no new baseline.

## Risks / Trade-offs

- **[Accuracy is too low to enjoy]** → The go/no-go point comes before any keyboard work, and the measure uses whole sentences.
- **[Computer-made paths flatter the decoder]** → Hand-recorded paths from both phones are needed before release. English scored 70.5 / 80.3% on a local sample of real swipes.
- **[English gets worse in Nepali + EN]** → It has its own floor, the other language's word is on page one when close, and English mode is untouched.
- **[A quarter of the words in real text are not in the list]** → They must be typed. The check reports the share. Adding words is a data change, not a design change.
- **[People miss slide-to-key in Nepali modes]** → The Swipe typing switch brings it back. The release notes say so.
- **[The iPhone keyboard runs out of memory]** → Compact index, loaded only when needed, measured on a device before release.
- **[An engine change makes list rows stale]** → The CI sample fails under 99% and the list is built again.
- **[Wikipedia counts are formal]** → Everyday words get a boost, and learned words win.
- **[A pick teaches the wrong spelling]** → Every choice carries its own spelling, and one pick never changes the order.

## Migration Plan

1. The engine work lands behind the optional `mode` field, so keyboards that do not send it behave as before.
2. The two keyboards follow, in one pull request or two. Each works alone.
3. No stored data changes. The Swipe typing setting keeps its value and learned words keep their format.
4. To back out, stop allowing the Nepali modes in `swipeEligible` and `SwipeRules.canStart`. Slide-to-key returns and English swiping is untouched.

At archive, the purpose line of `phone-swipe-typing` changes from "English text" to "English and Nepali text", because a delta cannot change it.

## Open Questions

None. The maintainer approved the spec on 2026-12-29 with these choices:

1. **Word list:** a new file of about 2 MB with common words, in place of the reviewed spellings.
2. **Go/no-go bar:** the numbers in decision 1.
3. **Roman spelling:** last in the choices, not on the first page, except where decision 7 says otherwise.
4. **Slide-to-key:** goes away in Nepali modes while Swipe typing is on, also for people who update.

The go/no-go after the prototype (task 1.39) is still the maintainer's to give.
