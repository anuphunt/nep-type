# Proposal

## Why

Swipe typing on the iPhone and Android keyboards works in English mode only. Most people who use NepType type in **Nepali + EN**, the default mode, or **All Nepali**, and there a finger drawn across the keys only slides from one key to the next. This change lets them swipe Roman Nepali and get Devanagari, and in Nepali + EN swipe Nepali and English words one after the other without changing the mode.

## What Changes

- **Nepali words can be swiped.** The engine finds the Roman spelling the finger drew (`nepalko`) and the existing conversion writes it (नेपालको). One swipe is one word, endings included.
- **All Nepali** writes every swipe in Devanagari. Other readings and the Roman spelling are offered: `pani` gives पनि or पानी by context with the other one beside it, and `office` gives अफिस.
- **Nepali + EN** lets Nepali and English words compete for the same swipe by path, frequency and the words before. `ma`, `office`, `janchu` gives म office जान्छु. When the two languages are close, the other language's best word is on the first page of the bar.
- The swiped word goes in with a space after it, as in English. Tapping another choice replaces it and teaches NepType as a tap on a suggestion does today.
- A Nepali word that is half typed when a swipe starts is finished first, as Space would finish it.
- **BREAKING (gesture):** in Nepali + EN and All Nepali, a drag across letter keys now swipes a word. It no longer slides from key to key. The existing **Swipe typing** switch, on by default, now covers these modes too, and turning it off brings slide-to-key back.
- A new word list for swiping, about 2 MB, built by a script from data already in the repository: common Nepali words with the Roman spellings people use for them.
- An accuracy check for each of the two modes, with floors set from measured results. The English swipe floors and the typing accuracy baseline do not move.
- **The first step is an engine-only prototype**, measured in both modes. Work on the iPhone and Android keyboards starts only if the maintainer says go after seeing the numbers.

Not in this change: Traditional (stays tap only), swiping inside inline code in the Nepali modes, joining a separately swiped ending to the word before it, several words in one swipe, words outside the list, a preview while the finger moves, and any other platform.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `phone-swipe-typing`: swiping works in Nepali + EN and All Nepali as well as English. New rules cover how the two languages compete, what the choices are, a half-typed Nepali word, sentence context, and the accuracy checks. Slide-to-key stays only where swiping is off.
- `learned-word-choices`: a tapped swipe choice counts as a pick, and a learned word that a swipe writes counts as a use once the person types on.

`phone-typing-modes` needs no change: it already rules out swipe typing in Traditional.

## Impact

- **Engine:** `engine/src/swipe.rs` gains a second word list and mixed ranking. The `swipe` and `swipeWarm` operations take a mode and the typing session, and the session gains one action that records a swiped word. A request without a mode answers exactly as today.
- **Data:** new generated file `engine/data/nepali-swipe.tsv` and its build script. It derives from the Nepali Wikipedia word counts (CC BY-SA 4.0), so it carries that licence and attribution. The dictionary pack and its manifest do not change.
- **Swift and Kotlin adapters:** the request and answer of a swipe in a Nepali mode.
- **iPhone and Android keyboards:** when a swipe may start, writing and replacing the word, session context, learning, and the warm-up.
- **Checks:** new `evaluation/nepali-swipe/`, run in CI and in `scripts/verify-local.sh`.
- **Size and memory:** about 2 MB more in each app that ships the engine, and at most 5 MB more memory on top of the English swipe list. The website build leaves the list out.
- No network use, no new dependency, no model and no new third-party source.
