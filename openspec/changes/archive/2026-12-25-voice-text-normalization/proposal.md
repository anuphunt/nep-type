# Proposal

## Why

The speech model behind NepType voice typing writes numbers as words (पाँच सय) and
sometimes writes a spoken English word in Devanagari (प्रोजेक्ट) even though the person is
in Nepali + EN mode, where typed English stays English. On the maintainer's test
recording 5 of 29 English words came out that way. Both are text-to-text language
problems the typing engine can correct after transcription, without touching the model.

This is a separate change from `voice-typing-core` on purpose: it needs no audio, no
runtime and no platform work, it can be reviewed and tested on transcripts alone, and it
can ship, be tuned or be switched off without holding up or destabilising the rest.

## What Changes

- Give a meaning to the two flag bits that `voice-typing-core` reserved on
  `neptype_engine_voice_text` and on the composer's `voice` action: bit 0 turns reviewed
  Devanagari-written English loanwords back into English in Nepali + EN mode; bit 1 turns
  Nepali number words into digits in Nepali + EN and All Nepali mode.
- Add a hand-reviewed loanword list and a hand-reviewed Nepali number-word table,
  compiled into the engine like `english-nepali.tsv` (no dictionary pack change).
- Convert numbers only where the words are clearly a figure (compound numbers, a number
  before a unit of money, time, date or measure, a run of four or more spoken digits,
  decimals) and leave ordinary uses such as एक जना, दुई चार, पहिलो and the verb छ as
  words.
- Leave a number in words when the words beside it suggest that the model garbled part of
  it, so that उन्नाइस सय with a garbled last word is never written as 1900.
- Keep the unchanged transcript as a one-step restore whenever either rule changed a word.
- Both rules are on by default; each has its own setting in every platform's settings.
- Add a text-only check, with a committed baseline, that fails when a rule changes a
  word it did not change before.

Out of scope: spoken punctuation, automatic punctuation, fractions and mixed forms
(साढे, डेढ, अढाई, सवा, पौने), ordinals, currency symbols, date formatting, loanwords
carrying a Nepali ending (फोनमा), English number words written in Latin letters, and
anything that changes typed text.

## Capabilities

### New Capabilities

- `voice-text-normalization`: the rules that turn number words into digits and reviewed
  Devanagari-written English loanwords into English in a voice transcript, their data,
  their settings and their regression check.

### Modified Capabilities

None. `voice-typing-core` reserves the flags, fixes the order of the processing steps
and already excepts a decimal point from its no-punctuation rule; this change gives the
flags meaning without changing any requirement of that change.

## Impact

- Builds on `voice-typing-core`, which is merged (the engine function, its `flags`
  argument, candidate 0 and the composer `voice` action).
- Changed: `engine/src` (two rules inside the transcript processor),
  `shared/include/neptype_engine.h` (flag constants only; no new function, ABI stays 4),
  `shared/voice/strings.json` (the two setting names), the engine test job in CI, and
  `evaluation/voice/baseline.json` if the scores improve.
- New: `engine/data/voice-loanwords.tsv`, `engine/data/nepali-number-words.tsv`,
  `evaluation/voice/normalization/`, `scripts/verify-dictated-text.sh`.
- Not changed: `engine/data/manifest.json`, the dictionary pack and its fingerprint.
- Platforms: two settings and passing two flag bits. No audio, runtime, model or
  permission change. Typing accuracy is unaffected: the rules run only on voice
  transcripts.
