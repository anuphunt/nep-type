## Context

`candidates` and `context_until` lowercase a word before every lookup. `keeps_inner_capital` decides only whether the word is literal. A keyboard `Session` accepts one word with a short list of marks (`parts`); anything else becomes one literal choice, although `render` handles much of the same text in a document. The spelling rules already have what is needed to judge a reading: `reading_cost` (0 for exact letters, 4 for an added aspirate or आ, 20 and up for a changed vowel) and word counts.

A test over 8,139 common words with ट ठ ड ढ ण (9,672 spellings with the capital inside) gave the right word first for 84.8%, a first choice that contradicts the capital for 295, and no suggestions for 436.

## Goals / Non-Goals

**Goals:** use what the person typed on purpose, in the engine only, with a keyboard session following the document rules for the same text, and no loss on the accuracy check.

**Non-Goals:**
- Reading a capital first letter as ट, ड or ण (`Dar`). Phones write it at a sentence start.
- Changing `kam`, `hal` and other spellings where the आ word is more common (#45 decided this).
- 6 for छ (`6aina`), ITRANS signs other than the listed capitals, Hindi, and new dictionary data.
- Windows and Linux ask the engine for each word without a session, so there a number committed earlier and a kept pick have no effect. iPhone and Android use the session but select only just before a commit, so a kept pick shows on the Mac input source only. Changing those frontends is other work.
- Converting English stems with a hyphenated ending (`office-ma`).

## Decisions

### 1. One module, `signals.rs`, over the existing lists
`candidates` stays the only entry point: it builds the list for the lowercase key as today, then applies the signals of the typed form, after every other ordering rule. Learned words are applied later still, as today. Scoring capitals inside the reading search was considered; it would touch every cached path keyed by lowercase text. Reordering reaches the same words, since 288 of the 295 wrong first choices already list a word that agrees.

Agreement is checked by lining up the t/d and n letters of the Roman word with the त-, द- and न-series letters of the choice. It holds when every capital meets its letter. The first common Nepali word leads the agreeing choices: `patan` lists the rare पटन (3) before पाटन (360), and `not` lists नट, which the letters do not spell, before नोट. Taking the most common word instead was rejected: it would put मीठो before the reviewed मिठो. A, I, U and S need at least as many matching signs in the choice as typed capitals.

When nothing agrees, the letters that a T, D or N lines up with are replaced in the best lowercase reading (गने → गणे). If they cannot be lined up, the letter-by-letter reading is used. This keeps the reading's vowels, which a plain letter table gets wrong (`raNe`).

### 2. What stays literal
The spec gives the order. A common Nepali word comes before the English-parts test because `pa` and `tan` are both English words. Only `T`, `D` and `N` may build a word no list has, since the other capitals appear in units and names (`mAh`, `sitaRam`). The names in `inner_capitals.rs` are the regression list.

### 3. Sentences
`context_until` keeps lowercase evidence. For a word with an accepted signal, a kept unit, or a short form with an ending, the preferred word is the first of `candidates`, set before the sentence rules, and those rules skip it because the person already said which word it is. A word with a capital first letter is not such a word: where Nepali + EN keeps it in Roman letters (`TikTok`), it still does.

### 4. Tokens
`tokens` splits what is now one literal: a pair of sure Nepali words becomes one token for each part; a number with a counting word becomes a token for the letters only, so the digits are plain text. `nepali_digit_positions` and `Session::composing_text` both keep the digits of any piece with a letter, so both learn to pass a number joined to a counting word or ending. The test in `digit_keys.rs` that keeps `3baje` as typed changes to `३बजे`; `5kg` stays. Everything else stays literal. "Sure" means a reviewed word, or a trusted word seen at least 20 times that reads naturally from the letters, and not a word of the common English lists.

A pair with `/`, `~`, `.` or `\` directly beside it is a path and is not split; a full stop at the end of a sentence is no path. A name right after `@` becomes literal.

### 5. Sessions
`parts` keeps its fast path with the longer mark lists. For other text without a character that marks an address or code, the session uses `tokens`: if none is literal, everything before the last token is rendered and the choices are those of the last token. So the session follows the document rule instead of having its own.

`Session` gains stored fields with defaults, so older stored state still loads: `after_number`, set when a number is committed with its context and cleared by any other commit or reset; `picked`, the selected word and its Roman, set when typing continues after a selection; and the earlier part of joined text with the text shown for it, dropped when a deletion reaches it.

`Session::parts` and `learning::word_parts` read one shared list of marks, so a pick is learned for every word the session accepts.

### 6. Learned keys
The key follows the shape of the word, not whether the engine reads its capitals, so each frontend can form it without a language rule: a capital after the first letter and at least one small letter keep the capitals. Falling back to the lowercase key was rejected: the frontends would need the agreement rule, and a fallback word could not be overridden. The table version stays 1. An earlier app reading a newer table drops keys with capitals and keeps the rest, which is the existing rule for entries outside the limits. Swift, Kotlin and the Windows `learned_store.h` form the same key.

### 7. Exact readings by count
The exact reading wins only by being more common, which keeps काम for `kam` (5,744 against 3,516) and changes `kar` (कर 667 against कार 195). A reviewed word keeps its place, because encyclopedia counts mislead for everyday words: दल is five times as common as दाल, but `dal bhat` is दाल भात. `chin` is the one named exception (चीन 1,381 against छिन 175); `mixed_english.rs` pins छिन today and that test changes. A first choice that changes a typed vowel (`rok` as रक) gives way to a common exact reading, unless it is far more common (कसरी for `kesari`). Choices with no reading cost come from rules of their own (मःमः, गई, गाउँ) and stay, and so do English loans. `chin` is छिन after a count (`ek chin`) and closing a clause after a feminine word. `chori` is decided by its neighbours, as `pani` and `satta` are today.

## Risks / Trade-offs

- [A new name with capitals is read as Nepali] → the typed letters stay a choice, and one pick on a keyboard writes them; parts that are English words are caught.
- [Exact readings change a word people expect] → the accuracy check must show no loss, and every changed first choice among common words is listed and read.
- [A pair of English-looking Nepali words stays Roman] → preferred over changing a path or an English pair.
- [More work per key] → signals run only for words with capitals, marks or digits; the exact-reading rule runs once per cached word.
