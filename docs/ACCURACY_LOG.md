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
