# NepType accuracy log

Running log for the work in `docs/ACCURACY_PLAN.md`. Numbers are first-choice word
accuracy from `python3 evaluation/realtext/run.py` (mixed mode unless stated) and first
match on Nepalipi's balanced public sample from `python3 evaluation/nepalipi/run.py`.

Test-set batches (each `evaluation/realtext/sentences*.tsv` file is one batch):

- **Batch 1** `sentences.tsv`: the original 116 sentences (LLM-written, owner review
  pending). The owner's targets refer to this batch.
- **Batch 2** `sentences-2-context.tsv`: 40 sentences for `ma` and `pani`, written
  before the step 1 fix. Unreviewed.
- Later batches are listed in the step that added them.

Step 0 (owner review of the test set) is the owner's and was skipped.

## Starting point (branch head 1fd7dc8)

| Set | chat | everyday | formal | all | top 5 |
|---|---|---|---|---|---|
| Batch 1, mixed | 90.7% | 82.3% | 53.3% | 70.3% | 82.5% |
| Batch 1, All Nepali | 90.7% | 82.8% | 54.6% | 71.1% | 82.5% |
| Batch 2, mixed | 75.8% | 70.5% | 58.5% | 68.3% | 89.8% |

Nepalipi balanced-2000 first match: All Nepali 52.15%, mixed 46.25% (Nepalipi 2.4.8:
54.75%).

## Step 1: context for `ma` and `pani` (done)

**What changed.** `context()` in `engine/src/core.rs` now looks at neighbouring words:

- `ma` is म at the start of a clause, after a clause opener (ra, ani, tara, aaja,
  bholi, ke, kina…), after a word ending in -lai, after a finished verb (the previous
  word's chosen spelling ends in छ, छु, छन्, थियो, -यो…), and after a single letter
  (a list of letters such as "pa pha ba bha ma"). After any other word it is मा. The
  other spelling stays second in the suggestions.
- `pani` is पानी when the word before is about water (chiso, tato, sapha, ek, gilas…)
  or the word after is (paryo, parcha, khanu, piu…, ma, ko, le), unless the word before
  is a pronoun or possessive (ma pani, timi pani, mero pani), where it is पनि.
- In the keyboard only earlier words are known, so the "word after" half applies to
  whole-text conversion (the pad and website); `ma` after a noun works while typing.
- New test file `engine/tests/context_words.rs` (own examples, none from the test sets).
- `evaluation/realtext/run.py` now reads every batch, reports each separately and
  reports `ma` and `pani` one by one.
- Article `type-nepali-and-english-together` claimed that `mero bag ma phone chha.`
  gives `मेरो bag म phone छ।`. That is no longer true, so its example and the paragraph
  (English and Nepali) now say ma after a word gives मा, and maa still works. This only
  reaches the live site when the branch is merged.
- `scripts/regenerate-baseline.sh` regenerates the snapshot and lists changed outputs:
  0 of 2,286 outputs changed (no case had `ma` after a noun or watery `pani`).

**Numbers (first choice).**

| Set | chat | everyday | formal | all | top 5 |
|---|---|---|---|---|---|
| Batch 1, mixed, before | 90.7% | 82.3% | 53.3% | 70.3% | 82.5% |
| Batch 1, mixed, after | 93.8% | 88.0% | 56.6% | 74.4% | 82.5% |
| Batch 1, All Nepali, after | 93.8% | 88.5% | 57.9% | 75.2% | 82.5% |
| Batch 2, mixed, before | 75.8% | 70.5% | 58.5% | 68.3% | 89.8% |
| Batch 2, mixed, after | 90.3% | 84.6% | 73.8% | 82.9% | 89.8% |

`ma`: 31/74 → 74/74. `pani`: 10/27 → 23/27. Together 41/101 → 97/101 (96%), above the
plan's 90%; `pani` alone is 85%. Nepalipi is unchanged (it scores single words, with no
context): All Nepali 52.15%, mixed 46.25%.

**Remaining `pani` misses** need meaning, not neighbours: "nadi ko pani chiso cha",
"chhana bata pani chuhincha", "dhara ma pani aayena", "khola ko pani dhamilo". Wikipedia
counts argue against a "ko pani → पानी" rule (को पनि 45, को पानी 6). A window that looks for
water nouns (nadi, khola, dhara, chhana) a few words back would catch them; it is left
out because it would be written from misses already seen, and needs a fresh batch first.

**Other things seen in the misses.** थिए/थिएँ and छौ/छौँ depend on the subject (janata
… thiye → थिए; hami … chhau → छौँ); a subject-agreement rule is possible later. Joining
को, ले, लाई, बाट, हरू to the word before (standard spelling) would need the scorer and
the test sets to treat "घर को" and "घरको" as the same; nothing was changed.

**Next.** Step 2 as planned: most remaining misses (formal especially) are words like
समाज, नागरिक, विकास where the engine has no idea which reading is a real, common word.

## Step 2a: choosing the word-list source

| Source | Licence | Commercial redistribution of a derived word-frequency list | Size | Spelling sample |
|---|---|---|---|---|
| Nepali Wikipedia, dump 2026-12-01 (`newiki-20261201-pages-articles.xml.bz2`, SHA-1 3df9c383451ca0d277b377c7efef7c2509d63d4b) | CC BY-SA 4.0 | Yes, with attribution and the list itself under CC BY-SA | 30,531 articles, 6.35 million words, 391,730 distinct; 109,913 seen 3+ times | About 97 of 100 clean among the 20,000 most frequent, about 90 of 100 in the rest (sample of 200, judged by Claude, not a Nepali reader) |
| Large Scale Nepali Text Corpus (Lamsal, IEEE DataPort, news sites) | No standard licence; the description says non-commercial research only and the articles belong to the publishers | No | 90+ million words | Not measured |
| Leipzig Corpora Collection, Nepali news/web | Frequency lists reported as CC BY 4.0 (second-hand, on Wiktionary); terms page not confirmed | Unclear | Not checked | Not measured |

**Choice: Nepali Wikipedia.** It is the only candidate whose licence clearly allows
shipping a derived list in a commercial app. It is small and leans formal and
encyclopaedic (म is rare, chat words are thin), which suits the formal gap this step is
for. Leipzig could be added later if the owner confirms its terms. Sample misspellings
seen: आफनो, एतिहासिक, पैंसा, भईरहेका, हिडेपछि; these are much rarer than their correct
forms, so ranking by count should keep them behind. Source notes are in
`data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt`.

**Batch 3** `sentences-3-general.tsv` (44 sentences: chat, everyday, news-style formal)
was written and committed (6ff752b) before any step 2 code, without looking at the
engine's output for it, as a held-out check for this step. Baseline with the step 1
engine: chat 95.8%, everyday 85.5%, formal 60.4%, all 75.4%.

## Step 2b/2c: trusted word list in the engine (done)

**Data.** `scripts/build-trusted-wordlist.py` reads the Wikipedia dump, strips markup,
tables, templates and references, splits Devanagari words (NFC, joiners removed) and
keeps the 109,913 words seen at least 3 times, sorted by UTF-8 bytes with their counts:
`engine/data/trusted-words.tsv`, 2.83 MB (0.54 MB gzipped). The header line records the
dump name, SHA-1, article and word counts and the licence. Attribution:
`data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt`. The dump itself is in `build/wordlist/`
(ignored by Git).

**Engine.**

- `dictionary.rs`: the list is embedded with `include_str!` and searched in place by
  binary search (`frequency`, `trusted_starts`); nothing is loaded into a table, which
  matters for the iOS keyboard's memory limit.
- `fallback.rs`: the reading search is shared; `trusted()` finds trusted words the
  Roman letters can be read as, with their reading cost. A word scores
  `cost − 4 × ln(count)` (counts below 5 get no bonus). `promoted()` puts the best
  trusted word before the spelling that would otherwise be first when it scores better,
  with these guards:
  - reviewed entries and `common-spelling-preferences.json` always win;
  - inputs of 3 letters or fewer are letters or syllables and are never reordered
    (ka stays क, am stays अम);
  - a typed ii/ee/uu/oo must stay long and a doubled consonant must stay joined
    (ghuu, kk);
  - over a generated entry, the trusted word needs at least 20 appearances and 10 times
    the generated entry's own count (आएँ "I came" must not become आएन "did not come";
    भइसकेको must not become भैसकेको; पक्यो must not become पाक्यो).
- `core.rs`: `base()` puts the promoted word first, and trusted words are listed before
  the old 2.4 million list's words, never the other way round. In `context()` a promoted
  word counts as Nepali evidence and becomes the sentence choice, except for Roman words
  that are also English words (otherwise "we had tea" gave हाड and "photo" became फोटो
  in mixed mode).

**Calibration (no test-set data).** `evaluation/wordlist/devset.py` samples 4,000
Wikipedia words by frequency and types each one with randomly chosen casual habits
(a or aa for ा, s or sh for श/ष, b, v or w for व, dropped short a, missing ँ…); the
4,505 words that appear in either test set are excluded. A second guard set is every
12th reviewed dictionary entry (5,274), scored as if the entry did not exist.
`engine/examples/calibration_pool.rs` dumps candidates; `evaluation/wordlist/calibrate.py`
grid-searches the weights.

| Setting | Synthetic dev (4,000) | Reviewed-entry guard (5,274) |
|---|---|---|
| Before (step 1 engine) | 47.9% | 98.4% |
| weight 4, min count 5, no guards | 85.5% | 96.6% |
| + short-input and spelled-out guards, 20 and 10× over generated (shipped) | 82.2% | 97.9% |

The synthetic set favours Wikipedia words and the guard set favours the old generated
table, so the weight was chosen where both are reasonable. The guards cost about 3
points on the synthetic set; they were added because of regressions found in the
snapshot and the website's article examples, not because of test-set results.

**Numbers (first choice).**

| Set | Mode | chat | everyday | formal | all | top 5 | whole sentences |
|---|---|---|---|---|---|---|---|
| Batch 1, before (step 1) | mixed | 93.8% | 88.0% | 56.6% | 74.4% | 82.5% | 53/116 |
| Batch 1, after | mixed | 95.3% | 93.3% | 91.4% | 92.8% | 97.8% | 84/116 |
| Batch 1, after | All Nepali | 95.3% | 93.8% | 92.7% | 93.6% | 97.8% | 86/116 |
| Batch 2, before | mixed | 90.3% | 84.6% | 73.8% | 82.9% | 89.8% | 16/40 |
| Batch 2, after | mixed | 93.5% | 91.0% | 93.8% | 92.7% | 97.1% | 28/40 |
| Batch 3 (held out), before | mixed | 95.8% | 85.5% | 60.4% | 75.4% | 83.3% | 19/44 |
| Batch 3 (held out), after | mixed | 95.8% | 92.8% | 95.5% | 94.7% | 97.4% | 34/44 |

During the work an earlier version without the guards scored batch 1 94.2% (formal
93.0%); the guards were kept although they cost about 1 point there, because they fix
real regressions elsewhere and were chosen on the dev sets.

Nepalipi first match (NepType All Nepali / mixed; Nepalipi 2.4.8 for comparison):

| Suite | Before | After | Nepalipi 2.4.8 |
|---|---|---|---|
| Balanced public sample (2,000) | 52.15% / 46.25% | **57.75%** / 50.75% | 54.75% |
| Public union (4,092) | | 57.92% / 51.22% | 54.08% |
| Frequent-word corpus (2,000) | 72.45% / 70.55% | 78.60% / 76.55% | 78.50% |
| Named entities (2,000) | 31.00% / 21.65% | 36.50% / 24.90% | 28.95% |

All Nepali mode is now above Nepalipi on the balanced sample. Mixed mode is not: on
single words with no context, mixed mode keeps any word found in the English word
list in Roman letters (yes, dar, jan, mahila…). This gain does not come from the old
2.4 million list: that list was used before and still only follows the plain reading.

**Snapshot.** 57 of 2,286 outputs differ from main (27 mixed-mode, the rest All Nepali
mode). All were read. Improvements include प्रणाम, नगरपालिका, तयार, समूहद्वारा,
हिमालहरूमा, हेलो, फस्ट. Debatable: skine → सकिने, laginch → लगिन्छ (from लागिन्छ),
bhutani → भुटानी, and All Nepali "Dr." → दर.

**Other changes in this step.**

- `kei` and `koi` added to `common-spelling-preferences.json` with the spellings that
  `shared/fixtures/common-words.tsv` (2026-11-29) already required (केही/केइ, कोही/कोइ);
  the word list had put कै and Hindi कोई first. Note: `koi` also occurs in batch 2, where
  it now scores right because of this entry. Manifest source hash updated.
- Three engine tests in `engine/tests/fallback.rs` pinned the old order (shiksha →
  शिक्ष, jawaharlal → plain reading, इतिहाशलाई first); they now state the new rule.
- Swift test `LocalExperienceTests` used "pani ma office janchu" as filler and
  expected पनि; since step 1 "pani ma" reads as पानी मा (in water). The filler is now
  "pani office janchu"; the test is about saved preferences, not this word.
- Website articles whose examples showed mistakes the engine no longer makes were
  updated in both languages (they reach the live site only on merge):
  `edit-nepali-paragraph-keep-spelling-choices` (yatra → यत्र replaced by gana → गान /
  gaanaa → गाना), `nepali-aa-long-vowel-roman-input` (gajar, taara, chhaata, haami now
  right; examples use saman/saamaan), `nepali-half-letters-roman-input` (kshtra gave
  क्षत्र; restored after the Hindi follow-up below), `nepali-short-long-vowels-roman-input` (khii now gives खी),
  `type-nepali-chandrabindu-roman-input` (daant now gives दाँत; example uses saanp),
  `nepali-transliteration-vs-translation` (All Nepali respellings, tirkha now right;
  example uses chhata → छत).

**Size.** WebAssembly 288,896,133 → 291,752,681 bytes (+2.86 MB, +1.0%); the macOS
shared library grows by the same amount. The old pack is unchanged.

**Remaining misses, grouped** (batch 1–3, mixed): unwritten ँ (jadai, chado, pakaudai,
hidna, paunda, jaadina); b typed for व (bidyarthi, bisaya, bidyut, pratibedan,
sambidhan); ं before र/व/स (samrakshan, samvidhan); "ye" for ए (aayena, lyaye);
Nepali words left in Roman in mixed mode (yes, varga, riti, thiti, dar, jan, rog, mai);
person agreement (thiye थिए/थिएँ, chhau छौ/छौँ); and ambiguous pairs (shrota, palana,
chhana, tokyo).

**Next.** These groups are general reading rules and one mixed-mode decision. Because
they were found in the test-set misses, a fresh batch goes first (step 2d), then the
fix, reported per batch. That moves more than step 3 would right now.

## Step 2d (added): reading rules and the English decision (done)

**Change of plan.** The misses after step 2 were mostly a few general patterns, which
would move the score more than step 3. Because the patterns were found in test-set
misses, two new sets were written and committed first (1618a73): **batch 4**
`sentences-4-patterns.tsv` (36 sentences using the same patterns with other words) and
the step 4 **mixed set** `mixed-1.tsv` (30 Nepali-English sentences with separate mixed
and All Nepali answers; `run.py` reads its fourth column).

**What changed.**

- Reading rules (`fallback.rs`): a ँ that was not typed may follow a vowel before a
  consonant (cost 5, "jadai" → जाँदै); b may be read as व (cost 6, was 20);
  m before y, r, l, v, w, s or h may be read as ं (cost 2, "samvidhan" → संविधान);
  "ye" after a vowel may be read as ए (cost 3, "banayeko" → बनाएको). These only add
  readings; the trusted list decides between them.
- English decision (`core.rs`, `dictionary.rs`): `engine/data/english-common-words.txt`
  holds the 40,196 lower-case words of SCOWL sizes 10–35 (SCOWL 2020.12.07, permissive
  licence, notice in `data/sources/SCOWL-COPYRIGHT.txt`; built by
  `scripts/build-english-common.py`; 360 KB). A word that is in the big English list
  but not a common English word (dar, mahila, sharma) is written in Nepali when its
  Nepali reading is an ordinary reading of the letters, it has 4+ letters and the
  Nepali word appears 20+ times in the trusted list. This guess does not count as
  Nepali evidence for its neighbours: in the English test sentence "my mama said the
  baba was sleeping", बाबा (dad, a common Nepali word) must not pull the English "was"
  into Nepali. On its own and in Nepali sentences "baba" gives बाबा.

**Numbers (first choice, mixed mode unless stated).**

| Set | Before 2d | After 2d |
|---|---|---|
| Batch 1: chat / everyday / formal / all | 95.3 / 93.3 / 91.4 / 92.8% | 96.1 / 94.3 / 94.4 / **94.7%** |
| Batch 1, top 5 / whole sentences | 97.8% / 84 of 116 | 98.6% / 91 of 116 |
| Batch 1, All Nepali | 93.6% | 95.3% |
| Batch 2 | 92.7% | 95.1% |
| Batch 3 | 94.7% | 96.1% |
| Batch 4 (held out for 2d): chat / everyday / formal / all | 80.0 / 83.3 / 91.0 / 87.0% | 83.3 / 85.2 / 97.0 / **91.3%** |
| Mixed set, mixed mode | 92.0% | 92.8% |
| Mixed set, All Nepali mode | 64.8% | 65.6% |
| Synthetic dev / reviewed-entry guard | 82.2% / 97.9% | 83.8% / 97.9% |
| Nepalipi balanced, All Nepali / mixed | 57.75% / 50.75% | 57.70% / **53.05%** |

**Snapshot.** Six more outputs differ from main than after step 2, all improvements:
bissvama → विश्वमा, janbarima → जनवरीमा, banayeko → बनाएको (each in mixed and All
Nepali mode). An intermediate version also changed "Café" to कफ́ and, in the English
sentence "the baba was sleeping", "was" to वस; both were fixed before committing
(natural-reading check, no spread).

**Behaviour change to note for the owner.** Nepali surnames and words that the English
list contains (sharma, thapa, mahila) are now written in Nepali in mixed mode when
Wikipedia shows them as common Nepali words. The Swift test
`testNepaliSentenceStopsPreserveProtectedDots` expected "म Dr. Sharma सँग।"; it now
expects "म Dr. शर्मा सँग।" (the test is about the dot after Dr., which is unchanged).

**Why mixed mode stays below Nepalipi on its benchmark.** Of the balanced-sample words
that All Nepali mode gets right and mixed mode does not, 93 remain, and nearly all are
English words or foreign names (class, city, round, smith, detroit, orlando, felix).
Mixed mode keeps those in Roman letters on purpose, which the mixed set checks
(it would lose bus, hospital, photo and the like). Converting them would raise the
benchmark score by making mixed-language typing worse, so it was not done. All Nepali
mode, which writes every word in Nepali, is 57.70% against Nepalipi's 54.75%.

**Remaining misses** (batches 1–4): chat verb forms Wikipedia lacks (जाँदैन, हाँस्दै,
पकाउँदै, हिँड्न: the generated entry wins and the word list has no evidence); person
agreement (गए/गएँ, थिए/थिएँ, छौ/छौँ, पुग्यौँ); 3-letter Nepali words the English list
contains (dar, jan, rog, mai: the rule needs 4+ letters; relaxing it after seeing batch
4 would be tuning, so it waits for a fresh batch); hyphenated compounds such as
riti-thiti, which the tokenizer treats as literal; Nepali particles pulled into English
next to English words in the mixed set (ma, malai, le); and ambiguous pairs (kar कर/कार,
saman सामान/समान, madhyam).

## Step 3: audit of first choices for the most-typed words (done)

**How.** `evaluation/wordlist/audit.py` takes the 3,000 most frequent words in the trusted
list (test-set words left out), types each one casually (a for ा, short a dropped,
chandrabindu left out) and carefully (aa for ा, chandrabindu as n), and checks the
engine's first Nepali suggestion. No LLM judge was used (no API key); the review below
is by Claude and needs the owner's check.

| Engine | Casual typing | Careful typing |
|---|---|---|
| Start of this work (1fd7dc8) | 1,247 / 2,997 = 41.6% | 1,836 / 2,997 = 61.3% |
| After step 2d (d0085b1) | 2,663 = 88.9% | 2,757 = 92.0% |
| After step 3 corrections | 2,686 = 89.6% | 2,773 = 92.5% |

Caveat: these are Wikipedia words, so this audit naturally favours the Wikipedia list;
read it as "the most frequent words come out right", not as general accuracy.

**What the misses showed.** Of 412 distinct misses after step 2d, 64 were blocked by a
reviewed entry, 164 by a generated entry and 184 had no entry. Many are not mistakes:
a Roman form that spells two common words (kam काम/कम, bhai भाइ/भई, dal दाल/दल,
tara तर/तारा) or a standard spelling against a Wikipedia variant (छन् against छन,
लागि against लागी, माथि against माथी, तीन against तिन). The reviewed entries also had
systematic faults, which nothing else can override because reviewed entries always win.
Scanning all 63,276 reviewed keys (`engine/examples/calibration_pool.rs -- 1`) found
three kinds, mostly in keys starting with "a" (it looks like one damaged batch):

- a stray visarga: agrasar → अग्रसरः, anchal → अञ्चलः, aktobar → अक्टोबरः;
- the abbreviation sign: ji → जी॰, je → जे॰, si → सी॰;
- spellings that never occur in Wikipedia while an ordinary reading is common:
  adhikaar → अंधिकार (अधिकार 2,537), aakraman → अक्रमण (आक्रमण 1,928),
  sambhaw → शम्भव (सम्भव 404), atyadhik → अत्त्याधिक, agyat → अज्ञात्त.

**Corrections.** `evaluation/wordlist/audit_corrections.py` applies three conservative
rules (listed in its docstring) and wrote 120 corrections into
`engine/data/common-spelling-preferences.json` (27 visarga, 11 abbreviation, 82 unseen),
with the correct spelling first and the old spellings kept after it. Spellings ending
in ँ or ं were skipped (pade पढेँ "I read" would otherwise have become पाँडे; Wikipedia
has few first-person verbs). **Every correction is listed in
`data/review/spelling-audit-2026-12-05.tsv` with its evidence and an empty "owner
check" column; none has been checked by a Nepali reader.** Manifest source hash
updated.

Two corrected keys also appear in the test sets: adhikar (batch 1) and agami
(batch 3). They were found by the rule over all reviewed keys, not picked from the
tests; they account for the whole real-sentence change below.

**Numbers (first choice, mixed mode).** Batch 1: 94.7% → 94.8% (formal 94.4 → 94.7;
the change is adhikar). Batch 3: 96.1% → 96.5% (agami). Batches 2 and 4 and the mixed
set unchanged. Nepalipi balanced: All Nepali 57.70%, mixed 53.05% (unchanged).
No snapshot output changed.

**Next.** Step 4 is partly done (mixed set, batches 2–4). The remaining step-4 work
needs people: real typed lines from the owner and others, and the owner's review of
the LLM-written answers. Step 5 (built-in model) is a decision; the offline
measurements follow.

## Step 4: strengthening the test set (partly done; the rest needs people)

**Done.**

- Mixed Nepali-English sets with separate answers for mixed and All Nepali mode:
  `mixed-1.tsv` (30 sentences, added before step 2d) and `mixed-2.tsv` (15 sentences,
  added after every engine change and used for no decision). `run.py` reads the
  fourth column.
- Batches 2, 3 and 4 (see steps 1, 2 and 2d), each added before the change it measures.
- **Batch 5** `sentences-5-final.tsv` (41 sentences, new topics: health, sport, weather,
  farming, festivals, technology in Nepali words), written after all engine changes and
  used for no decision: the most honest estimate of the finished engine.
- Accepted variants are listed with slashes where both spellings are in common use
  (हरू/हरु, संघ/सङ्घ, सञ्चार/संचार, अन्तर्राष्ट्रिय/अन्तर्राष्ट्रीय in batch 5 only).
- `evaluation/wordlist/audit.py` (step 3) is a fourth, word-level check.

**Not done, and why.**

- Real typed lines from the owner and other people: needs them. All sets are written by
  Claude and are marked unreviewed; batch 1's answers also still await step 0.
- LLM judge (G-Eval style): no API key, and the owner had not agreed to send sentences
  to a service. Scoring stays plain word matching.

**All sets, engine at the start of this work (1fd7dc8) against now (first choice):**

| Set | Mode | Start | Now | Top 5 now | Whole sentences |
|---|---|---|---|---|---|
| Batch 1 (116) | mixed | 70.3% | 94.8% | 98.6% | 43 → 92 of 116 |
| — chat / everyday / formal | mixed | 90.7 / 82.3 / 53.3% | 96.1 / 94.3 / 94.7% | | |
| Batch 1 | All Nepali | 71.1% | 95.5% | 98.6% | 44 → 94 |
| Batch 2 (40) | mixed | 68.3% | 95.1% | 98.0% | 6 → 30 |
| Batch 3 (44) | mixed | 71.5% | 96.5% | 98.7% | 16 → 37 |
| Batch 4 (36) | mixed | 61.4% | 91.3% | 98.9% | 5 → 22 |
| **Batch 5 (41), never used** | mixed | 64.9% | **94.2%** | 98.2% | 9 → 29 |
| — chat / everyday / formal | mixed | 84.4 / 69.0 / 54.1% | 88.9 / 93.0 / 97.2% | | |
| Mixed set 1 (30) | mixed | 87.2% | 92.8% | 99.2% | 16 → 21 |
| Mixed set 2 (15), never used | mixed | 84.5% | 90.1% | 95.8% | 8 → 9 |
| Mixed sets 1+2 | All Nepali | 51.5% | 63.8% | 79.6% | |

Chat is the weakest style on batch 5 (88.9%): ज्वरो typed "jaro", आएको typed "aako",
हिँडौँ, खाइसक्यौ, थाकेको (typed "thakeko", read as ठ). These are chat spellings that
Wikipedia does not contain; real chat text would help most here. In All Nepali mode
English words are spelled letter by letter (computer → चोम्पुतेर); a table of common
English loanwords with their Nepali spellings would fix most of the mixed sets' All
Nepali misses.

## Step 5: should NepType build in a small model? (measured offline; nothing built in)

**What was measured.** `evaluation/model/bigram_rerank.py` builds the smallest
sentence-level model worth testing: a word-pair (bigram) model from Nepali Wikipedia
that reorders the engine's top five suggestions using the previous word (Viterbi
search, stupid backoff). Counts come from even-numbered articles; its one weight was
chosen on 591 held-out sentences from odd-numbered articles typed with random casual
habits; the test sets were then scored once. Results in
`evaluation/model/bigram-results.json`.

| | Engine alone | Model reorders every word | Model reorders only words without a reviewed entry |
|---|---|---|---|
| Held-out Wikipedia sentences (dev) | 79.2% | 82.4% | 82.2% |
| Batch 1, mixed | 94.8% | 91.1% | 94.8% |
| Batch 2, mixed | 95.1% | 76.6% | 94.1% |
| Batch 3, mixed | 96.5% | 95.2% | 96.5% |
| Batch 4, mixed | 91.3% | 94.6% | 94.0% |
| **Batch 5 (never used), mixed** | 94.2% | 93.3% | **95.6%** |

- Size: 255,380 word pairs seen twice or more, 9.6 MB as plain text pairs with counts;
  stored as word IDs into the trusted list with 1-byte counts it would be roughly
  1.5 MB (estimate, not built). Memory can stay flat by searching the file in place,
  as the trusted list already does.
- Speed: 0.003–0.006 ms per word for the reordering in Python, on top of the engine's
  own candidate lookups; negligible on a phone in Rust.
- A neural model (like the transliterationlm comparison) was not measured: there is no
  training data with a clear licence (the Aksharantar notice is unresolved) and no
  phone or iOS keyboard extension test rig here. Apple does not publish the memory
  limit for keyboard extensions; developers commonly report terminations around a few
  tens of MB, so any model must be searched in place or kept very small.

**Findings.**

1. The word list already did most of what a model was expected to do: formal text went
   from 53% to about 95%. On batch 1 the top five already hold 98.6% of answers, so even
   a perfect reordering could add at most about 4 points there.
2. A model trained on Wikipedia learns Wikipedia's register. Reordering every word made
   real sentences worse, badly so for chat (म becomes मा because encyclopedias rarely say
   "I"; batch 2 fell from 95.1% to 76.6%).
3. With reviewed entries protected (the shape the plan proposes), the same model is
   neutral to slightly positive: +1.4 points on the never-used batch 5, +2.7 on batch 4,
   −1.0 on batch 2.

**Recommendation.** Do not build a neural model now. The next model-like step worth
doing is the protected word-pair model, but only after collecting conversational
Nepali text (chat, comments, messages) with a clear licence, so that it learns how
people write to each other rather than how Wikipedia writes. Until then the gain is
about one point and comes with a 1.5 MB data file. Revisit a neural model for names
and unknown words once real typing logs (opt-in) or a licensed transliteration corpus
exist.

## Final summary (2026-12-05)

**Targets.**

1. Real-sentence set (batch 1), mixed mode, first choice: **met.** Formal 53.3% →
   94.7% (target 60%); chat 90.7% → 96.1% and everyday 82.3% → 94.3% (neither
   dropped); overall 70.3% → 94.8%. The never-used batch 5 confirms it: 64.9% → 94.2%.
2. Nepalipi balanced-2000 first match: **met in All Nepali mode** (52.15% → 57.70%,
   above Nepalipi 2.4.8's 54.75%). **Not met in mixed mode** (46.25% → 53.05%): the
   remaining gap is English words and foreign names (class, city, smith, detroit)
   that mixed mode keeps in Roman on purpose; converting them would make
   mixed-language typing worse. The gain does not come from preferring words of the
   old 2.4 million list.

**Real sentences (first choice, mixed mode, start → now):** batch 1 70.3 → 94.8%,
batch 2 68.3 → 95.1%, batch 3 71.5 → 96.5%, batch 4 61.4 → 91.3%, batch 5 64.9 →
94.2%, mixed set 1 87.2 → 92.8%, mixed set 2 84.5 → 90.1%. Top five on batch 1: 82.5 →
98.6%. Whole sentences right on batch 1: 43 → 92 of 116.

**Nepalipi first match (All Nepali / mixed, start → now; Nepalipi 2.4.8):** balanced
52.15/46.25 → 57.70/53.05 (54.75); frequent words 72.45/70.55 → 78.70/77.80 (78.50);
named entities 31.00/21.65 → 36.55/28.70 (28.95).

**Size.** WebAssembly 288,896,133 → 292,126,775 bytes (+3.23 MB, +1.1%); macOS library
292,339,264 → 295,626,288 (+3.29 MB, +1.1%). New data: trusted word list 2.83 MB,
common English words 0.36 MB, spelling preferences +11 KB. The 287 MB pack is unchanged.

**For the owner to decide or check.**

- Licences: the trusted list is CC BY-SA 4.0 (Wikipedia); the share-alike condition
  applies to the list file, which is redistributed with attribution
  (`data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt`). The common-English list is SCOWL
  (permissive notice in `data/sources/SCOWL-COPYRIGHT.txt`). Please confirm both are
  acceptable for the store apps and the website.
- Review `data/review/spelling-audit-2026-12-05.tsv` (120 corrected reviewed entries)
  and the new test sets (batches 2–5, mixed sets 1–2), all LLM-written.
- Behaviour changes users will notice: `ma` after a noun gives मा; common formal words
  come out right without aa; Nepali words and surnames that are also in the English
  list (mahila, sharma) are written in Nepali in mixed mode; five website articles were
  updated to match (they go live only on merge).
- Built-in model: recommendation above (not now).
- Release: still on hold; nothing was merged, deployed or packaged.

**Suggestions, highest expected gain first.**

1. Collect real chat text with a clear licence (or opt-in typed lines): chat is now the
   weakest style (88.9% on batch 5) and its misses are spellings Wikipedia lacks.
2. Person agreement for verbs (गए/गएँ, थिए/थिएँ, छौ/छौँ) from the subject in the same
   clause, in `context()`, the way `ma` works; needs a fresh batch first.
3. A table of common English loanwords with their Nepali spellings for All Nepali mode
   (computer → कम्प्युटर); the mixed sets score only 64% there.
4. Let hyphenated Nepali compounds (riti-thiti, ghar-ghar) convert instead of being
   treated as literal text.
5. Allow 3-letter words such as dar, jan, rog in the English check, with a fresh batch.
6. The protected word-pair model from step 5, once conversational text exists.

## Follow-up: Hindi removed from the trusted word list (2026-12-05)

**Why.** The owner pointed out that the work must tell Hindi from Nepali and use only
Nepali text. Nepali Wikipedia quotes Hindi songs, films and speeches, so the word list
held Hindi words: है 395, और 239, में 174, हैं 122, भी 111, क्या 83, था 73, कोई 51,
नहीं 42. कोई was one reason "koi" went wrong in step 2 (fixed then with a preference).

**Change.** `scripts/build-trusted-wordlist.py` now never keeps 29 Hindi-only words
(कोई, नहीं, में, और, भी, क्या, मैं, था…) and skips a line as Hindi when it has two or more
Hindi markers and fewer clear Nepali words (छ, थियो, मा, ले, लाई, पनि, र…). है and रही
are not blocked: Nepali uses है as a tag particle and रही in news style ("स्थिर रही").
108 lines were skipped; 126 words left the list, nearly all Hindi (उन्हें, इसके, जिसका,
महिलाओं, वर्षों); Nepali counts barely moved (र 164,322 → 164,308). A first version
that ignored Nepali words in the line skipped 316 lines, some of them Nepali, and was
not kept.

**Effect.** Every real-sentence and Nepalipi number is unchanged (batch 1 94.8%,
batch 5 94.2%, Nepalipi All Nepali 57.70%), so the Hindi words were noise, not a
source of right answers. One output moved back: "kshtra" gives क्ष्त्र again (क्षत्र
lost the counts it had from Hindi lines), so the half-letters article is restored to
its original text; the step 2 list of edited articles is now five. No snapshot output
changed.

**Not changed then.** The old generated dictionary also had Hindi spellings ("aur"
gave और first); see the next section.

## Follow-up: Nepali only, and reaching ष (2026-12-05)

The coordinating session relayed the owner's rule (now in "Rules for this work" in
`docs/ACCURACY_PLAN.md`): NepType works only with Nepali; no Hindi anywhere. It also
relayed a user report: "Santosh is सन्तोश in NepType. It should have been सन्तोष."

**Filter, final form** (`scripts/build-trusted-wordlist.py`):

- Never kept: 30 Hindi-only words (कोई, नहीं, में, और, भी, क्या, मैं, था, वाला…) and
  23 Maithili, Bhojpuri and Marathi words (अछि, छैक, अपन, बाटे, आहे, आणि, नाही…).
- A line is skipped when its Hindi/other-language markers (those words, है, सभ,
  Sanskrit words such as इति, च, एव, नमः, and the verse mark ॥ counted twice)
  number two or more and outnumber clear Nepali words (छ, थियो, मा, ले, लाई, पनि, र…).
- Kept on purpose because Nepali uses them: है (tag particle), रही, लिए ("took":
  every sampled use was Nepali, e.g. "भाग लिए"), अस्ति (day before yesterday), का, को.
- Result: 460 lines skipped; 240 words and 7,626 word occurrences removed compared with
  the first list; 109,673 words kept.

**Language check of the list.** 300 words sampled at random (100 from the 1,000 most
frequent, 100 from ranks 1,001–20,000, 100 from the rest), judged by Claude: **0 are
Hindi or another language.** The tail still has Nepali misspellings (जिर्ण, सहभगिता,
भुमिकाहरू); that is a spelling question, not a language one.

**Hindi never suggested.** The builder also writes `engine/data/non-nepali-words.txt`
(the 53 blocked words). The engine removes them from reviewed entries, generated
entries, readings and suggestions, and never uses one as the sentence choice. Before:
aur → और, gaya → गया, lekin → लेकिन, yah → यह, wah → वह came first. After: none of the
blocked words is offered. Single syllables are exempt (भी, था, हैं, क्या are typed in
letter practice, as the short/long vowels article does). Costs: aur now gives एअर (the
Nepali word people mean is अरू, which needs a small Hindi-to-Nepali table, not done);
गया (the city Gaya) can no longer be typed on its own (बोधगया still can).

**Test sentences.** Every answer in batches 2–5 and both mixed sets was checked
against the blocked words and a wider list of Hindi-looking words: no Hindi-only word.
The only matches are words Nepali shares (गए "went", अब, यहाँ, the particle है in
"pheri bhetaula hai"). The sentences were reread and are Nepali.

**Reaching ष and other letters.**

| Letter | Known words (from the lists) | Words no list knows | Syllable typed alone |
|---|---|---|---|
| ष | santosh सन्तोष, dosh दोष, vishesh विशेष, manushya मनुष्य: first | the ष spelling now comes right after the plain श one (santhosh: सन्थोश, सन्थोष) | sha: 4th (श, शा, ष) |
| ण | ganesh गणेश, kantha कण्ठ: first | offered only if the lists know it | na: 3rd |
| ञ | | | nya: first |
| ङ | | | nga: first |
| ट ठ ड ढ | paathak पाठक, kantha कण्ठ: first | offered only if the lists know it | ta 3rd, tha 2nd, da 6th, dha 2nd |
| ऋ | krishi कृषि (via ृ) | | ri: 3rd |
| ज्ञ | gyan ज्ञान | | gya: first, jna: first |

No explicit Roman spelling for ष was added. "shh" was tried and withdrawn: it occurs
inside ordinary compounds (desh + haru → देशहरू) and made them wrong. Because the
engine lowercases input, case cannot be used either (Sh would clash with Shyam श्याम).
An always-available way to type ष, ण and ट/ठ/ड/ढ needs a product decision (for
example a long-press or a dedicated key); the help text can say for now that the
other spelling is in the suggestions.

**Tests.** `engine/tests/nepali_only.rs`: Hindi-style input (mein, nahin, aur, hain,
liye, kya, kuch, koi, lekin, gaya, yah) never gets a blocked word in either mode;
blocked words are absent from the list; shared words stay; santosh, dosh, manushya,
vishesh, pushpa give ष first in both modes; santhosh offers ष in the top three;
deshharuko stays देशहरूको.

**Numbers after these changes.** Real sentences unchanged on every set (batch 1
94.8%, batch 5 94.2%, mixed sets 92.8% and 90.1%). Nepalipi balanced: All Nepali
57.70% → 57.65% (the lost word is गया), mixed 53.05% → 53.00%; still above Nepalipi's
54.75% in All Nepali mode. No snapshot output changed. WebAssembly 292,130,517 bytes.

## Goal: above 60% on Nepalipi's balanced set (2026-12-05)

The coordinating session relayed a new goal from the owner: Nepalipi balanced-2000
first match above 60% in All Nepali mode (it was 57.65%), honestly, with the same
rules: no benchmark words or answers in engine data, no promoting old-list words, no
style may drop in any real-sentence batch, Nepali only.

**Fifth Nepalipi set.** `evaluation/nepalipi/run.py` now also downloads and scores
the 120 long everyday sentences (word and character error, exact sentences). The
scorer reproduces all 45 published summaries (36 word-set and 9 sentence-set).
Before this goal: NepType All Nepali word error 18.91%, character error 4.70%, 3 exact;
Nepalipi 2.4.8 18.34%, 4.35%, 2.

**New held-out sets, written before any fix (474992d).** Batch 6
`sentences-6-joined.tsv` (32 sentences with endings typed joined: gharma,
sathiharulai) and mixed set 3 `mixed-3.tsv` (15 sentences with loanwords). Baselines:
batch 6 84.0% mixed (chat 85.2, everyday 74.4, formal 91.8); mixed set 3 88.4% mixed,
63.8% All Nepali.

### Step A: endings typed joined to a word (done)

`fallback::compound` reads an unknown word as a stem plus endings from a fixed table
of Nepali postpositions (लाई, को, का, की, ले, मा, बाट, सँग, देखि, सम्म, द्वारा, मध्ये,
माथि, मुनि, बीच, भित्र, बाहिर, तिर, पछि, बारे, जस्तो, भन्दा) and हरू, alone or stacked
(हरूलाई, हरूको…). The stem must be a reviewed entry or a trusted word seen 20+ times
whose reading is ordinary (no unusual step) and keeps typed long vowels and doubled
letters. It is used only when the whole word has no reviewed entry, no promoted
trusted reading, and its current first spelling is not a known word.

Dev set (`evaluation/wordlist/compound_dev.py`): 1,499 inflected words seen once or
twice in Wikipedia (so not in the trusted list) built from a trusted stem and an
ending, typed with random habits, test-set words excluded. First choice 37.4% → 69.2%.
A guard that rejected stems typed with a final "a" over a bare consonant was tried and
dropped: it cost 11 points there. "hajurama" (हजुरआमा) was then read as हजुर + मा;
it is added to the spelling preferences with the spellings
`shared/fixtures/common-words.tsv` already requires (not in any test set).

| Set | Before | After |
|---|---|---|
| Batch 6 (held out), mixed: chat / everyday / formal / all | 85.2 / 74.4 / 91.8 / 84.0% | 85.2 / 81.4 / 95.9 / 88.2% |
| Batches 1–5, mixed sets 1–3 | | unchanged on every style |
| Nepalipi balanced, All Nepali / mixed | 57.65% / 53.00% | 59.70% / **55.05%** |
| Nepalipi frequent words, All Nepali | 78.70% | 82.65% |
| Nepalipi long sentences, All Nepali word / character error | 18.91% / 4.70% | **16.97% / 4.13%** |

Mixed mode is now above Nepalipi (54.75%) on the balanced set, and All Nepali beats
Nepalipi's word error on the long sentences. Snapshot: four more outputs changed, read:
साधनाद्वारा, समुद्रभन्दा, सर्लाहीमा (right) and harakoma → हारकोमा (debatable).

### Step B: English words written the Nepali way (done; goal reached)

**Why this next.** After step A, about 120 balanced-set misses were English words or
names in the English list (table, side, light, town, nurse), many more were English
stems with endings (policele, officebata), and All Nepali mode spelled English letter
by letter on the mixed sets (computer → चोम्पुतेर).

**Data.** `scripts/build-english-nepali.py` spells each CMUdict word (project source,
BSD-style licence) from its pronunciation with Nepali loanword conventions (t and d as
ट and ड, the vowel of "cat" as ्या, -er as र, …), tries up to two changes from the
default for uncertain sounds, and keeps the variant with the fewest changes that Nepali
Wikipedia uses 5+ times, breaking ties by frequency. Kept: all common English words
(SCOWL list) and any other CMUdict word whose spelling is attested.
`engine/data/english-nepali.tsv`: 41,996 words, 13,031 attested, 1.26 MB. Built from
CMUdict and the trusted list only; no benchmark or test data.

**Engine.** For an English word, `core::english_spelling` gives its Nepali spelling
(always for a common English word, otherwise only when attested). In the suggestions it
goes first among the Nepali spellings, except: reviewed entries win; a Nepali reading
five times more common wins; for a word that is not a common English word (dar, jan,
mai, kar, rog: names in CMUdict), a Nepali reading that is itself a known word stays
first; inputs of one or two letters (pa, ha, am) never get a loan spelling. Joined
endings may use it as the stem (officebata → अफिसबाट). Mixed mode still keeps English
words in Roman letters.

Fixes made during the step: the first table version put a half letter after unstressed
vowels (टेब्ल) and picked the most frequent variant, which landed on unrelated Nepali
words (bus → बास, dam → दाम, newton → नुतन); both fixed (vowels close the consonant;
fewest changes first; no त/द alternatives). A first engine version took dar → डर,
jan → ज्यान and mai → माइ in All Nepali mode (a style drop in batches 1 and 4); fixed
by the "not a common English word" rule before committing.

| Set (first choice) | Before (after step A) | After |
|---|---|---|
| Batch 1 All Nepali: chat / everyday / formal | 96.1 / 94.7 / 95.7% | 96.1 / 94.7 / 95.7% |
| Batch 4 All Nepali | 92.4% | 92.9% |
| Batch 6 (held out) All Nepali | 89.1% | 89.9% |
| Mixed sets 1 / 2 / 3, All Nepali mode | 65.6 / 60.6 / 63.8% | 77.6 / 77.5 / 79.7% |
| All batches and mixed sets, mixed mode | | unchanged on every style |
| **Nepalipi balanced, All Nepali** | 59.70% | **63.10%** (Nepalipi 54.75%) |
| Nepalipi balanced, mixed | 55.05% | 55.50% |
| Nepalipi named entities, All Nepali | 36.55% | 42.15% |
| Long sentences, All Nepali word / character error | 16.97% / 4.13% | 16.10% / 3.54% |

Mixed set 1 in All Nepali mode was briefly 79.2% before the rule that keeps Nepali
readings of uncommon English-list words; it settled at 77.6% (ok became ओक, since "ok"
is not in SCOWL's lower-case list).

**Articles.** `type-nepali-and-english-together`: "schoolmaa" now gives स्कुलमा (the
article said it fails); the text now says the joined word becomes Nepali and to write
maa separately to keep school in English. `nepali-transliteration-vs-translation`: the
quoted All Nepali respellings changed (ह्यापी बर्थ्डे, इ रीच्ट होम।, दिस फोटो इस फ्रम पोखरा।,
इ अम हङ्ग्री); the article's point, that All Nepali mode spells English sounds rather than
translating, still holds.

**Snapshot.** In All Nepali mode office → अफिस, the long chat sentence now reads
टाइपिङ किबोर्ड … इजी, architecture → आर्कटेक्चर, hello → हेलो, the man is here →
दी मन इस हीर; in mixed mode only resortdekhi → रिसोर्टदेखि changed. All read.

**Size.** WebAssembly 292,130,517 → 293,405,841 bytes (+1.28 MB).

### Result of the 60% goal (2026-12-05)

Balanced-2000 first match: **All Nepali 63.10%** (1,262 of 2,000; was 57.65%),
**mixed 55.50%** (was 53.00%); Nepalipi 2.4.8: 54.75%.

NepType's rank among the 11 engines Nepalipi publishes (1 = best):

| Set | Mode | First | Within 3 | Within 5 | Character error |
|---|---|---|---|---|---|
| Balanced (2,000) | All Nepali | 63.10% #1 | 80.35% #1 | 87.20% #1 | 14.96% #4 |
| | mixed | 55.50% #2 | 80.15% #2 | 87.20% #1 | 30.82% #7 |
| Public union (4,092) | All Nepali | 63.17% #1 | 79.35% #1 | 86.63% #1 | 14.78% #4 |
| | mixed | 55.89% #2 | 79.15% #2 | 86.63% #1 | 30.33% #7 |
| Frequent words (2,000) | All Nepali | 83.45% #1 | 93.45% #1 | 95.20% #1 | 5.22% #4 |
| | mixed | 82.10% #2 | 93.30% #2 | 95.20% #1 | 6.70% #5 |
| Named entities (2,000) | All Nepali | 42.15% #1 | 64.80% #1 | 77.85% #1 | 28.26% #4 |
| | mixed | 28.70% #4 | 64.55% #2 | 77.85% #1 | 63.66% #11 |

| Long sentences (120) | Mode | Word error | Character error | Exact |
|---|---|---|---|---|
| | All Nepali | 16.10% #1 | 3.54% #1 | 5 #1 |
| | mixed | 17.43% #2 | 5.21% #5 | 3 #2 |

Character error on the word sets stays behind the three Nepalipi/Nepali Writer
versions (they rank #1–#3): when NepType's first guess is wrong it is often far off,
while theirs is usually one letter off. In mixed mode names stay in Roman letters, which
counts as fully wrong there (named entities #11).

Real-sentence first choice, before this goal → after, mixed / All Nepali: batch 1
94.8 / 95.5% → 94.8 / 95.5%; batches 2, 3, 5 unchanged; batch 4 91.3 / 92.4% →
91.3 / 92.9%; batch 6 (held out) 84.0 / 84.9% → 88.2 / 89.9%; mixed sets 1–3 in All
Nepali mode 65.6 / 60.6 / 63.8% → 77.6 / 77.5 / 79.7%, in mixed mode unchanged. No style
dropped in any batch or mode.

**Next, by expected gain:** (1) nasal marks on verb endings and common words
(ठाउँ, -यौँ forms), with a fresh batch; (2) in mixed mode, write uncommon English-list
words in Nepali when the Nepali reading is a known word (anandale, bolda), checked
against the mixed sets; (3) closer second guesses to cut character error (prefer
spellings one letter from the trusted word); (4) two known words joined without an
ending (khetbari), with its own dev set; (5) the Hindi-to-Nepali table for words such
as aur → अरू.

## Names in mixed mode (2026-12-06)

**Why.** On Nepalipi's tables NepType's mixed mode (the app default) was #2 on named
entities (574 vs Nepalipi's 579 first matches) and only 15 words ahead on the balanced
set: it kept names and other uncommon English-list words in Roman letters even inside
Nepali sentences (patrick ra michelle, didi toronto ma).

**New held-out set, written before the change.** `mixed-4.tsv` (20 sentences: 16 Nepali
sentences with foreign names, 4 English sentences that must stay English). No name is
from the Nepalipi sets. Baseline, mixed mode: 80.4%.

**Engine.** In `context()`, a word in the large English list that is not a common
English word, has no reviewed entry, is plain a–z (not part of a word split at an accent)
and has an attested Nepali spelling (`english_spelling`) is now treated like the
existing rare-but-Nepali words, with All Nepali mode's first Nepali spelling. It stays in
Roman letters when the sentence holds more common English words (love, met) than words
with reviewed Nepali entries (ko, cha), so "i love paris" stays English while
"paris ko visa aayo" gives पेरिस. Common English words keep their Roman letters as before.
Tests: `engine/tests/mixed_names.rs` (own examples). Snapshot: 0 of 2,286 outputs changed.

| Set (mixed mode, first choice) | Before | After |
|---|---|---|
| Mixed set 4 (held out) | 80.4% | 89.7% |
| Batch 1: everyday / formal / all | 94.3 / 94.7 / 94.8% | 94.7 / 95.7 / 95.5% |
| Batch 3 everyday | 93.6% | 94.9% |
| Batch 4: everyday / formal | 85.2 / 97.0% | 87.0 / 98.0% |
| Batch 6 everyday | 81.4% | 83.7% |
| All batches | 93.0% | 93.9% |
| All Nepali mode, every batch | | unchanged (mixed set 4 81.4 → 82.5%) |

No style dropped in any batch or mode.

| Nepalipi, mixed mode | Before | After | Nepalipi 2.4.8 |
|---|---|---|---|
| Balanced first match | 55.50% | **57.45%** | 54.75% |
| Public union | 55.89% | **57.82%** | 54.08% |
| Frequent words | 82.10% | **82.45%** | 78.50% |
| Named entities | 28.70% | **32.25%** | 28.95% |
| Long sentences, word error | 17.43% | **17.35%** | 18.34% |

All Nepali mode is unchanged. Both NepType modes now rank above every other engine on
first match in all four word sets and on long-sentence word error. Character error is
still behind Nepalipi and Nepali Writer on the word sets.

Seen but not fixed: "Café" gives चफé in mixed mode (the tokenizer splits at é; also on
main). Names with no attested Nepali spelling (oliver, victoria, beethoven) stay in Roman
letters in mixed mode and are spelled letter by letter in All Nepali mode.
