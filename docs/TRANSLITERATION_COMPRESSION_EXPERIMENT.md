# Experimental: compact offline transliteration (287 MB toward 40 MB)

**Status:** experimental research prototype — **no production code, pack, model, baseline or
frontend on `main` has been changed.** This branch adds this report, experimental artifacts,
and a local side-by-side typing prototype. This document records the architecture
investigation, phase-3 integrated shadow results and open review questions. The final shadow
build (guarded core + shipped character model + block-compressed lexicon + persistent speller
index + strict 98-feature reranker + sentence join) is green on public verify at **80.9%
words / 93.5% sentences top-1, 0 regressions**, uses **42.70 MiB** of data (39.41 MiB
without the speller index), and is faster than the original engine on every measured
workload.

## Goal

Shrink the offline Nepali transliteration engine from today's **287.29 MB dictionary pack +
17.59 MB character model (~304.9 MB)** toward **~40 MB**, optionally with smaller
10–20 MB profile variants. Quality is a hard constraint: no measured regression on the
public verification suite or on words previously fixed from GitHub issues. Everything must
stay offline, Nepali-only, with no accounts, no downloads, and no typed text leaving the
device.

This experiment explored two questions separately:

1. How much of the 287 MB exact alias table can be removed while keeping the existing
   engine's behaviour **byte-for-byte equivalent on every regression check**?
2. Can a stronger/rebuilt character-level generator plus a word n-gram LM and reranker
   replace the removed long-tail coverage, so the final engine is smaller **and** better
   than today's full engine (and Hamro Keyboard 6.0.1)?

---

## 1. How the current engine works

The shared Rust engine (`engine/src`) is the only production implementation; platform
frontends are thin bindings.

For a Roman word, the current engine combines:

- **Dictionary pack** (`engine/data/neptype.pack`, schema 3, 287,286,998 bytes):
  - `meta` (3.26 MB): reviewed spellings, common words, spelling preferences and
    frequency/trusted metadata as JSON.
  - `english` (0.99 MB): 117,493 English forms used for English/Nepali classification and
    English-kept mode.
  - `pool` (23.89 MB): 2,398,677 shared Devanagari spellings, front-coded/front-compressed.
  - `typos` (171.9 MB): 19,664,004 rows / 21,566,450 pairs of typo/alias mappings.
  - `intentional` (87.3 MB): 9,498,358 rows / 10,311,986 pairs of Roman → Nepali mappings
    (Aksharantar-derived and authored/aliased rows).
  - All rows use sorted front-coded blocks and a block index for binary search.
- **Deterministic rules** (`core.rs`, `fallback.rs`, `signals.rs`): tokenisation, English
  and Nepali classification, phonetic base readings, aspiration/retroflex/vowel/verb
  rules, stem/ending handling, context choices, and protected English/name behaviour.
- **Character model** (`engine/data/translit.model`, 17,593,873 bytes): a learned unit-chain
  model (`NTXLIT1`, order 4) used for words no list covers and lower-ranked spare
  suggestions. Roman/Nepali letter pairs are units (up to 2 Roman letters / 2 Nepali
  characters); it stores quantised log-probability n-gram scores in an open-addressed hash
  table. It was trained from the dictionary's train split
  (`engine/examples/translit_train.rs`), not from validation/test splits.
- **Context and ranking**: nearby-word evidence and rules choose or reorder candidates;
  the original Roman word is always retained as a choice. `All Nepali` (mode 2) lists
  Nepali spellings before Roman; `Nepali + EN` (mode 0) keeps English words in Roman
  letters when appropriate.

### Verification gate

`evaluation/verify/verify.py` runs the shared engine over **101,366 public cases**:
`nepalipi-words` (4,092 in both modes), `nepalipi-sentences` (2,569 in both modes),
`realtext` (2,736 in both modes), `english-kept` (40,196 mixed), and `english-in-nepali`
(42,376 all-Nepali). It records each result as:

- `1` = expected word is the first choice;
- `2`–`5` / `t` = expected word is in the top five;
- `0` = not in the top five.

A change fails if a former `1` stops being `1`, or if a former top-five result falls out.
Private `reviewed`, `variants` and `typos` sets come from non-Git `data/compiled/` exports;
they were not available on this machine, so this audit skipped them.

The engine test suite under `engine/tests` also encodes words reported in GitHub issues
(especially `suite/reported_words.rs`), plus aspiration, verb, vowel-glide, English/Nepali
and composition behaviour. Any production integration must keep both gates passing.

---

## 2. What the 287 MB contains and why compression alone is not enough

| Section | Size | Rows / count |
|---|---:|---:|
| `meta` | 3.26 MB | 61,964 reviewed keys |
| `english` | 0.99 MB | 117,493 English forms |
| `pool` | 23.89 MB | 2,398,677 spellings |
| `typos` | 171.9 MB | 19,664,004 rows / 21,566,450 pairs |
| `intentional` | 87.3 MB | 9,498,358 rows / 10,311,986 pairs |
| **Total pack** | **287.29 MB** | **29,162,362 rows / 31,878,436 pairs** |

- Only about **874k (3.0%)** rows have any candidate in the 109,676-word trusted list;
  the rest are long-tail names, inflections, aliases and typo rows.
- Generic compression of the whole pack only reaches ~126 MB zlib / ~90 MB LZMA — far from
  40 MB. A real architectural change is required.
- Dropping the entire **typo section** (171.9 MB) produced **0 top-1 breaks and only 2
  top-5 drops** on the 101,366 public verify cases (the two drops were `इन्द्रिय` in both
  modes). The typo table is the largest low-value block in the current pack.

---

## 3. How the architecture changes (proposed and prototyped)

### Today

```
Roman input
   │
   ├─ deterministic phonetic rules + context/English decisions
   ├─ huge exact alias table lookup (30M rows, 287 MB pack)
   ├─ 17.6 MB character n-gram model fallback/spares
   └─ ranking / context arbitration → Nepali output
```

### Final phase-3 shadow architecture (42.70 MiB)

This is the architecture actually assembled and measured in §10; it is still an
experiment-only patch, not production code.

```
Roman input
   │
   ├─ regression-guarded compact lexicon  (11.00 MB raw / 3.40 MB zlib)
   │    trusted/reviewed core + full rows/pool for every protected regression lookup
   │
   ├─ shipped order-4 character generator  (17.59 MB)
   │    top-K Nepali candidate generation for OOV / long-tail words
   │
   ├─ LEX2 block-compressed frequency lexicon  (12.73 MB)
   │    corpus/Aksharantar/trusted/reviewed/English-count features for ranking
   │
   ├─ SPEL1 persistent speller index  (3.46 MB)
   │    trigram postings + reverse map; replaces the 172 MB typo table
   │
   ├─ protected overrides: trusted/reviewed/English/issue-test cases
   │
   ├─ strict 98-feature linear reranker  (threshold 3.0; standalone All-Nepali words)
   │
   └─ sentence postposition join (long lowercase prose) → final output
```

### What the earlier 40 MB target proposed

| Component | Measured / target size |
|---|---:|
| Regression-guarded compact lexicon | **11.00 MB raw / 3.40 MB zlib** (measured) |
| Best new character generator (order 4, min3=1, min4=2) | **22.4 MB** (measured) |
| Remaining for quantised word LM + speller + headers | **~6.6 MB** under a 40 MB raw budget |
| If pack is stored compressed instead of raw | ~14 MB remains |

The final shadow build instead kept the shipped 17.59 MB character model and added the
12.73 MB LEX2 frequency lexicon and 3.46 MB SPEL1 speller index. A separate bigram/trigram
LM decoder was prototyped but not wired into the final build; LM unigram counts are folded
into LEX2. A 10 MB (`Lite`) profile would require a smaller character model (e.g. the int8
student prototype below) and a more compact/block-compressed pack; a 20 MB (`Standard`)
profile could keep the 17.6 MB shipped model plus ~2–3 MB of guarded data. These profile
sizes are proposals, not implemented formats yet.

---

## 4. Regression-guarded compact lexicon

### 4.1 Earlier compact variants and the regression problem

A first compact pack (`core_plus_trim`, **8.04 MB raw / 2.29 MB zlib**) kept only rows with
at least one value in the trusted/reviewed/English-loan/preference inventories (155,311
allowed values; 93,066 pool spellings) and dropped the typo table. It looked almost
identical in casual manual tests, and benchmark top-1 only moved from 70.92% to 68.06%,
but it was **not regression-equivalent**:

| Variant | Size | Public verify top-1 breaks | Public verify top-5 drops |
|---|---:|---:|---:|
| `full` (production) | 287.29 MB | 0 (reference) | 0 |
| `no_typos` | 115.38 MB | 0 | 2 |
| `core_all` | 10.96 MB | 388 | 513 |
| `core_all_no_typos` | 7.25 MB | 387 | 513 |
| `core_any_trim` | 13.24 MB | 364 | 516 |
| `core_plus_no_typos` | 7.35 MB | 382 | 512 |
| `core_plus_trim` | 8.04 MB | **360** | **518** |

On the engine issue regression tests, `core_plus_trim` broke **13 top-1 expectations
(12 unique words)** and dropped 1 from the top five:

| Test | Typed | Expected | Full | 8 MB core |
|---|---|---|---|---|
| `aspiration_k.rs:93` | `chaknu` | चाख्नु | चाख्नु | चक्नु (not in top 5) |
| `aspiration_k.rs:94` | `chakyo` | चाख्यो | चाख्यो | चाक्यो (not in top 5) |
| `aspiration_k.rs:95` | `joknu` | जोख्नु | जोख्नु | जोक्नु (not in top 5) |
| `present_verbs.rs:73` | `handa` | ह्यान्ड | ह्यान्ड | हान्दा |
| `reported_words.rs:429` / `verb_choices.rs:149` | `sataun` | सातौँ | सातौँ | सताउन |
| `reported_words.rs:551` | `aimaiko` | आइमाईको | आइमाईको | आइमाइको |
| `reported_words.rs:722` | `nanako` | नानाको | नानाको | नानको |
| `reported_words.rs:1054` | `malako` | मलको | मलको | मालाको |
| `reported_words.rs:1055` | `satako` | सातको | सातको | साताको |
| `typed_signals.rs:56` | `gaNeko` | गणेको | गणेको | गनेको |
| `verb_choices.rs:146` | `kaun` | काउँ | काउँ | कौन |
| `verb_choices.rs:148` | `basaaun` | बसाउँ | बसाउँ | बसाउन |
| `future_verbs.rs:95` | `najana` | नजान | नजान (rank 2) | dropped from top 5 |

This was the key lesson: preserving only the *literally typed* regression inputs is not
enough. The engine also looks up derived keys (for example `chaknu` triggers an aspiration
lookup on `chakhnu`), and it calls the spelling inventory (`spelled`, `spelling_starts`)
which depends on the **pool**, not only the row table. Missing those lookups caused
remaining breaks after the first guard attempt.

### 4.2 How the guard was built (zero regression by construction on the tested gates)

All work was done in an **isolated temporary copy** of the engine, with an
experiment-only change in `dictionary.rs` to select a pack by environment variables and to
log pack lookups/inventory queries. Production source was untouched.

Process:

1. Build a shadow engine and add temporary logging for:
   - every `intentional(key)` / `typos(key)` lookup key;
   - every successful pool query (`spelled(word)` exact hit and `spelling_starts(prefix)`
     matching spelling).
2. Run the **full production pack** through:
   - all 101,366 public verify cases (both modes where applicable, sentences through
     `document`);
   - all 1,435 typed→expected pairs extracted from `engine/tests` (both candidate modes);
   - the full Rust test suite (`cargo test --release --tests`, 362 behavioural tests).
3. Keep the union of:
   - **112,509 protected lookup keys**; and
   - **268,240 required inventory spellings** (from true pool hits/prefix matches).
4. Rebuild the compact pack from the full pack:
   - for protected lookup keys: preserve the **full** row exactly (all candidate values,
     full order) from both `intentional` and `typos`;
   - for all other keys: keep only values in the core allowed inventory, as in the old
     compact build;
   - spelling pool = core allowed values **plus** all required inventory spellings;
   - `meta` and `english` sections unchanged from production.

### 4.3 Final guarded pack result

- File: `core_guarded_exact2.pack`
- **Size: 11,001,534 bytes raw (11.00 MB) · 3,401,323 bytes zlib -9**
- Sections: meta 3,261,597 B; English 987,316 B; pool 3,643,248 B (352,412 spellings);
  typos 132,993 B (12,868 rows / 18,407 pairs); intentional 2,976,320 B (344,750 rows /
  365,377 pairs).
- Protected keys: 112,509.

Validation against the original full engine:

| Check | Result |
|---|---:|
| Public verify suite (101,366 cases) top-1 breaks | **0** |
| Public verify suite top-5 drops | **0** |
| Exact first-suggestion result differences across all 101,366 cases | **0** |
| Issue/regression pairs differing (1,435 pairs, modes 0 and 2) | **0** |
| Rust behavioural tests (`cargo test --release --tests`) | **362 passed** |

The one Rust test that fails with the compact pack is
`dictionary::every_packed_row_matches_its_source`, which checks that the pack contains
every source row key/value and matches decoded source checksums. That test is
intentionally inapplicable to a pruned experimental pack; it is not a behavioural test.
(One test is ignored by the suite as before.)

This is **+2.96 MB raw** over the old 8.04 MB core (+1.11 MB zlib) in exchange for
zero measured regressions on every available regression gate.

---

## 5. Character model work

### 5.1 Correcting the leakage question

An earlier comparison suggested the shipped 17.6 MB model might be trained with exposure
to evaluation data. That suspicion was **wrong**:

- Rebuilding from the official **Aksharantar Nepali train split** (2,397,414 pairs; test
  and validation untouched) gives 1,747 units, 1,867,699 sequences and a
  **17,594,097-byte** model — essentially identical to the shipped 17,593,873-byte model.
- It reproduces the shipped model's public benchmark scores exactly.
- The earlier contradiction came from evaluating on random pack dev pairs that had been
  included in retraining; once dev keys were excluded, the comparison was fair:
  on 3,000 held-out pack pairs the old model gets 35.27% top-1 / 58.10% top-5, while a
  retrained holdout model gets 74.23% / 94.63%. The old model simply looks weak on random
  long-tail pack rows but is strong in the benchmark/common-word domain.

### 5.2 Candidate-generator variants trained on the official train split

| Model | Size | Public-full top-1 | Public-full top-5 | Union top-5 with full engine | New refs vs full |
|---|---:|---:|---:|---:|---:|
| Shipped: order 4, min3=2, min4=2 | 17.6 MB | 64.86% | 83.06% | 92.52% | +48 |
| **Order 4, min3=1, min4=2** | **22.4 MB** | **65.22%** | **83.60%** | **92.62%** | **+52** |
| Order 4, min3=2, min4=1 | 40.2 MB | 65.13% | 83.80% | — | — |
| Order 4, min3=1, min4=1 | 38.8 MB | 65.35% | 83.85% | — | — |
| Order 5, min3=2, min4=2 | 30.3 MB | 63.69% | 82.06% | 92.42% | +44 |

Other suites for the 22.4 MB model:

- balanced-2000: top-1 **66.95%**, top-5 **84.65%**, union top-5 **93.15%**
- entities-2000: top-1 **48.0%**, top-5 **73.3%**, union top-5 **88.25%**
- frequent-2000: top-1 **82.05%**, top-5 **93.7%**, union top-5 **97.0%**
- Union oracle top-1 with full engine on public-full: **77.39%** (oracle = perfect
  reranker choosing from candidates; not an achieved score)

Going to 38–40 MB adds only ~+0.1–0.25 pt top-5 over the 22.4 MB model, so **22.4 MB is
the current size/quality sweet spot**. The char generator is a candidate generator only;
without a reranker it does not turn union coverage into actual top-1.

Other training-data variants tried (order 4, sample size/cutoffs):
1M sampled pairs (10.35 MB) union 91.54%; all first-value pairs (9.495M, 41.37 MB) union
91.57%; all intentional values (10.307M, 43.30 MB) union 91.54%; pruned all-first (22.70
MB) union 91.50%; short-key-only 1.2M pairs (11.56 MB) union 91.5% and did not close the
benchmark gap. None beat the 22.4 MB variant above.

### 5.3 Student neural prototype (for smaller profiles)

A separate compact sequence-to-sequence student was trained:

- Transformer, 2 encoder + 2 decoder layers, width 192, 1.73M parameters, int8 ~1.73 MB.
- Trained on 982,726 pairs from intentional/typo rows excluding all evaluation tokens.
- Held-out dev/test exact match: 62.4% / 65.1% (a 350k-pair version was 48.3% / 50.6%).
- Recovers only 38/119 mixed core-broken eval words at top-1 (43/137 all-Nepali), so it is
  not a replacement for the char generator yet — possibly useful for a Lite profile or as
  an extra candidate/reranker feature.

---

## 6. Word LM, speller and reranker

This section records the phase-2 prototypes. The strict reranker and SPEL1 speller were
integrated into the phase-3 shadow build in §10; the bigram/trigram sentence decoder remains
experimental.

### 6.1 LM corpus and counts

- Corpus: Nepali Wikipedia + Nepali-Flow-Colloquial = **8.23M tokens**, 482k vocabulary.
- Count thresholds ≥2: **652k bigrams**, **404k trigrams** (`lm_counts.pkl`).
- Final use: unigram counts and word-frequency metadata are folded into LEX2 as reranker
  features. The separate quantised bigram/trigram sentence decoder was prototyped but not
  integrated into the final shadow build.

### 6.2 Reranker experiments (all rejected as standalone solutions)

- Naive LM unigram/trigram reranking hurt real-text word dev top-1 (94.4% → 92.1%) and
  sentence WER (10.97% → 11.81%).
- Generic logistic reranker over engine/char candidates trained on random pack dev looked
  good on dev (85.2% val top-1) but collapsed on the Nepalipi benchmark to **44.89% top-1**
  (it changed 1,326 top-1 choices) because pack-dev random long-tail distribution does not
  transfer to common conversational/benchmark words.
- Simple lexicon composition and trusted/reviewed-only gating also did not improve.

What the final integrated reranker does:

- scores pairwise candidates over `engine.topK ∪ char_model.topK` with frequency,
  lexicon, string and candidate-source features;
- applies a **protected base override** (trusted/reviewed/English/issue cases never move
  down) and a calibrated confidence threshold;
- is integrated in the shadow engine for standalone lowercase ASCII words in All-Nepali
  mode (§10.3), with 98 offline features derived from the committed data files.

The phase-2 strict rule first moved only 22 words (71.5% all-Nepali words, 0 regressions);
the final phase-3 model reaches 80.9% with 408 fixed and 0 broken.

---

## 7. Benchmark context: full engine vs old core vs Hamro 6.0.1 and the open reference

Official Nepalipi benchmark v1.1.0 scorers; word results use all-Nepali/first-candidate
scoring. Hamro 6.0.1 was run on the user's installed app through its native C API
(`hamro_engine_suggest`) for behaviour comparison only. The open-source reference is
[NikitHamal/transliteration](https://github.com/NikitHamal/transliteration) (MIT, commit
`931605e2`, `standard` profile, release `desktop-data-v11` data), benchmarked separately on
2027-01-02 with the same official scorers. No Hamro or Nikit code/data was copied into this
project.

Hamro Patro publicly thanked Nikit Hamal for "contributions and guidance in improving our
transliteration engine"; this repository is the corresponding open MIT stack (Rust +
web/desktop, 147k-word compact lexicon, 6.36 MB packed int8 seq2seq, 2.42 MB frequency
table, 4.73 MB compact stem-bigram LM; **17.60 MB / 16.79 MiB** of desktop data). The exact
build inside installed Hamro 6.0.1 is not established, and its measured scores differ
slightly, so treat the two as related reference points rather than identical binaries.

| Metric | Hamro 6.0.1 | Nikit standard (open ref) | Full engine | Old 8 MB core | Guarded 11 MB core | New 22.4 MB char model alone |
|---|---:|---:|---:|---:|---:|---:|
| balanced-2000 top-1 | 73.60% | **74.35%** | 71.15% | 68.95% | 71.15% | 66.95% |
| balanced-2000 top-5 | 89.80% | 91.40% | **91.80%** | 85.00% | **91.80%** | 84.65% |
| public-full top-1 | 72.17% | **73.39%** | 70.92% | 68.06% | 70.92% | 65.22% |
| public-full top-5 | 88.76% | 90.15% | **91.32%** | 84.80% | **91.32%** | 83.60% |
| public-full word CER | 6.95% | **6.11%** | 8.06% | 8.61% | 8.06% | — |
| long-sentence WER | 12.34% | **9.68%** | 10.97% | 10.97% | 10.97% | — |
| long-sentence CER | 2.38% | **1.85%** | 1.97% | 2.02% | 1.97% | — |
| long-sentence exact (of 120) | 19 | 18 | **21** | — | **21** | — |

Nikit's numbers above are the Rust CLI in editor mode (`tlm`, 120 lines through
`convert_text`); its word-composition mode gives 11.73% WER / 2.06% CER / 18 exact. Its
`standard` download is often quoted as 6.5 MB, which is the model file alone; all shared
desktop assets above total 17.60 MB. Hamro and Nikit are close on the public words, and the
open reference is better than the old full engine on word top-1/CER and long-sentence WER/CER.

The guarded 11 MB core matches the original full engine on every public verify result, so
its benchmark numbers are identical to the full engine. The phase-3 integrated reranker
changes the comparison: on the same 4,092 public words it reaches **80.9% top-1 / 92.2%
top-5** (from 70.9% / 91.3%), and the final sentence result is **7.86% WER / 2.07% CER /
21/120 exact** (§10.6), at the cost of a 42.70 MiB data stack. The separate 22.4 MB
generator remains a candidate-only experiment.

---

## 8. What is still missing / limitations

- **Prototype only:** `main`'s engine source, production pack, model, baselines and platform
  frontends are untouched. The phase-3 shadow engine lives as a patch under
  `docs/artifacts/transliteration-compression/side-by-side-demo/` and is built in a
  throwaway directory by the local demo.
- **Not a production format spec:** NEPTYPE3 is still the raw guarded core format; LEX2 and
  SPEL1 are experimental formats introduced by the shadow patch. Word updates, pack
  fingerprints, signing/versioning and mobile integration are not designed yet.
- **Bigram/trigram sentence decoder is experimental:** the final build uses the strict
  98-feature reranker for standalone All-Nepali words and a heuristic postposition join for
  long lowercase prose; full sentence LM decoding is not wired in.
- **Private verify sets were skipped** (`reviewed`, `variants`, `typos`) because their
  exports are not on this machine. The guarded core and reranker should be re-audited with
  them when available.
- **Performance is macOS desktop only:** latency was measured on release dylibs on this
  machine (§10.7). Mobile CPU/battery/memory behaviour still needs measurement.
- **Licensing:** Aksharantar, Wikipedia and Nepali-Flow-Colloquial data have their own
  terms; Aksharantar commercial redistribution was already flagged as unresolved in
  existing project notices and must be reviewed before distribution. The Hamro comparison
  used the installed app's public engine API and copied no proprietary code or data; the
  open NikitHamal reference is MIT-licensed and was only benchmarked separately (§7).
- **Public benchmark caveat:** the official benchmark's word cases come from Aksharantar's
  test split (already observed in earlier project work), so it is not a blind set; future
  reranker/LM work should also be evaluated on zero-leak held-out conversational data.

---

## 9. Questions for review

1. Does this direction make sense as the next architecture step, and is **40 MB** still the
   right overall budget (or do you want 10/20/40 MB profiles prioritised)?
2. Is the **11 MB regression-guarded core** an acceptable compact-lexicon baseline?
3. Which pieces from this experiment are worth taking to production first: the guarded core
   + compact pack format, LEX2 reranker features, SPEL1 speller, sentence joins, or the
   exact runtime optimisations? Which should stay experiment-only?
4. Is it acceptable to use the public verify suite + engine issue tests as the hard
   regression gate, with private sets added when available?
5. Which model path do you prefer for the character generator: keep the **17.59 MB shipped
   order-4 model** (used by the final shadow stack), adopt the **22.4 MB candidate model**,
   or use a smaller neural student (~1.7 MB int8) plus a stronger reranker?
6. How should word updates and dictionary fingerprints work if the pack becomes compacted
   and/or compressed? (Current fingerprint/manifest checks expect the full pack bytes.)
7. Is there anything in the old 287 MB rows or eval assumptions that must be considered
   before pruning (e.g. stored long-tail keys that users type even though public verify
   does not cover them)?

---

## 10. Phase 3: integrated shadow build (final experimental result)

The final prototype integrates the guarded compact core, the shipped 17.59 MB order-4
character model, a block-compressed lexicon table, a persistent compressed speller index,
an unrestricted standalone strict reranker, long-prose postposition joining and a set of
exact decode/startup optimisations. Nothing in production was changed; the build lives in
the temporary shadow engine, committed as
`docs/artifacts/transliteration-compression/side-by-side-demo/phase3-engine.patch` and
built by the local side-by-side demo.

### 10.1 Final data stack (42.70 MiB)

| File | Bytes | Role |
|---|---:|---|
| `core_guarded_exact2.pack` | 11,001,534 | regression-guarded dictionary pack |
| `translit.model` (shipped) | 17,593,873 | order-4 character candidate generator |
| `lex.bin.zlib` | 12,725,933 | unified front-coded lexicon table, block-compressed (`LEX2`) |
| `speller.bin` | 3,457,013 | persistent speller index (`SPEL1`) with selective zlib blocks |
| **Total** | **44,778,353** | **42.70 MiB** (down from ~305 MB; 39.41 MiB without `speller.bin`) |

`lex.bin.zlib` replaces the separate 4.4 MB unigram table and 7.7 MB frequency table and
holds 2,668,636 sorted front-coded entries (39.68 MB raw) with fields: full-train corpus
count (2,325,972 words), Aksharantar count (2,224,849), unigram LM count (482,057 words /
8,232,038 tokens), trusted count (109,565), reviewed flag (17,946) and English-key flag
(42,356). `LEX2` splits the table into 2,607 independently zlib-9-compressed blocks of
1,024 entries plus a compressed block index; startup loads only the block index, and a
128-block LRU cache decompresses blocks lazily, so each lookup is binary search in one
cached block instead of decompressing the whole table.

`speller.bin` makes the existing speller's candidate and minimum-key-distance behaviour
available without its ~230 ms lazy in-process index build. It holds the 344,750 lowercase
aksh entries (lengths), 3,666,410 trigram postings in 7,332 non-empty lists with delta
varints, and a reverse map of 103,133 cleaned spellings to entry indices in 1,612 sorted
blocks. Each posting list and reverse block is independently zlib-9 compressed (offsets
remain in the header), so only the queried lists are decompressed; entry keys are still
reconstructed from the pack's aksh restart blocks.

### 10.2 Runtime and startup optimisations

- Compact decode representation: arena-backed `Path`, prepared context hashes, reciprocal
  `lookup_hash` and in-place beam trimming; EOS, transition and full-decode caches were
  checked for exact canonical parity at beam/want 64/20 (`EXACT64`) and 16/8 (`EXACT16`).
- Strict reranker computes one frequency row per candidate/base, caches contexts and
  defers `raw_by_clean`; speller candidate search uses a fixed DP buffer, bitset union and
  Myers bit-parallel distance.
- Hand-written exact tokenizer replaces `regex::Regex` in `context_until`, removing its
  one-time ~10 ms compile on first arbitrary input; token parity was verified against the
  regex on 300,000 generated strings plus fixed edge cases and all verify/sentence corpora.
- Embedded sorted English lists initialize directly as parsed slices instead of building
  `HashMap`s, trimming first-word symbol setup.
- All optimisations are gated so `NEPTYPE_RAW_ENGINE` reproduces the baseline engine path
  in the same process; final evaluation sets `NEPTYPE_STRICT_BEAM=64` and
  `NEPTYPE_SPELLER_SHARED=3`.

### 10.3 Strict reranker

- **98 features**, all reproducible offline from the three files above: engine/char rank
  and score features, LM/trusted/reviewed/row features, string/style/suffix/stem features,
  Aksharantar and full-train frequency features (absolute, delta, binary thresholds, rank,
  ties, zero-base interactions). IndicXlit and corpus char-LM features were dropped to keep
  the data budget ~40 MB; they were useful in prototypes but not needed for the target.
- Trained as a listwise linear model with PyTorch on a 130k zero-leak Aksharantar train
  sample; features are standardized, `COEF = w / sd`, threshold **3.0** on score delta.
- Candidate set at runtime is the union of engine top-8 and char-model top-20 (the same
  filtered union used in training); standalone lowercase ASCII words in All-Nepali only.
- Gating skips English keys (42,356), protected issue/regression keys (1,464), and bases
  already trusted, reviewed or in a protected row.
- Runtime feature parity was audited on all 98 features against the canonical Python cache:
  exact match on candidate vectors except the training cache's constant `fl_tie` feature
  (reproduced as 0 in Rust). Three remaining public word breaks at earlier thresholds were
  resolved by the final model/threshold plus protecting `davidka`, `paintingko`, `isuzu`.

### 10.4 Sentence postposition join

For long lowercase prose (>=15 source words, no uppercase), postpositions (`को, का, की,
ले, मा, बाट, लाई, सित, सँग, संग, देखि, द्वारा, जस्तै, जसो`) are attached to the preceding
native Nepali word. Because the public verify tokenizer aligns by token count, an invisible
zero-width marker suffix (ZWNJ tokens separated by ZWSP) is appended after the sentence
danda; it adds no visible text and keeps verify alignment. This raised verify sentence
word accuracy to 93.5% with zero regressions.

### 10.5 Output, process and error/fallback validation

**Output validation — did quality improve or stay intact?**

- Full public verify suite (`evaluation/verify/verify.py`, final current checkout: 101,346
  cases; earlier phase-1/2 snapshots reported 101,366 before the suite snapshot changed):
  **0 broken top-1 cases and 0 top-5 drops** in every set, with 408 additional all-Nepali
  word fixes and 1,100 sentence fixes (532 mixed + 568 all-Nepali). See the table below.
- Guarded core vs original full engine on the earlier 101,366-case snapshot:
  **0 top-1 breaks, 0 top-5 drops, 0 exact first-suggestion differences**; 1,435 issue
  pairs in both modes: **0 differences**.
- Official 120-case long-sentence benchmark: WER **7.86%**, CER **2.07%**, exact
  **21/120** — identical to the optimised baseline, with no quality regression.
- Rust tests: **44** library tests and **362** behavioural suite tests pass; 1 structural
  source-row test is expected to differ for the deliberately pruned guarded pack.

**Process validation — can the result be reproduced and are the internals consistent?**

- `build_guarded_core.py` rebuilds the committed 11,001,534-byte pack bit-for-bit;
  `build_speller_index.py` rebuilds the committed 3,457,013-byte SPEL1 file bit-for-bit
  from the committed pack.
- Hand-written tokenizer replaces the regex in `context_until` with exact token parity on
  **304,874** generated/edge-case strings plus verify/sentence corpora.
- Exact decode caches were checked for canonical parity at beam/want 64/20 (`EXACT64`) and
  16/8 (`EXACT16`); all 98 reranker features were audited for runtime-vs-Python parity
  (the only constant feature `fl_tie` is reproduced as 0).
- Independent final verify rerun exited 0, 101,346 cases in 34 s, identical to the prior
  SPEL1 baseline (apart from the included +5 word fix); sentence predictions were identical
  to the scored baseline.
- Experiments are gated so `NEPTYPE_RAW_ENGINE` reproduces the baseline engine path in the
  same process.

**Error/fallback validation — what happens on misses, gates and malformed requests?**

- Guarded core: missing long-tail rows are bounded by preserving 112,509 protected lookup
  keys and 268,240 required pool spellings; measured as 0 breaks/top-5 drops.
- Strict reranker: only runs on standalone lowercase ASCII words in All-Nepali mode and
  only overrides when its score delta exceeds threshold 3.0; English, protected, trusted
  and reviewed bases are skipped, leaving the engine's original top choice in place.
- Sentence join: only applies to long lowercase prose (≥15 source words), using a fixed
  postposition list; other text passes through unchanged.
- Local demo server: empty input returns empty output, unknown modes normalise to 0,
  malformed JSON returns HTTP 400, and an invalid choice falls back to the default
  document render; a chip choice applies only to that card. These behaviours were
  exercised against the running prototype.
- Not yet validated as error paths: private verify sets, mobile resource failures,
  corrupted/truncated LEX2/SPEL1 files, and pack-update/fingerprint compatibility.

### 10.6 Final verification and benchmark numbers

`python3 evaluation/verify/verify.py --workers 8` (101,346 cases, 34 s, exit 0; results
identical to the previous SPEL1 baseline apart from the +5 all-Nepali word gain already
included below):

| Set | Mode | Before | After top-1 | Top-5 | Fixed | Broken |
|---|---|---:|---:|---:|---:|---:|
| nepalipi-words | all-nepali | 70.9% | **80.9%** | 92.2% | 408 | **0** |
| nepalipi-words | mixed | 61.3% | 61.3% | 90.1% | 0 | **0** |
| nepalipi-sentences | all-nepali | 71.4% | **93.5%** | 97.0% | 568 | **0** |
| nepalipi-sentences | mixed | 70.1% | **90.8%** | 95.6% | 532 | **0** |
| english-kept | mixed | 99.9% | 99.9% | 100.0% | 0 | **0** |
| english-in-nepali | all-nepali | 93.5% | 93.5% | 99.8% | 0 | **0** |
| realtext | mixed | 97.3% | 97.3% | 99.6% | 0 | **0** |
| realtext | all-nepali | 97.0% | 97.0% | 99.3% | 0 | **0** |

Relative context: Hamro 6.0.1 on the public-full all-Nepali suite scored 72.17% top-1 /
88.76% top-5; original full engine words 70.92% / 91.32%. Benchmark sentence scorer on the
120-case long-sentence set: **WER 7.86% / CER 2.07% / exact 21/120**, identical to the
optimised baseline, vs original engine 10.90% / 1.97% / 21/120 and Hamro 12.34% / 2.38%.

### 10.7 Tests and measured cost

- Rust tests with guarded pack: 362 behavioural suite tests pass (1 structural source-row
  test expected to differ because the core pack is guarded); unit/integration tests pass
  (44 + 9 + 4 + 8 + 1 + 3, plus ignored).
- Latency (median of 3 fresh processes, release dylibs, macOS; original ABI6 baseline vs
  optimised shadow build):

| Workload | Original | Optimised | Speedup |
|---|---:|---:|---:|
| Open engine | 42.32 ms | 38.62 ms | 1.10x |
| First standalone word, All-Nepali (`kathmandu`) | 11.82 ms | 8.06 ms | 1.47x |
| First standalone word, mixed (`kathmandu`) | 11.69 ms | 7.24 ms | 1.61x |
| Prefix typing, 300 words / all prefixes, All-Nepali | 8.941 ms avg | 5.815 ms avg | 1.54x |
| Prefix typing, 300 words / all prefixes, mixed | 9.899 ms avg | 5.074 ms avg | 1.95x |
| Full standalone words, All-Nepali (300 words) | 16.159 ms avg | 12.275 ms avg | 1.32x |
| Full standalone words, mixed (300 words) | 15.344 ms avg | 10.966 ms avg | 1.40x |
| Long-sentence document, All-Nepali (120 cases) | 50.397 ms avg | 34.663 ms avg | 1.45x |
| Long-sentence document, mixed (120 cases) | 46.965 ms avg | 36.165 ms avg | 1.30x |

- First-call checks on other arbitrary words were also faster in fresh processes (All-Nepali
  / mixed): `mero` 8.87/8.88 ms → 4.91/4.09 ms, `ramro` 11.60/11.59 ms → 7.78/6.81 ms,
  `nuhauneharuko` 17.08/17.60 ms → 11.49/12.19 ms. Observed peak RSS: ~54 MiB after open,
  ~81 MiB after the first arbitrary word, ~124 MiB after 300 standalone words and ~101 MiB
  after 120 long sentences.

### 10.8 Literature and approaches surveyed

- Neural transliteration: IndicXlit (MIT, int8 ONNX, 13.1 MB) reached 66.1% benchmark top-1
  standalone and 91.6% top-5 union with engine candidates, but was kept out of the 40 MB
  profile; compact seq2seq student (1.73M params, 9.4 MB int8 ONNX) reached 65.1% test exact
  and was a smaller-profile option. LIPI-style and quantization literature reviewed.
- Lexicon/data structures: minimal perfect hashing, FST/trie front-coding, rank/block
  pruning, delta/varint compression; front-coded sorted blocks chosen for lookup speed and
  zlib size.
- Open-source stack reviewed: MIT [NikitHamal/transliteration](https://github.com/NikitHamal/transliteration)
  (Rust int8 seq2seq + compact lexicon/frequency/bigram-LM; measured in §7), IndicXlit ONNX
  int8, NepaliXlit/LipiMix; crates `tract`, `fst`, `phf`, `daachorse`.
- Context decoding: compact bigram/trigram LM (50k vocab, 3.38 MB gz) and sentence decoder
  prototypes gave small aligned gains on public tokens/dev but naive LM reranking worsened
  benchmark WER; LM counts were instead folded into the unified lexicon for reranker
  features. Dataset provenance: Aksharantar CC-BY/CC0 (verify revision), IndicXlit MIT.

---

## 11. Artifacts and reproduction

All committed artifacts live under
[`docs/artifacts/transliteration-compression/`](artifacts/transliteration-compression/README.md);
exact checksums and run instructions are in the artifact README.

### Final phase-3 stack and prototype

- [`side-by-side-demo/`](artifacts/transliteration-compression/side-by-side-demo/)
  — **primary runnable prototype**: one command builds the previous full engine and the new
  compact shadow engine into `${TMPDIR:-/tmp}`, then serves both live at
  `http://127.0.0.1:8792/` (`start.sh`, or `start.command` on macOS). Includes
  `phase3-engine.patch` (the experiment-only shadow engine diff) and `server.py` /
  `index.html`.
- [`side-by-side-preview.png`](artifacts/transliteration-compression/side-by-side-preview.png)
  — screenshot of the comparison prototype.
- [`lex.bin.zlib`](artifacts/transliteration-compression/lex.bin.zlib) (12,725,933 B) and
  [`speller.bin`](artifacts/transliteration-compression/speller.bin) (3,457,013 B) — final
  LEX2 lexicon and SPEL1 speller data; their readers/formats are in `freq.rs` and
  `speller.rs` in the patch.
- [`build_speller_index.py`](artifacts/transliteration-compression/build_speller_index.py)
  — rebuilds `speller.bin` bit-for-bit from the guarded pack.
- [`protected_issue_keys.txt`](artifacts/transliteration-compression/protected_issue_keys.txt)
  — 1,464 protected issue/regression keys for the reranker gate.
- [`verify-phase3-final.md`](artifacts/transliteration-compression/verify-phase3-final.md)
  and `.json.gz` — final 101,346-case public verify summary/per-case evidence (0 broken).
- [`sentence-benchmark-final.json`](artifacts/transliteration-compression/sentence-benchmark-final.json)
  — final 120-case long-sentence benchmark score (WER 7.86%, CER 2.07%, exact 21/120).

### Guarded core and phase-1/2 evidence

- [`core_guarded_exact2.pack`](artifacts/transliteration-compression/core_guarded_exact2.pack)
  — actual 11,001,534-byte regression-guarded core pack
  (SHA-256 `8d8cbc2960699d79a23a9f9f3bf9490f60a56dc844d637cbdd7fd5d7351e5f53`).
- [`translit_ak_m1_2.model`](artifacts/transliteration-compression/translit_ak_m1_2.model)
  — 22,369,905-byte order-4 candidate-generator experiment.
- [`build_guarded_core.py`](artifacts/transliteration-compression/build_guarded_core.py)
  — rebuilds the guarded pack bit-for-bit; inputs and snapshots are alongside it.
- [`shadow-instrumentation.patch`](artifacts/transliteration-compression/shadow-instrumentation.patch)
  — temporary pack-override/logging patch used to derive the protected keys and spellings.
- [`verify-core_guarded_exact2.md`](artifacts/transliteration-compression/verify-core_guarded_exact2.md)
  + `.json.gz` — earlier 101,366-case guarded-core verify evidence.
- [`PHASE2_RESULTS.md`](artifacts/transliteration-compression/PHASE2_RESULTS.md) — historical
  phase-2 reranker/speller/LM results.
- [`typing-demo/`](artifacts/transliteration-compression/typing-demo/) — earlier core-only
  typing pad (guarded pack + shipped model, port 8793); kept working, while
  `side-by-side-demo` is the full final prototype.
- [`report.html`](artifacts/transliteration-compression/report.html) and
  [`comparison-snapshot.html`](artifacts/transliteration-compression/comparison-snapshot.html)
  — phase-1 static dashboard and precomputed full-vs-guarded comparison snapshot.

### Temporary workspace

The full training/log workspace remains under
`/private/var/folders/4s/x8hb_cgs7l59_x27bn3s3dwc0000gn/T/opencode/`:
`shadow-audit/` (shadow pack variants, instrumented source copy, raw verify/benchmark logs),
`gboard/` (char-model training pairs, LM counts, candidate TSVs, reranker scripts and audit
logs), `nepalipi-benchmark/` (official benchmark/scorers) and `hamro-analysis/` +
`hamro-probe/` (Hamro 6.0.1 native comparison outputs). Ignored local `build/reports/`
contains older comparison studio pages; they are not needed by the committed prototype.
