# Experimental artifacts: compact offline transliteration prototype

Artifacts for draft PR #489. This branch adds the report, experimental data/code and a local
side-by-side typing prototype; **no production source, pack, model, baseline or frontend on
`main` is changed.** These are experiment artifacts and are not necessarily meant to be
merged as-is.

Final report: [`docs/TRANSLITERATION_COMPRESSION_EXPERIMENT.md`](../../TRANSLITERATION_COMPRESSION_EXPERIMENT.md)

## Final shadow stack (42.70 MiB)

The phase-3 shadow engine combines the regression-guarded 11.00 MB core, the shipped
17.59 MB character model, a block-compressed LEX2 lexicon, a persistent SPEL1 speller index
and a strict 98-feature reranker, plus sentence postposition joining and exact runtime
optimisations.

| File | Bytes | Role |
|---|---:|---|
| `core_guarded_exact2.pack` | 11,001,534 | regression-guarded core pack (NEPTYPE3) |
| `translit.model` (shipped, not duplicated here) | 17,593,873 | order-4 character candidate generator |
| `lex.bin.zlib` | 12,725,933 | LEX2 sorted block-compressed frequency lexicon |
| `speller.bin` | 3,457,013 | SPEL1 persistent trigram/reverse speller index |
| **Total** | **44,778,353** | **42.70 MiB** (39.41 MiB without `speller.bin`) |

### Final measured results

- Public verify suite (final current checkout, 101,346 cases, exit 0): **0 broken, 0 top-5
  drops** in every set. All-Nepali words **70.9% → 80.9%** top-1 (408 fixed), mixed words
  **61.3%** unchanged; All-Nepali sentences **71.4% → 93.5%** (568 fixed), mixed sentences
  **70.1% → 90.8%** (532 fixed); English/realtext unchanged.
- Official 120-case long-sentence benchmark: **WER 7.86% / CER 2.07% / exact 21/120**,
  identical to the optimised baseline and 0 errors.
- Latency: faster than the original engine on every measured workload — engine open 1.10x,
  first word 1.47x/1.61x, prefix typing 1.54x/1.95x, full words 1.32x/1.40x, long sentences
  1.45x/1.30x (All-Nepali/mixed; median/avg from the report §10.7).
- Tests: 44 library + 362 behavioural suite tests pass; 1 structural source-row test is
  expected to differ for the pruned guarded pack.

See the report §10 for the final stack tables, latency, memory observations and limits, and
§7 for the external comparison including the open MIT reference
[`NikitHamal/transliteration`](https://github.com/NikitHamal/transliteration) (17.60 MB
desktop data; 73.39% public-full top-1 / 90.15% top-5 / 6.11% word CER; 9.68% long-sentence
WER in editor mode). The reference was benchmarked separately on 2027-01-02; no code or
data was copied.

Expanded benchmark breakdown (report §7, official scorers): the final stack leads all four
word suites (`balanced-2000` 81.80/92.75/4.98, `frequent-2000` 91.65/96.85/1.66,
`entities-2000` 69.95/87.55/10.29, `public-full` 80.89/92.20/5.28 as top-1/top-5/CER)
and all three substantial word categories on top-1/top-5/CER. On 120 long sentences it has
the best WER/exact among the compared engines (7.86% / 21 of 120); Nikit editor keeps a
lower sentence CER (1.85% vs 2.07%). Sentence WER is lower than both comparators in 9/12
categories. Human-NE (4,075) is not published in either repository; Nikit's site reports
87.6% for standard/lite only, so it was not independently benchmarked here. Full tables are
in `benchmark-breakdown.json`.

## Run the side-by-side typing pad (recommended prototype)

Requires Rust (the checkout's pinned toolchain) and Python 3. From the PR checkout:

```sh
docs/artifacts/transliteration-compression/side-by-side-demo/start.sh
# opens http://127.0.0.1:8792/  (macOS: double-click side-by-side-demo/start.command)
```

The script builds both real Rust shared libraries in a throwaway directory under
`${TMPDIR:-/tmp}` and serves a single local page with two live cards:

- **Previous engine** — original full pack (287.29 MB) + shipped model.
- **New compact engine** — guarded core + LEX2 + SPEL1 + strict reranker + sentence join
  (42.70 MiB data stack), using `NEPTYPE_STRICT_BEAM=64` and `NEPTYPE_SPELLER_SHARED=3`.

Features: live Roman→Nepali conversion, Nepali + EN / All Nepali modes, clickable candidate
chips for the active word (applied to that engine only), copy output, same/diff tag and
per-engine timing. Everything is local; no telemetry and no typed text leaves the machine.
`NEPTYPE_DEMO_PORT=...` overrides the port. Suggestion chips use each engine's ranked
candidate API; document output uses the full document renderer, so the first chip and
current document word can differ (for example the new reranker's word-level top choice can be
applied with one click).

If the production `engine/data/neptype.pack` is missing (it is gitignored), `start.sh` stages
it with `scripts/engine-data.py check` before building. Tracked production files are not
modified.

![Side-by-side typing pad preview](side-by-side-preview.png)

## Output, process and error/fallback validation

- **Output:** full 101,346-case public verify run against the original engine: 0 broken and
  0 top-5 drops; guarded-core phase-1 check on the earlier 101,366-case snapshot also had 0
  exact first-suggestion differences and 0 differences on 1,435 issue pairs; sentence
  benchmark unchanged at WER 7.86% / CER 2.07% / 21/120 exact.
- **Process:** `build_guarded_core.py` rebuilds the pack bit-for-bit;
  `build_speller_index.py` rebuilds `speller.bin` bit-for-bit; tokenizer parity on 304,874
  strings; decode-cache parity at beam/want 64/20 and 16/8; runtime feature parity on all 98
  reranker features; independent final verify rerun identical (apart from included fixes).
- **Errors/fallbacks:** strict reranker only overrides standalone lowercase ASCII words in
  All-Nepali mode above score threshold 3.0 and skips protected/trusted/reviewed/English
  bases; sentence join applies only to long lowercase prose (≥15 source words); demo server
  handles empty input, invalid modes, malformed JSON (HTTP 400) and invalid choices by
  falling back to the document renderer; `NEPTYPE_RAW_ENGINE` reproduces the baseline path.
  Not yet covered: private verify sets, mobile resource failures, corrupted LEX2/SPEL1 files
  and pack-update/fingerprint compatibility.

## Artifact index

| File / folder | What it is |
|---|---|
| `side-by-side-demo/` | Runnable final previous-vs-new prototype: `index.html`, `server.py`, `start.sh`, `start.command`, and `phase3-engine.patch` (experiment-only shadow engine diff). |
| `side-by-side-preview.png` | Screenshot of the side-by-side typing pad. |
| `lex.bin.zlib`, `speller.bin` | Final LEX2 lexicon and SPEL1 speller data files; reader/format code is in `phase3-engine.patch` (`freq.rs`, `speller.rs`). |
| `build_speller_index.py` | Pure-Python stdlib builder reproducing `speller.bin` (3,457,013 B, SHA-256 `aacf3ea4…f2b82c5`) from `core_guarded_exact2.pack`. |
| `protected_issue_keys.txt` | 1,464 protected issue/regression keys used by the reranker gate. |
| `verify-phase3-final.md` / `.json.gz` | Final public verify summary and per-case results (101,346 cases, 0 broken). |
| `sentence-benchmark-final.json` | Final official 120-case long-sentence benchmark score. |
| `sentence-benchmark-old.json` | Official 120-case long-sentence report for the original full engine (10.90% WER / 1.97% CER / 21 exact). |
| `word-benchmark-final.json`, `word-benchmark-old.json` | Official v1.1.0 word-benchmark reports for the final compact stack and original full engine across all four overlapping suites. |
| `benchmark-breakdown.json` | Derived word suite/category/length/pairwise tables and sentence category/length/pairwise tables for final, full, Hamro 6.0.1 and Nikit standard; includes Human-NE availability note. |
| `reference/nikit-standard-words.json` | Official v1.1.0 word-benchmark report for the MIT open-reference `NikitHamal/transliteration` standard profile (commit `931605e2`, release `desktop-data-v11`). |
| `reference/nikit-standard-sentences-editor.json` and `-word-composition.json` | Official v1.1.0 long-sentence reports for the same open reference in editor and word-composition modes. |
| `core_guarded_exact2.pack` | Actual 11,001,534-byte guarded core pack (pack id `50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7`). |
| `translit_ak_m1_2.model` | 22,369,905-byte order-4 candidate-generator experiment (not used by the final stack). |
| `build_guarded_core.py` | Rebuilds `core_guarded_exact2.pack` bit-for-bit from the production pack. |
| `allowed_values.txt.gz`, `protected_lookup_keys.txt.gz`, `pool_required_spellings.txt.gz`, `test_cases.json.gz` | Inputs/snapshots for the guarded-core build and issue-pair audit. |
| `shadow-instrumentation.patch` | Temporary pack-override/logging patch used to derive the guarded core lists. |
| `verify-core_guarded_exact2.md` / `.json.gz` | Phase-1 guarded-core verify evidence (earlier 101,366-case snapshot). |
| `PHASE2_RESULTS.md` | Historical phase-2 reranker/speller/LM prototype results. |
| `typing-demo/` | Earlier core-only typing pad (guarded pack + shipped model, port 8793); kept working, but the side-by-side demo is the full final prototype. |
| `report.html`, `comparison-snapshot.html` | Phase-1 static evidence dashboard and precomputed full-vs-guarded comparison snapshot. |

Binaries can be checked with `sha256sum` (macOS: `shasum -a 256`):

- `core_guarded_exact2.pack`: `8d8cbc2960699d79a23a9f9f3bf9490f60a56dc844d637cbdd7fd5d7351e5f53`
- `lex.bin.zlib`: `38e945828cd5217effe8311c34b348c697580745e4762aa568c792a09c6334b1`
- `speller.bin`: `aacf3ea4809b8f819bcca64078e74ac023d5c9fce1ec2ee158383e976f2b82c5`
- `translit_ak_m1_2.model`: `8cd7a89f05f941f7ea0ab0d2abeed1dffbb69255d033f53d50fae357c214f306`
- `side-by-side-demo/phase3-engine.patch`: `8f7f9bbd73e52a1fb93126af1f95272d1542c68b1fb51806f5f743864fe295cd`
- `build_speller_index.py`: `af59d40fa54d54c0a1283b828029d0710f3e969217001d389435f1e08ad8a087`
- `verify-phase3-final.md`: `e8a46dd3fbac5d4058f66dfc987b4c04b048daf983cb0fbaa07456a050689a25`
- `sentence-benchmark-final.json`: `7946f5358d9b0573d9edae4aed264e47dfd02eac437abfcfd07c5fde1566c9ab`
- `sentence-benchmark-old.json`: `e38af1cffcbced64bd31628df45260722a3f9d9e220d2ef1106d0e3400e7e085`
- `word-benchmark-final.json`: `99d34db392fa5f47ecdec1371d3ec6d63d6d805f31c486763c1b93d26cf20806`
- `word-benchmark-old.json`: `af74e0b43882ab2c7c22334768a69cd6529c77f56fdaa86a64a005cec43a14f5`
- `benchmark-breakdown.json`: `7db876451d43387d1c9f3921090dda68f7abf81c786740aa4d35ca1e41d3daf4`
- `reference/nikit-standard-words.json`: `e6f82c0075c67bb56d1f463491a66eb417d165784523e2c48ace56db44a163cd`
- `reference/nikit-standard-sentences-editor.json`: `47acc191bff5c0494ed4a37d0dd5ad92df209328b786cc44d95a1f8f2bf9aa9e`
- `reference/nikit-standard-sentences-word-composition.json`: `0bc46fb7180f49f4adb39c480fec8b458d44f7353d99db18f17b96be288ab28e`

## What the shadow patch changes

`side-by-side-demo/phase3-engine.patch` applies to the engine source in this checkout. It:

- adds `freq.rs` (LEX2 block-compressed lexicon loader with 128-block LRU cache),
  `speller.rs` (SPEL1 trigram + reverse-index speller), `strict.rs` (98-feature strict
  reranker, threshold 3.0, gate/protected keys) and `sentence.rs` (long-prose postposition
  join);
- modifies `core.rs`, `translit.rs`, `dictionary.rs` and `ffi.rs` for exact decode/startup
  optimisations, the reranker/speller promotion hook, tokenizer replacement, cached
  frequency/English lookups and sentence joining;
- adds the `flate2` dependency and build module declarations.

Experiment-only env knobs: `NEPTYPE_SHADOW_PACK_BYTES` / `NEPTYPE_SHADOW_PACK_ID` select the
guarded pack, `NEPTYPE_STRICT_BEAM` / `NEPTYPE_SPELLER_SHARED` set evaluation defaults
(64 / 3), `NEPTYPE_RAW_ENGINE` restores the baseline path, and `NEPTYPE_LOOKUP_LOG` /
`NEPTYPE_POOL_LOG` were used to derive the guarded core.

The patch is experimental code, not production cleanup: it carries the shadow pack override,
debug knobs and hard-coded model weights/protected keys. See the report for what could be
taken forward versus what is heuristic.

## Reproduce the guarded core and speller

From a checkout at this PR with the production pack generated at `engine/data/neptype.pack`
(287,286,998 bytes):

```sh
python3 docs/artifacts/transliteration-compression/build_guarded_core.py \
  --out /tmp/core_guarded_exact2.rebuilt.pack
shasum -a 256 /tmp/core_guarded_exact2.rebuilt.pack
# expected: 8d8cbc2960699d79a23a9f9f3bf9490f60a56dc844d637cbdd7fd5d7351e5f53

cd docs/artifacts/transliteration-compression
python3 build_speller_index.py
# writes speller.bin; expected SHA-256 above
```

> **Source snapshot note:** `allowed_values.txt.gz` is the exact 155,311-value allowed set
> the tested pack was built with. A few words in `engine/data` changed around #470; using
> that snapshot keeps the committed artifact and its verification results reproducible.

## Earlier core-only run and verification recipe

The guarded core can also be run with `shadow-instrumentation.patch` and
`evaluation/verify/verify.py` in a temporary checkout; see the report and
`verify-core_guarded_exact2.md` for the phase-1 evidence. The final phase-3 verify was run
with the shadow engine environment:

```sh
export NEPTYPE_ENGINE_LIBRARY=/path/to/libneptype_engine.dylib
export NEPTYPE_DICTIONARY_DIR="$PWD/build/shared-engine/dictionaries"
export NEPTYPE_DATA_DIR=/path/to/data-dir   # neptype.pack + translit.model
export NEPTYPE_SHADOW_PACK_BYTES=11001534
export NEPTYPE_SHADOW_PACK_ID=50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7
export NEPTYPE_STRICT_BEAM=64
export NEPTYPE_SPELLER_SHARED=3
python3 evaluation/verify/verify.py --workers 8 \
  --results /tmp/verify-phase3-final.json \
  --report /tmp/verify-phase3-final.md
```

## Caveats

Experimental prototype only. Private `reviewed`/`variants`/`typos` verify sets are skipped
when their exports are absent; performance is measured on macOS desktop only; licensing of
Aksharantar/Wikipedia/Nepali-Flow data needs review before distribution. See report §8.
