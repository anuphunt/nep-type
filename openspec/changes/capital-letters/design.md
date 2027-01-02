## Context

`signals.rs` sorts a word with a capital inside into Nepali, Name or Unfinished, then reorders the choices for its lowercase letters. Capitals outside `TDNSRAIUMH`, and two capitals at the end, always make it a Name, which has no suggestions. A word all in capitals is only lowercased, and Nepali + EN puts the Roman letters first.

People use three conventions. Converters and ITRANS write ट ठ ड ढ ण ष as `T Th D Dh N Sh` and long vowels as `A I U`. Romanized keyboard layouts put ख घ छ झ फ भ on Shift with `K G C J P B`. Everyone else uses capitals for sentences, names, short forms, or by accident.

Of 1,473 code names sampled from this repository's own source, 12 are written in Nepali today. The names would nearly all have *some* Nepali reading in small letters, so a reading alone is never enough evidence; a common word is.

## Goals / Non-Goals

**Goals:** every pattern in the proposal gives the Nepali word first or among the choices, with no name, code, unit or short form lost.

**Non-Goals:**
- `T` as थ and `S` as श, as the Romanized layout has them. They contradict the converters' ट and ष. Those words stay among the choices.
- A capital first letter deciding the first choice. Phones write it at sentence starts.
- Telling the engine whether Shift was pressed by hand. It would change every app and the C ABI.
- Signs that are not capitals (`~n`, `.n`, `R^i`), and capitals in English mode, which `english-autocorrect` covers.

## Decisions

### 1. Evidence is a common Nepali word
Only `T`, `D` and `N` may still build a word no list has. Every new reading needs a common Nepali word, as the spec defines it. This is what keeps `getKey`, `userCount` and `webPage` as typed.

### 2. Two passes: the named letter, then a slip
The first pass asks for a word that has every named letter (`suKa` → सुख). The second, after the rules for names, asks only for a sure word from the small letters (`saBai` → सबै). Sure is the stricter existing test, and it follows the English-parts and three-letter-parts rules, so `sitaRam` and `onTap` never reach it. One pass that ignored disagreement was rejected: `gaNe` would become गने.

### 3. Respelling instead of new data
A breathy capital with no `h` after it is looked up with one (`suKa` as `sukha`), `R` before a consonant as `ri`, `M` before a consonant other than `p`, `b`, `m` as `n`, and `GY` as `gy`. The choices for the respelled letters join the list before agreement is checked. Main already has पृथ्वी for `prithvi`, अंग्रेजी for `angreji` and विज्ञान for `vigyan`.

### 4. All capitals use the reviewed list
A word of four or more letters is written in Nepali when it, or it before a Nepali ending, is a *reviewed* word that Nepali text really uses. Reviewed alone is not enough, because it also holds the Devanagari of English words (`oncology`, `aqua`), so a word an English list has must be seen 100 times. Reviewed holds `mero`, `ghar`, `ramro`, `nepal` and `kathmandu`, and not `nato`, `fifa`, `nasa`, `nepse`, `sebon` or `saarc`, which the trusted list would let through. Words of two or three letters (`MA`, `CHA`) are as likely short forms, so they need a Nepali word in capitals before them in the sentence. The document walks its words for this. The session keeps one stored flag, set and cleared with `context`, because `context` holds only four words. The words found are lowered in a copy of the text, so the sentence rules treat them as small letters, and what they leave in Roman gets its capitals back.

Cost: someone who wants `NEPAL` in Roman letters in Nepali + EN has to pick it, as for `nepal` today. That pick is not learned: both spellings share one key, so it would also turn `nepal` Roman. An English headline with a Nepali name becomes mixed (`BREAKING NEWS FROM नेपाल`), as it does in small letters. Waiting for a whole sentence was rejected, because on a keyboard the first words would already be written in Roman.

### 5. Short forms before an ending in capitals
`TVMA` has nothing that marks where the ending starts, so a fixed list of short forms is needed. It lives in `signals.rs`. A reviewed Nepali word wins over it.

### 6. Capital first letter
Second place helps the person who meant it on every platform and cannot change a word at a sentence start. `N` is left out because Nepali words do not start with ण.

## Risks / Trade-offs

- [A name is read as Nepali] → the typed letters stay a choice, and every code name in this repository is compared before and after.
- [A short form is a reviewed word] → tests list common Nepali and world short forms.
- [More lookups per key] → only for words with capitals, and results are cached as today.
