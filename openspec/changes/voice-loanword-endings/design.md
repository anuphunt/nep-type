# Design

## Context

`voice_words::rewrite` splits a transcript at spaces, lets the number rule claim its words and
looks every other word up whole in `engine/data/voice-loanwords.tsv` (154 English words). The
earlier change `voice-text-normalization` left words with an ending out on purpose, "same as
typing", and named that as a limit to look at again. The read recordings now show its cost.

Measured on 2026-12-26 with the current model on the maintainer's Mac: 505 clips, 18 speakers,
853 English words. The recordings are read sentences, which `voice-quality` allows for choosing
loanwords. The held-out set has no recordings and was not used. The two lower rows apply the
rule to the saved transcripts in a script; they are a forecast, not a run of the built engine.

| Rule | English words in Latin letters | WER, read set | WER, FLEURS |
| --- | --- | --- | --- |
| Today | 535 (62.7%) | 32.78% | 39.89% |
| Endings of the number rule (मा, को, ले, ...) | 602 (70.6%) | 28.68% | 40.32% |
| Endings of this change | 610 (71.5%) | 28.24% | 40.60% |

- False English words stay at 28 in every row.
- Also tried: treating long and short i and u, the nasal signs, श/ष/स and the halanta as equal when a word is looked
  up. It changed no word of the 505 recordings or the 40 FLEURS clips.
- When the model itself writes an English word in Latin letters, the ending is a separate word
  21 times and joined 3 times.
- The engine's Nepali Wikipedia counts (`engine/data/trusted-words.tsv`, 109,676 words) hold 392
  words that are a listed loanword plus one of these endings. One of them is something else:
  मेनुका, a woman's name (16 times), which is also मेनु and का. The others were read as the English
  word with its ending (टिमको, वेबसाइटमा, लिङ्कहरू).

## Goals / Non-Goals

**Goals:**

- An English word is written the same way with and without an ending.
- A Nepali word is still never turned into English.
- The ending the person said is kept, letter for letter.

**Non-Goals:**

- Recognition errors, new English words, and spellings that are not in the list.
- Typing: a joined ending that somebody types is their own choice of writing.
- All Nepali and English mode, which stay as they are.

## Decisions

### 1. The word before the ending must be in the reviewed list

A word is looked up whole first. Only if it is not listed is one ending taken off, and the rest
must be in the list exactly. So the reviewed list stays the only source of English words, and
कल, स्कुल and अफिसर stay as they are, with an ending too (कलको, स्कुलमा).

One listed word with an ending is a Nepali name: मेनुका. A constant in `voice_words.rs` holds such
forms, and a word in it is left alone. मेनु stays in the list, so `मेनुको` is `menu को`, and
मेनुकाको and मेनुकाले stay because मेनुका is not listed. "Of the menu" (`मेनुका परिकार`) then stays
in Devanagari too, which is the right side to err on.

Alternative considered: match against `english-nepali.tsv`. Rejected for the reason the earlier
design gives: it holds spellings that are ordinary Nepali words.

### 2. The endings are typing's list, plus three

`fallback::ending_forms()` already gives the joined endings the engine reads in typed words:
24 endings, हरू, and हरू followed by each of them. The rule uses it, and adds अघि, मै and कै,
alone or after हरू. अघि is in the number rule's list. मै and कै are को/मा with emphasis
(`एयरपोर्टमै`: right at the airport), which the model joins.

The three are added in `voice_words.rs`, not in `fallback.rs`: that table also holds Roman
spellings and decides how typed words are read, so a row there would change typing.

Only one ending is taken off (हरू with a second ending counts as one). `फोनकोमा` is no word a
person says, so it stays.

Alternatives considered: the number rule's list alone, which misses हरू, सँग and मै; and
any remainder after a listed word, which would turn अफिसर and गेमिङ into half a word.

### 3. A space stands between the English word and the ending

`phone को`, not `phoneको`. It is what the model writes by itself in most cases, what typing
gives for `phone ko`, and what the reference sentences have. Digits differ (`2082मा`, decided by
the maintainer on 2026-12-24) because a figure with its ending is normally written as one.

### 4. The number rule is untouched and still goes first

It reads the transcript's own words, before any loanword is written in English. So
`पाँच सय एक प्लेटको` is still judged with प्लेटको beside it and its number words stay; the
loanword rule then gives `पाँच सय एक plate को`. Units such as मिनेट and किलो are not
loanwords, so `पाँच मिनेटको` is not affected.

### 5. Spelling variants are rows, not a rule

A rule that treats similar spellings as equal gained nothing in the measurement, and each such
rule makes the reviewed list less exact. अकाउन्ट, वाइफाई and सब्मिट are added as rows because
people do write them. Further spellings are ordinary list additions that the maintainer
reviews, with no spec.

### 6. Restore and settings stay as they are

A changed ending word counts as a changed word, so the unchanged transcript is offered back as
today. The same flag bit and the same setting switch it off.

### 7. The baselines

- `evaluation/voice/normalization/baseline.tsv` gains `ड्राइभरको` and `कार्डहरू`, the two words of
  the FLEURS references that the rule changes.
- FLEURS writes English words in Devanagari, so each correct change there counts as an error.
  The forecast is a rise of 0.71 points, inside the check's limit of 1.0.
- `evaluation/voice/baseline.json` is written again on the maintainer's Mac so that the read
  set's gain is kept. The Linux entry changes only if its check fails, which the limit should
  prevent. The pull request says why the FLEURS figure rose.

## Risks / Trade-offs

- [The gain is fitted to 35 sentences that were known when the endings were chosen] → The list is
  typing's general one and only मै was looked up in the recordings. Only the held-out set can
  show the gain for other sentences, and it does not exist yet.
- [The read set passes 70% by a small margin, about 12 words] → The release mark still needs the
  held-out set. This change does not claim that the mark is met.
- [A name holds a loanword with an ending (`नेपाल बैङ्कको`)] → The same happens today without the
  ending (`नेपाल बैङ्क`). Restore and the setting cover it.
- [A listed word and an ending form another Nepali word or name, as in मेनुका] → The list's
  requirement and header ask the reviewer to think of endings too, and such a form is an
  exception. `ordinary.tsv` and the FLEURS baseline catch some of them. The word counts do not
  hold every name, so a rare one can still slip through; restore covers it.

## Migration Plan

No stored data, setting or interface changes. Rollback is removing the ending lookup from
`rewrite`. The final measurement of the read set needs the recordings' manifest, which is in
pull request 381; the engine work does not depend on it.

## Open Questions

None that block the work. For the maintainer to look at in the pull request: the three new
spellings, and whether the space before the ending is wanted.
