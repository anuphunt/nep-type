# Design

## Context

`voice-typing-core` gives the engine `neptype_engine_voice_text(engine, raw, before,
after, mode, flags)`, which adds spacing and returns the text to insert, with the
unchanged transcript as candidate 0 when a word was changed. It reserves flag bits 0 and
1 for this change, defines bit 2 (Nepali digits in All Nepali mode) itself, and fixes the
order of the steps: number patterns, loanwords, All Nepali spelling, digit rendering,
spacing. That change is merged and archived: its contract is `openspec/specs/voice-text`,
its code `engine/src/voice.rs`, and the engine ABI version is 4.

What was checked in the repository on 2026-12-24, and again on 2026-12-25 against the merged core:

- `engine/data/english-nepali.tsv` maps 42,376 English words to a Nepali spelling. Read
  backwards it has 33,795 distinct Devanagari spellings, 3,477 of them shared by more
  than one English word (फोन → faughn, fauna, fawn, fone, phone). Most entries are
  derived from pronunciation; 231 pairs (`data/sources/english-nepali-reviewed.tsv`) are
  reviewed by hand. `number → नम्बर` is one of them.
- Nothing in the engine marks a Devanagari spelling as "only a loanword". कल is both
  `call` and an ordinary Nepali word.
- The engine has no Nepali number-word table. It renders 0–9 as ०–९ only in All Nepali mode (`engine/src/core.rs`: "Nepali + EN always keeps 0–9"). The same
  code writes `2082मा` as `२०८२मा` there, so digits with an ending need nothing new.
- `छ` (six) is also the verb "is", the commonest word in Nepali text, and it ends
  clauses. The model writes no punctuation, so a number rule that treats every `छ` as
  six would write `50006` for `पचास हजार छ`.
- A dictionary pack section cannot be added cheaply: the pack build needs private
  exports that are not in Git, a new section changes the pack fingerprint that shipped
  packs are checked against, and CI fetches the pack instead of building it.
  `english-nepali.tsv` avoids all of that by being compiled into the engine.
- The typing accuracy sentences (`evaluation/realtext`) contain no सय, हजार, लाख or
  दशमलव at all, and their own header says engine data must never be tuned on them.
- Typing writes an English word with a joined ending in Devanagari in Nepali + EN mode
  (`phonema` → फोनमा, `officeko` → अफिसको) and with a separate ending in both scripts
  (`phone ma` → `phone मा`). So leaving `फोनमा` as the model wrote it is what typing gives,
  and a later rule for it would first have to change that convention.

What was measured. The maintainer's 66 s recording: of 29 English words, 21 in Latin
letters, 5 as the right word in Devanagari (फोन, कल, प्रोजेक्ट, वाइफाइ, फेसबुक), 3 wrong. For
task 1.1, 991 clips of the FLEURS Nepali test and dev splits were run through the voice
library on 2026-12-25, 165 of them with numerals. The 40 clips the accuracy check scores
were left out, so that the rules are not fitted to them. No mixed recording exists yet.

- **Numbers always come out as words**, mostly in the short-vowel spelling (बिस, तिस,
  चालिस, पच्चिस, तिन), and often right: दुई हजार सत्र, उन्नाइस सय नब्बेमा, एक लाख दस हजार.
- **The last word of a year is often garbled**, in more than a dozen of the clips: उन्नाइस सय
  followed by गानब्बेमा, सर्सठको, सरासटीको, त्रिशा टिमा, क्षेत्रसम्म, छात्र सम्ममा; एडिमा for "AD". A rule
  that wrote the readable part would give `1900` for 1967. Two garbled-looking forms are
  steady and mean one number each: उनानब्बे (89, five times), सर्तिस (37, twice) and
  सरसट्ठी (67). Some are split in two: पन्चान नब्बे (95).
- **Endings sit on multipliers too**: चार सयबाट, अठार सयको, आठ लाखभन्दा.
- **Units and the decimal word are often in Latin letters**: `dollar`, `kilometer`,
  `millimeter`, `mile`, `point`; दशमलव also occurs, पोइन्ट and डबल never did, पेन्ट twice (it is
  also paint and pants, so it is not a decimal word). `zero` and `one` occur among Nepali
  number words. The model never wrote a digit by itself.
- **Hindi forms occur**: सौ once, and मिनट (also seen in Nepali text, but 22 times against
  445 for मिनेट in the engine's Wikipedia counts). They are recognition errors and are not
  added.
- **English words are mostly in Latin letters already** (design 9 of 9, report 7 of 7,
  website 6 of 6). Seed words seen in Devanagari: फोन, फिल्म, मोबाइल, ट्राफिक, फोटो, टाइम, कार, बस,
  कल, स्कुल, पुलिस, डाक्टर, भिसा, लोन, रोड, कोच, मिस and बैङ्क. Some of those were misheard Nepali
  or part of a split word (कार घरमा).

## Goals / Non-Goals

**Goals:**

- A figure the person dictated is written as a figure when it is clearly one.
- An English word the person said is written in English in Nepali + EN mode when the
  list is sure about it.
- A Nepali word is never turned into English, and an ordinary number word in a sentence
  is never turned into a digit. When a rule is unsure it leaves the words alone.
- Every change is one step from being undone, and both rules can be switched off.
- Regressions are measured on text, without audio.

**Non-Goals:**

- Correcting recognition errors. A wrong word stays wrong.
- Guessing from context with a statistical model. The rules are tables and patterns.
- Formatting (thousands separators, currency symbols, dates, phone number grouping).
- English number words in Latin letters (`twenty five`). The model writes single ones
  (`zero`, `one`); they need their own grammar. Here they only hold a run back.

## Decisions

### 1. Both rules live in the engine's transcript processor, behind flag bits

`NEPTYPE_VOICE_LOANWORDS = 1` and `NEPTYPE_VOICE_DIGITS = 2` are constants in
`shared/include/neptype_engine.h`, beside core's `NEPTYPE_VOICE_NEPALI_DIGITS = 4`. The
engine keeps no setting: each platform stores two settings, both on by default, and
passes the bits. That keeps the function a pure function of its arguments, which is what
makes the text-only check possible.

Order: number patterns are matched first, on the transcript's own words; the loanword
rule then runs on the words no number match used. It has to be this way round, because
unit and label words are often English loans written in Devanagari (नम्बर, मिनेट, किलो):
if loanwords ran first, `कोठा नम्बर सात` would become `कोठा number सात` and the label
would no longer match. For the same reason no word of the number table may be in the
loanword list; a test enforces it. So `नम्बर` and `मिनेट` always stay as the model wrote them, with either
flag.

The number rule applies in Nepali + EN and All Nepali mode. In English mode the function
adds spacing only, as core defines, and NepType's voice typing is not offered there.

Alternative considered: do this in the voice library. Rejected: it is language logic and
the project keeps language logic in `engine/`.

### 2. Loanwords come from a reviewed list, never from the derived data

`engine/data/voice-loanwords.tsv`, project-authored, MIT, columns: Devanagari spelling,
English spelling, note. A word is in it only if the maintainer agrees that in running Nepali
text this spelling is the English word and nothing else. One Devanagari spelling has one
English word; a spelling that could be two English words is left out, not guessed.

Seed: the 231 reviewed pairs, each checked again. Left out:

- also a Nepali word, or a sound-alike of one: कल, बस, जब, जुन, सर, सप, सरी, हाई, बाई, पास, योग,
  कपी, फलो, लेट, बिल, गोल, भोट, लोन, लाइक (लायक);
- two English words in one spelling: कोच, डेट, प्लेन, पेन, टेस्ट, मिस, लन्च (launch), कलर (collar,
  caller), सर्ट (sort), सेलरी (celery), पेपर (pepper), फ्रिज (freeze);
- the last part of Nepali compounds that the model splits: कार (पत्र कार, कला कार);
- titles, kinship words and words of institution names, where English letters inside a Nepali
  name are wrong: डाक्टर, इन्जिनियर, नर्स, मिनिस्टर, डाइरेक्टर, क्याप्टेन, म्याडम, आन्टी, अङ्कल, ब्रदर,
  सिस्टर, स्कुल, कलेज, क्याम्पस, युनिभर्सिटी, हस्पिटल, पुलिस, पार्टी, कमिटी, कम्पनी, क्लब, होटल,
  मेडिकल, मिडिया, प्रेस, रेडियो, टेलिभिजन, स्टेसन, रोड, बजेट;
- settled Nepali words with no other in use: month names, साइकल, टिकट, भिसा;
- in the number table: नम्बर, डिग्री.

Added to the seed: वाइफाइ, seen on the maintainer's recording, and बैङ्क, the spelling the
model wrote. `bank` is an institution word but stays in, because the maintainer's own read
sentence has "मेरो bank account". Each group is a judgement the maintainer can change word by
word in the pull request.

A test asks the engine whether typing the English word in Nepali + EN mode keeps it in Latin
letters, so voice never writes English where typing would not.

Growth: the voice accuracy check reports the English words of the read
set (issue 362) that came out in Devanagari; those spellings are the candidates for review.
The held-out set is never a source for this list or for the number words, so its score shows
whether the rules help with words nobody chose them for. So the list tracks what the model
actually does, not what a dictionary could do.

The rule replaces whole words only and only in Nepali + EN mode. In All Nepali mode the
person asked for Devanagari.

कल, and any other spelling that is also a Nepali word, is not in the list. That costs
some recall (the maintainer's "call" stays कल) and is the right side to err on. No test
can decide "is also a Nepali word" (फोन is in every Nepali word list), so it is the
reviewer's judgement, backed by the `unchanged` check below.

Nepali only: the list holds Nepali spellings of English words. No Hindi spellings are
added even where the model's vocabulary, which descends from a Hindi model, could
produce them; if the model writes a Hindi-style spelling that is recorded as a
recognition error, not added to the list.

### 3. Number words become digits only where they are clearly a figure

`engine/data/nepali-number-words.tsv`, project-authored, MIT, one row per value or kind:
the Nepali number words 0 to 99 with their spelling variants; the multipliers; and the
decimal words, blocking words, units, labels, counters, spans, joining words, endings and
lookalikes that the spec lists. Nepali forms only, beside the Latin-letter words the spec names. 100 has no
word of its own: it is एक सय.

**Runs.** The rule looks at maximal runs: the longest stretch of adjacent words that are
number words, multipliers, decimal words or blocking words. A run is converted only if the
whole run matches exactly one pattern below and nothing in "Partly heard" holds it back.
Otherwise every word of it stays. The rule never converts part of a run, which is what
keeps `दस पन्ध्र मिनेट` ("ten or fifteen minutes") from becoming `दस 15 मिनेट`.

| Pattern | Example | Result |
| --- | --- | --- |
| The run is one valid compound number of two or more words | पाँच सय, पाँच सय पच्चीस, दुई हजार बयासी, एक लाख पचास हजार | 500, 525, 2082, 150000 |
| The run is one number word, directly before a unit word | पाँच बजे, बीस रुपैयाँ, दस प्रतिशत, पाँच dollar | 5 बजे, 20 रुपैयाँ, 10 प्रतिशत, 5 dollar |
| The run is one number word, directly after a label word | कोठा नम्बर सात | कोठा नम्बर 7 |
| The run is four or more single-digit words | नौ आठ चार एक दुई तीन | 984123 |
| The run is a number, a decimal word, then single-digit words or one word from 10 to 99 | तीन दशमलव पाँच, छ point पाँच, तीन दशमलव पच्चीस | 3.5, 6.5, 3.25 |

**Compound grammar.** As the spec gives it. एक सय बीस is 120, उन्नाइस सय नब्बे is 1990,
दुई हजार पाँच सय पचास is 2550. Two limits keep two numbers said one after the other from
being added up: more than nine सय only when that is the whole number (पच्चीस सय), and no सय
before हजार or लाख, where Nepali would use the next multiplier. Both `तिन हजार तेह्र सय`
(heard for "1000 to 1300") and `पाँच सय पाँच हजार` therefore stay. Two plain number words
side by side (बीस पच्चीस, बीस बयासी) are not a group, so approximations and years said as two
halves stay. There is no rounding and no separators: the digits are the value.

**Partly heard.** A number whose last word was garbled must not be written as the part that
was understood. The rule cannot recognise every garbled word, so it looks at what stands
next to the run:

- a next word that starts with a number word but is not in the table (`दुई हजार सातजना`), a
  `तिन` with an ending that is also the pronoun, or a neighbour that is only the beginning of
  a number word (`पन्चान नब्बे`), holds the run back;
- an amount could have gone on (`एक लाख पचास हज्जार` is 150000, not 100050), and a phone number or a
  decimal could have had another digit. They are converted only when the next word is one the
  engine knows from its Nepali word counts (`Dictionaries::frequency`; an ending of the list
  may be on it), in the table, Latin or missing. So `पाँच सय मान्छे` is `500 मान्छे` and
  `उन्नाइस सय गानब्बेमा` stays;
- the counts come from articles and hold misspelled number words a few times, so for a word one
  letter from a number word a count under 50 says nothing (`दुई हजार पाँच` before such a word may
  be 2500, not 2005). This needs no list of wrong forms;
- a run after an unknown word whose own first half stayed stays too (`पाँच हजर बीस`);
- 10 to 99 सय is mostly the start of a year, and garbled years also end as real words
  (`उन्नाइस सय क्षेत्रसम्म`). It is converted only with an ending, or before a unit, a counter,
  छ or nothing;
- छ after a run is read one word further: `पचास हजार छ` at the end, or before a word such as
  तर, is 50,000 and the verb, but in `एक सय छ जना`, `एक सय छ मान्छे` and `दुई हजार छ असोजमा`
  it may be the six. People count any noun, so the short list is of what follows the verb;
  होला, र and कि are not on it because they follow a number as easily.

What it costs: `पाँच सय` or `दुई हजार दस` before a rare name stays in words. What still slips through: a last
word garbled into an ordinary Nepali word after a thousand (`दुई हजार` + a wrong word).

**छ.** `छ` counts as the number six only when the next word is a multiplier or a unit
of time (छ सय, छ बजे), or inside a digit run or a decimal where it is not the last word.
Everywhere else it is the verb: it is not part of a run, so `पचास हजार छ` is `50000 छ`,
`तापक्रम तीन दशमलव पाँच छ` is `3.5 छ`, and `नम्बर छ` is unchanged. After a digit run it may as
well be the last digit of a phone number, and before one it is the verb of "my number is".
A phone number with a digit too few or too many is worse than one in words, so both stay.
Before other units it is as often the verb of the clause before (`महँगो छ किलोको दुई सय`), so
`छ रुपैयाँ` stays in words. `महँगो छ हजार रुपैयाँ` is still read as six thousand: an adjective before
छ and a multiplier cannot be told from a noun. After बाँकी, कति or a participle (भएको छ, हुँदै छ) it is the verb even when a unit follows, because
the model writes no full stop between two clauses. With an ending (`दुई हजार छमा`) it cannot be the verb and
is six.

**Endings.** A number word, a multiplier or a unit word may carry one ending from the list
in the spec. A number with an ending ends its run; the digits are written with the ending
attached, as it was spoken: दुई हजार बयासीमा is `2082मा`, पाँच बजेतिर is `5 बजेतिर`. पछि, अघि
and भन्दा are in the list because the model joins them (मिनटपछि, लाखभन्दा). नौका is a boat, and
तिन with most endings is the pronoun; those are listed as lookalikes. They are never a number,
and a run before one stays.
A single number word with an ending and no unit or label (पाँचमा) stays.

**Units, labels and counters.** The lists are short on purpose and are in the spec, not left
to the data file: money, clock time, dates, percentages and measures. Counters for people
and things (जना, वटा) and spans of time (दिन, घण्टा, महिना, वर्ष, साल) are not units, because
"एक जना", "एक दिन" and "दुई वटा" are normally written in words, and कक्षा is out because
"आज कक्षा छ" is ordinary. पैसा is out because it mostly means money (`एक पैसा छैन`, `मसँग छ
पैसा`), and एक मिनेट stays because it mostly means a moment. The labels are नम्बर and `number`.
After a label एक stays, and so does a number before a counter or a span of time: `नम्बर एक पटक
देऊ` is "give the number once".

**Joined numbers.** `दुई वा तीन बजे`, `दसदेखि पन्ध्र मिनेट` and `दुई वा तीन हजार` stay whole.
Writing only the second as digits would be half a change, and before a multiplier a wrong
one ("2 or 3000"); converting both needs a grammar for ranges. `छ सात सय` and `छ वा सात सय` are
such numbers too although छ is no run there, so a run right after छ stays. That keeps
`मेरो तलब छ पचास हजार` in words, which is an unusual order.

**एक after an amount.** `पाँच सय एक किलोको` is 500 for one kilo far more often than 501, and people
price anything (`एक सय एक प्लेटको`), so such a run is converted only at the end, before money
or before a percentage: `पाँच सय एक रुपैयाँ` is a usual gift, 501.

Everything else stays as words: a single number word with no unit or label, two or three
single-digit words in a row (दुई चार, एक दुई तीन: "a few", counting), a longer count up, down or in a loop (एक दुई तीन चार), a digit run that counts something (एक दुई चार पाँच जना), ordinals (पहिलो, दोस्रो: not in the table at all), a
decimal before a multiplier (तीन दशमलव पाँच लाख), and any run containing a blocking word.

Digits are produced as ASCII. Core then renders them: 0–9 in Nepali + EN mode, ०–९ in
All Nepali mode when the platform passes bit 2.

### 4. The transcript stays one step away

Either rule changing any word makes candidate 0 the unchanged transcript, which the
platform already offers as restore. There is one restore for the whole phrase, not one
per word: a phrase is short, and a per-word restore would need a new candidate model.
Which rule fired is not reported: core's analytics record which rules were switched on
and whether the transcript was restored.

### 5. Data is compiled in, not packed

Both files sit in `engine/data/` and are compiled into the engine with `include_str!`,
the way `english-nepali.tsv` is. No pack section, no manifest entry, no pack fingerprint
change, and a contributor can add a word with nothing but a text editor. The table
checks run in `cargo test`, which CI runs on every pull request: no duplicate spelling (देखि alone is in two lists, endings and joining words),
one English word per spelling, every value from 0 to 99 has a word, no word has two
values, no word of the number table in the loanword list.

Alternative considered: pinned dictionary sources in the pack. Rejected for the reasons
under Context.

### 6. A text-only check with a baseline

`evaluation/voice/normalization/`, run by its own script `scripts/verify-dictated-text.sh`
(the voice accuracy script needs audio and the model; this one needs only the engine):

- `cases.tsv`: transcript, mode, flags, expected output. Hand-written, sample text only,
  covering every pattern, every "stays as words" case, छ, endings, both modes and each
  flag combination.
- `ordinary.tsv`: hand-written ordinary Nepali sentences in which number words are used
  as words (clause-final छ, approximations, counting, एक दिन, दुई जना) and in which
  Nepali words that look like loanwords appear. With both flags on in Nepali + EN mode
  none of them may change at all.
- `unchanged`: both rules are run, flags on, Nepali + EN mode, over `ordinary.tsv` and
  the FLEURS Nepali reference sentences that `voice-typing-core` commits. Every word the
  rules change in the FLEURS sentences is written to a committed baseline file. The
  check fails when a change appears that is not in the baseline, so a new list entry
  that hits ordinary Nepali text is seen in the pull request diff, the way `verify.py`
  shows typing changes.

The typing accuracy sentences are not used: they have no number words to speak of, and
their rule against tuning on them should stay simple.

Once the rules exist, the voice accuracy check's engine step (which core runs with the
default flags) gives different output. The FLEURS references write English loans in
Devanagari, so there the loanword rule can only add errors; the number rule removes some.
The baseline is updated only if the total is better, with the reason in the pull request.
The text-only check runs in the engine test job on Linux, which already runs for every
change of the engine or of `evaluation/`. That job skips files named `scripts/*voice*`, which
the speech library's jobs cover, so the script has another name.

## Risks / Trade-offs

- [A Nepali word is turned into English] → Reviewed list only, the `unchanged` baseline,
  the restore choice, and the setting.
- [A figure is written where words were meant] → Whole-run matching, conservative
  patterns, short unit and label lists, the छ rule, restore, and the setting.
- [An amount or decimal that ends in छ is read without it] → Accepted; see Decision 3. A
  phone number is left in words instead.
- [The model garbles or spells number words in ways the table lacks, giving a partial
  figure] → The "Partly heard" rules of Decision 3; the spellings recorded for task 1.1;
  restore.
- [The lists need ongoing review] → Entries come from the accuracy check's report, so the
  work is bounded by what the model actually gets wrong.
- [Loanwords with Nepali endings (फोनमा) are not handled] → Same as typing; see Context.
- [The English words are chosen without mixed recordings] → Seed only for now; the read set
  adds words when it exists, and the held-out set shows whether they help.
- [Two changes in one phrase share one restore] → Accepted for now; see Decision 4.

## Migration Plan

`voice-typing-core` is merged and ignores the two bits, so a platform may pass them before
this lands. No function, value or signature it defines changes. Rollback is turning the
platform defaults off or removing a bit's handling; no stored data is involved.

## Decided by the maintainer (2026-12-24)

- Counters stay out of the unit list: दस जना stays in words.
- A lone number word with no unit or label stays a word, whatever its value.
- One restore for the whole phrase.
- The maintainer reviews additions to the loanword list.
- Digits with an ending are written without a space: `2082मा`.

## Open Questions

None that block this change. For the maintainer to look at in the pull request: the loanword
list word by word (bank in, school, police and doctor out), and whether मिनट should count as
a unit although it is mainly the Hindi spelling.
