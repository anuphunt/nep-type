# Design

## Context

`voice_words::rewrite` splits a transcript at spaces, lets the number rule claim its words and
looks every other word up whole in `engine/data/voice-loanwords.tsv` (154 English words). The
earlier change `voice-text-normalization` left words with an ending out on purpose, "same as
typing", and named that as a limit to look at again. The read recordings now show its cost.

Measured on 2026-12-26 with the current model on the maintainer's Mac: 505 clips, 18 speakers,
853 English words. The recordings are read sentences, which `voice-quality` allows for choosing
loanwords. The held-out set has no recordings and was not used. The model's saved transcripts
were scored again: rows two and three with a script, row four with the built engine. The last row is
`scripts/verify-voice-accuracy.sh` on the recordings.

| Rule | English words in Latin letters | WER, read set | WER, FLEURS |
| --- | --- | --- | --- |
| Today | 535 (62.7%) | 32.78% | 39.89% |
| Endings of the number rule (मा, को, ले, ...) | 602 (70.6%) | 28.68% | 40.32% |
| Typing's endings, हरू, मै, कै and अघि | 610 (71.5%) | 28.24% | 40.60% |
| Endings of Decision 2, with अकाउन्ट, वाइफाई and सब्मिट | 612 (71.7%) | 28.11% | 40.60% |
| The same with the 19 spellings of Decision 5 | 642 (75.3%) | 26.72% | 40.60% |

- The two words between 610 and 612 are अकाउन्टमा, from a new spelling. The endings that Decision 2
  adds to typing's do not occur in the recordings; they are there for speech outside the 35 sentences.
- False English words stay at 28 in every row.
- Also tried: treating long and short i and u, the nasal signs, श/ष/स and the halanta as equal when a word is looked
  up. It changed no word of the 505 recordings or the 40 FLEURS clips.
- When the model itself writes an English word in Latin letters, the ending is a separate word
  21 times and joined 3 times.
- The engine's Nepali Wikipedia counts (`engine/data/trusted-words.tsv`, 109,676 words) hold 416
  words that are a listed loanword plus one of these endings. One of them is something else:
  मेनुका, a woman's name (16 times), which is also मेनु and का. The others were read as the English
  word with its ending (टिमको, वेबसाइटमा, लिङ्कहरू).

## Goals / Non-Goals

**Goals:**

- An English word is written the same way with and without an ending.
- A Nepali word is still never turned into English.
- The ending the person said is kept, letter for letter.

**Non-Goals:**

- Recognition errors, and spellings that are not in the list.
- Typing: a joined ending that somebody types is their own choice of writing.
- All Nepali and English mode, which stay as they are.

## Decisions

### 1. The word before the ending must be in the reviewed list

A word is looked up whole first. Only if it is not listed is an ending taken off, and the rest
must be in the list exactly. So the reviewed list stays the only source of English words, and
कल, स्कुल and अफिसर stay as they are, with an ending too (कलको, स्कुलमा).

One listed word with an ending is a Nepali name: मेनुका. A constant in `voice_words.rs` holds such
forms, and such a word is left alone, with an ending after it too (मेनुकाले, मेनुकानै). मेनु stays in the list, so `मेनुको` is `menu को`. "Of the menu" (`मेनुका परिकार`) then stays
in Devanagari too, which is the right side to err on.

Alternative considered: match against `english-nepali.tsv`. Rejected for the reason the earlier
design gives: it holds spellings that are ordinary Nepali words.

### 2. An ending is built from parts, not taken from a flat list

The Nepali Language Resource Center's
[rule for joined writing](https://nepalilanguage.org/orthography/padyog-padbiyog/) is: a noun,
then at most one plural, one postposition and one case ending (खोलाहरूतिरबाट). A 2026 paper that
splits Nepali words the same way ([arXiv 2609.33395](https://arxiv.org/abs/2609.33395)) uses the
same order. The rule follows it, so `बैंकसँगको` and `टिमहरूबीचको` work without being listed one by
one, and `फोनकोमा`, two case endings, stays.

What is in each part was chosen from the engine's own Nepali word counts: how many of about
1,000 common nouns carry the ending joined.

- **Case endings and typing's postpositions** (`fallback.rs`) are all in, and अघि.
- **Added postpositions**, with the number of nouns: अनुसार 71, प्रति 51, सम्बन्धी 42, तर्फ 36, सहित 30,
  भरि 29, समेत 27, मार्फत 24, विरुद्ध 19, अन्तर्गत 19, भर 14, लगायत 8, बाहेक 6. बिना, झैँ and the forms
  of जस्तो are rarer but belong to the same closed group.
- **Other spellings people write**: हरु 267, संग 29, पछी 16, लाइ 15, भरी 14, बिच 2. The ending is
  kept as it was said, not corrected.
- **Emphasis**: मै 70, कै 89, बाटै 14, भित्रै 8, तिरै 2.
- **Particles** नै, पनि, मात्र, चाहिँ and कि are separate words in correct writing. If the model
  joins one, the space puts it right: `फोनकि` is `phone कि`, whether "or" or a misspelt की was meant.

Left out: क, because बैङ्कक and बैंकक are Bangkok; न (लिङ्कन is Lincoln); स्थित, कालीन and वाला, which make
adjectives; जी and ज्यू, which follow names; र, which starts other words (अफिसर, डिजाइनर); and
`कोलागि`, three words run together, which the counts hold only a few times.

The parts are constants in `voice_words.rs`. `fallback.rs` is not used or changed: its table holds
Roman spellings and decides how typed words are read. A test checks that every ending of
`fallback::ending_forms()` is also accepted here, so the two do not drift apart.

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
people do write them; the model wrote the first of them twice (अकाउन्टमा). Further spellings are ordinary list additions that the maintainer
reviews, with no spec.

19 more rows are English words of the read sentences that the list did not have, in their usual
Nepali spelling, never as a recording was misheard. Left out: कल, पार्टी and डेट, which the first review of the list left out already;
QR; डिले, because डिलेमा is "dilemma"; सेभ, also "shave"; and लास्ट, also "lost". None of the 19 forms
another Nepali word, name or number word with any ending of Decision 2.

### 6. Restore and settings stay as they are

A changed ending word counts as a changed word, so the unchanged transcript is offered back as
today. The same flag bit and the same setting switch it off.

### 7. The baselines

- `evaluation/voice/normalization/baseline.tsv` gains `ड्राइभरको` and `कार्डहरू`, the two words of
  the FLEURS references that the rule changes.
- FLEURS writes English words in Devanagari, so each correct change there counts as an error.
  The rise is 0.71 points, inside the check's limit of 1.0.
- `evaluation/voice/baseline.json` is written again on the maintainer's Mac so that the read
  set's gain is kept. The Linux entry changes only if its check fails, which the limit should
  prevent. The pull request says why the FLEURS figure rose.

## Risks / Trade-offs

- [The gain is fitted to 35 sentences that were known when the endings were chosen] → The set
  comes from general word counts and a grammar rule; only मै was looked up in the recordings. Only the held-out set can
  show the gain for other sentences, and it does not exist yet.
- [The 19 spellings were chosen from the sentences that the read set scores] → `voice-quality` allows
  it, but their 30 words of gain say little about other sentences. Without them the read set is at 71.7%,
  14 words over the mark. The release mark still needs the held-out set; this change does not claim
  that it is met.
- [A name holds a loanword with an ending (`नेपाल बैङ्कको`)] → The same happens today without the
  ending (`नेपाल बैङ्क`). Restore and the setting cover it.
- [A listed word and an ending form another Nepali word or name, as in मेनुका] → The list's
  requirement and header ask the reviewer to think of endings too, and such a form is an
  exception. `ordinary.tsv` and the FLEURS baseline catch some of them. The word counts do not
  hold every name, so a rare one can still slip through; restore covers it.

## Migration Plan

No stored data, setting or interface changes. Rollback is removing the ending lookup from
`rewrite`. The read set is measured on the maintainer's Mac only, where the recordings are.

## Open Questions

None that block the work. For the maintainer to look at in the pull request: the 22 new
spellings, and whether the space before the ending is wanted.
