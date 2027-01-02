# Phase 2 results: verified reranker, compact speller index, compact LM

Historical phase-2 milestone for PR #489; the final integrated stack and final numbers are
in [report §10](../../TRANSLITERATION_COMPRESSION_EXPERIMENT.md#10-phase-3-integrated-shadow-build-final-experimental-result).
No production files changed.

## 1. Strict word reranker — full public verify result

Implemented the strict reranker decisions in a Python verification wrapper around the
regression-guarded shadow engine and ran the full current public verify suite (101,346 cases).
The reranker was applied only to standalone word candidates in All Nepali mode; document
(sentence) rendering was left unchanged.

| Set | Mode | Before top-1 | After top-1 | Fixed | Broken | Top-5 drops |
|---|---|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 61.3% | 61.3% | 0 | 0 | 0 |
| nepalipi-words | all-Nepali | 70.9% | **71.5%** | **22** | **0** | 0 |
| english-kept | mixed | 99.9% | 99.9% | 0 | 0 | 0 |
| english-in-nepali | all-Nepali | 93.5% | 93.5% | 0 | 2* | 0 |
| realtext | mixed | 97.3% | 97.3% | 0 | 0 | 0 |
| realtext | all-Nepali | 97.0% | 97.0% | 0 | 0 | 0 |
| nepalipi-sentences | mixed | 70.1% | 70.1% | 0 | 0 | 0 |
| nepalipi-sentences | all-Nepali | 71.4% | 71.4% | 0 | 0 | 0 |

\* The two `english-in-nepali` top-1 breaks are `lacquer` and `walla`, which are not in the
reranker decision map. They are an existing English-section drift between the guarded pack
(older `लेकर`/`वाल`) and current verify data (`ल्याकर`/`वाला`). The reranker made **0 changes**
on `english-in-nepali`. Rebuilding the final pack from current sources resolves these.

### Strict override rule

The reranker only overrides when all hold:

1. input has a pack row;
2. engine top-1 is **not** among that row's values (rule/fallback-generated top-1);
3. top-1 is not trusted/reviewed/English/issue-protected;
4. replacement candidate is already inside engine top-5 (so top-5 set is unchanged);
5. reranker score > threshold (T = 1.5).

With this rule, verified result is **+22 top-1 fixes on nepalipi-words all-Nepali with 0
reranker-caused regressions and 0 top-5 drops** across the full public suite.

### Sentence/document experiment

When the same token-level strict decisions were applied inside `document()` sentence
rendering, they broke 24 `realtext` words and 1 `nepalipi-sentences` word (mostly
chandrabindu/nasal spellings, e.g. `भेटौँला → भेटौला`). Sentence rendering is therefore left
untouched in this strict mode; a context-aware sentence reranker using the word LM is the
next task.

## 2. Compact speller index (no rapidfuzz dependency)

Built a pure-Python prototype index: character-trigram inverted postings over the 344,750
Roman keys in the guarded core, candidate retrieval, then banded Levenshtein (distance ≤ 2).
Evaluated on the same 3,114 sampled typo rows whose intended word is in the trusted list.

| Source | Top-1 | Top-5 |
|---|---:|---:|
| Guarded engine baseline | 7.58% | 10.69% |
| New char model baseline | 1.38% | 4.88% |
| Rapidfuzz nearest-key prototype | 62.75% | 87.89% |
| **Self-contained trigram index + Levenshtein** | **63.29%** | **88.70%** |

Index footprint / speed prototype:

- 7,326 distinct trigrams, 3,666,442 postings
- raw serialized index: **4.15 MB raw / 1.78 MB gzip**
- built from core keys in **0.9 s** in Python (could be built in Rust at startup; no index
  file needed on disk)
- query speed: ~18.6 ms per typo in prototype Python (Rust will be much faster)
- all 3,114 sampled trusted typo intents exist as values in the core lexicon; their nearest
  core Roman key is edit distance 1 or 2

## 3. Compact word LM prototype

- top 50k unigram vocabulary
- 577,157 bigrams, 359,113 trigrams
- serialized: **5.56 MB raw / 3.38 MB gzip**
- current reranker uses only unigram log-probability; bigram/trigram context still pending

## 4. Budget snapshot

| Component | Size |
|---|---:|
| Guarded compact core | 11.00 MB raw / 3.40 MB zlib |
| Shipped char model (current verified base) | 17.59 MB |
| Alternative new char model | 22.25 MB |
| Compact word LM | 5.56 MB raw / 3.38 MB gz |
| Trigram speller index | 4.15 MB raw / 1.78 MB gz (or built at runtime) |
| Reranker weights | <1 KB |

Note: the verified strict reranker currently uses the shipped char model as engine base and
the new model as an extra candidate source in the offline prototype. The final single-model
choice (shipped 17.6 MB vs new 22.25 MB with regression guard) still needs a decision; the
40 MB budget works if pack/LM/index are stored compressed or the smaller shipped model is used.

## Next at phase 2 (all since addressed in the final shadow build; see report §10)

1. Integrate strict reranker feature computation (or the verified rule) into the shadow Rust
   engine candidate path and re-run full verify + issue tests.
2. Context-aware sentence reranker using compact LM bigram/trigram features.
3. Choose final char-model strategy under 40 MB (shipped vs new + guard).
4. Build compact speller into the shadow engine and evaluate trusted typo gate.
5. Update PR report and artifacts with final artifact bundle.
