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

### 4. Capitals convert together or not at all
Converting each well-known word by itself half converts names: `अनुप DHAKAL`, `नेपाल RASTRA BANK`. So the words of a run decide together, and only a word that no name or headline is likely to be made of can say that a run is Nepali: a pronoun, a question word, a verb form, a word with a Nepali ending. The list lives in `signals.rs` and is matched on the Nepali word, so every usual Roman spelling of it counts. `HAMRO PATRO` and `MERO SHARE` do start with one; the first converts whole, and the second is read as `MERO OFFICE` is.

Once a run is Nepali its words are lowered in a copy of the text, so the sentence rules read them as small letters, and what they leave in Roman gets its capitals back. This reads surnames such as `DHAKAL` too, which the reviewed list alone left out. Reviewed alone is not enough for the words that do convert, because it also holds the Devanagari of English words (`oncology`, `aqua`), so a word an English list has must be seen 100 times.

A keyboard cannot change a word it has written. So the first words wait for a plain one and stay as typed until then: `ANUP GHAR GAYO` is `ANUP GHAR गयो` on a keyboard and `अनुप घर गयो` in a document. Making the document copy the keyboard was rejected, because it would only make the document worse. Converting nouns (`GHAR`, `PAISA`) at the start was rejected too, because they start names of shops and companies as often (`GHAR JAGGA REAL ESTATE`, `KHANA HOUSE`), and leaving letters as typed loses nothing: the Nepali word is the second choice. The session keeps one stored flag, set and cleared with `context`, because `context` holds only four words.

Cost: a Nepali sentence typed with Caps Lock that starts with a name or noun keeps that word in Roman on a keyboard, and a phrase with no plain word at all (`RATO GAADI`) stays Roman, as it did before this change.

### 5. Short forms before an ending in capitals
`TVMA` has nothing that marks where the ending starts, so a fixed list of short forms is needed. It lives in `signals.rs`. A reviewed Nepali word wins over it.

### 6. Capital first letter
Second place helps the person who meant it on every platform and cannot change a word at a sentence start. `N` is left out because Nepali words do not start with ण.

## Risks / Trade-offs

- [A name is read as Nepali] → the typed letters stay a choice, and every code name in this repository is compared before and after.
- [A short form is a reviewed word] → tests list common Nepali and world short forms.
- [More lookups per key] → only for words with capitals. The choices for a spelling are kept, so its several checks look it up once. A word read under two spellings (`aMgreji`: `amgreji`, `angreji`) still needs two full lookups, so the spelling model skips every chain whose start it does not hold; its scores are the same.
