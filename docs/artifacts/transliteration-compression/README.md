# Experimental artifacts: regression-guarded compact transliteration core

These are the actual experimental binaries and evidence for PR #489. They are committed
to the draft branch so the core can be reviewed and run directly; **no production file,
manifest, pack path or baseline is changed by this PR.** This folder is experimental and
the binary artifacts should not be merged into `main`.

Source report: [`docs/TRANSLITERATION_COMPRESSION_EXPERIMENT.md`](../../../TRANSLITERATION_COMPRESSION_EXPERIMENT.md)

## Contents

| File | Size | SHA-256 | What it is |
|---|---:|---|---|
| `core_guarded_exact2.pack` | 11,001,534 B | `8d8cbc2960699d79a23a9f9f3bf9490f60a56dc844d637cbdd7fd5d7351e5f53` | **The actual regression-guarded compact core pack** (NEPTYPE3 schema, 11.00 MB raw / 3.40 MB zlib). Pack id `50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7`. |
| `translit_ak_m1_2.model` | 22,369,905 B | `8cd7a89f05f941f7ea0ab0d2abeed1dffbb69255d033f53d50fae357c214f306` | New order-4 `NTXLIT1` character generator (min3=1, min4=2) trained from the official Aksharantar Nepali train split. Candidate generator only; not wired into the engine/reranker yet. |
| `build_guarded_core.py` | 8.5 KB | `015c73c02e3cc549ea105fb66d071747839470c981837369582e037c58e2a03c` | Rebuilds `core_guarded_exact2.pack` from the production pack; reproduces the committed pack **bit-for-bit**. |
| `allowed_values.txt.gz` | 558 KB | `9f28df8dd05dc502f0d6e253ff4a2c7bb35be297e3f179e1b2009b13768c2d71` | Snapshot of the 155,311 allowed Nepali values used for the tested build (see source-drift note below). |
| `protected_lookup_keys.txt.gz` | 304 KB | `d9137b15b27d2ec6de5b44f83e1d6657f9af1b30b41e2bb9f8e8db1996414228` | 112,509 lookup keys whose full pack rows are preserved verbatim. |
| `pool_required_spellings.txt.gz` | 1.1 MB | `6d7ee25c48ee2213c976d762bfa1b593aa833284c6896d3de3422c31221765dc` | 268,240 inventory spellings required for exact `spelled`/`spelling_starts` behaviour. |
| `test_cases.json.gz` | 17 KB | `ad2ff621136dacad0d59e95cf33106abdb916d9b1568d48a57c988ccfd07b31b` | 1,435 typed→expected pairs extracted from `engine/tests` for the issue-regression audit. |
| `shadow-instrumentation.patch` | 4.2 KB | `a45d5dfd365877fd97202e2f863296409efa44640476a7779d55a652db85cf88` | Temporary change applied to a shadow checkout of `engine/src/dictionary.rs` to select an experimental pack via env vars and log lookups/pool queries. Not for production. |
| `verify-core_guarded_exact2.md` | 862 B | `2aa7a9dff7a7d2064a15a192f820ce559ecd7cfd5871e4c3a6b131a314c53aa9` | Public verify summary: 0 broken, 0 fell out of top 5 on 101,366 cases. |
| `verify-core_guarded_exact2.json.gz` | 645 KB | `ea503a3afe478c5da74cab8d475a4d33f740ab1d3435972d32461f3aec9820ca` | Full per-case public verify results (all 101,366 cases). |
| `report.html` | 22 KB | `639e6e9d6d028f1c4ba1e86035045eb3dc33b3d2068671e277a94f48c356dec6` | Static evidence dashboard (architecture, pack breakdown, regression tables, benchmark context). |
| `comparison-snapshot.html` | 50 KB | `3301e9690bea67db033816317db1e9f5f5a2b6c491216f41c2f5206b282922ed` | Static snapshot of the local comparison studio with precomputed full-vs-guarded outputs and char-model candidates; no server required. |
| `typing-demo/` | scripts + HTML | — | **Runnable local typing pad**: `start.sh` / `start.command` builds a throwaway shadow engine with the guarded pack and serves a full typing UI at `http://127.0.0.1:8793/`. |
| `typing-demo-preview.png` | 252 KB | — | Screenshot of the runnable typing pad. |

Checksums can be verified with `sha256sum core_guarded_exact2.pack` (macOS:
`shasum -a 256 core_guarded_exact2.pack`).

## Run the full typing pad locally

The actual runnable typing experience is in [`typing-demo/`](typing-demo/):

```sh
# from the PR checkout (needs Rust + Python 3; macOS or Linux)
docs/artifacts/transliteration-compression/typing-demo/start.sh
# macOS: or double-click start.command
```

It builds a **throwaway shadow engine** under `${TMPDIR:-/tmp}` with
`shadow-instrumentation.patch` and `external-pack,external-model` features, points it at the
committed `core_guarded_exact2.pack` + `engine/data/translit.model`, and starts a local web
pad at **http://127.0.0.1:8793/** (opens in the browser; `NEPTYPE_DEMO_PORT=...` overrides
the port). It uses the real Rust document engine for live Roman→Nepali conversion,
Nepali + EN / All Nepali modes, current-word candidate chips, and copy output. Nothing is
written to production files, and no text leaves localhost.

![Typing pad preview](typing-demo-preview.png)

## How the guarded core was built

1. A temporary copy of the engine was built with `external-pack,external-model` and the
   `shadow-instrumentation.patch` change to `dictionary.rs`, which:
   - permits an experimental pack named by `NEPTYPE_SHADOW_PACK_BYTES` /
     `NEPTYPE_SHADOW_PACK_ID`; and
   - logs pack row lookups (`intentional`/`typos`) and successful inventory queries
     (`spelled`/`spelling_starts`) when log env vars are set.
2. Running the **full production pack** through:
   - all 101,366 public verify cases,
   - all 1,435 issue/regression test pairs (both modes),
   - `cargo test --release --tests`
   produced the protected-key and required-spelling logs under `gboard/log*`.
3. The pack builder takes the full production pack and produces `core_guarded_exact2.pack`:
   - for every protected lookup key: copies the full row (all values, exact order) from
     both `typos` and `intentional`;
   - for all other keys: keeps only values in the core allowed set;
   - spelling pool: keeps allowed values **plus** all 268,240 required spellings;
   - `meta` and `english` sections are copied unchanged from the production pack;
   - non-protected typo rows are dropped; protected typo rows are preserved verbatim.
   The resulting pack has 357,618 rows / 383,784 pairs and 352,412 pool spellings.
4. Validation with the shadow engine (against the original full pack):
   - 101,366 public verify cases: **0 top-1 breaks, 0 top-5 drops, 0 exact first-suggestion
     differences**;
   - 1,435 issue pairs (both modes): **0 differences**;
   - Rust behavioural tests: **362/362 pass** (the only failing test is
     `dictionary::every_packed_row_matches_its_source`, a structural source-checksum test
     that a deliberately pruned pack cannot satisfy).

### Reproduce the pack bit-for-bit

From a checkout at this PR with the production pack generated at
`engine/data/neptype.pack` (287,286,998 bytes, as produced by
`python3 scripts/engine-data.py refresh`):

```sh
python3 docs/artifacts/transliteration-compression/build_guarded_core.py \
  --out /tmp/core_guarded_exact2.rebuilt.pack
sha256sum /tmp/core_guarded_exact2.rebuilt.pack
# expected: 8d8cbc2960699d79a23a9f9f3bf9490f60a56dc844d637cbdd7fd5d7351e5f53
```

The script was checked to reproduce the committed 11,001,534-byte pack exactly.

> **Source snapshot note:** `allowed_values.txt.gz` is the exact 155,311-value allowed set
> the tested pack was built with. A few words in `engine/data` changed around #470; using
> that snapshot keeps the committed artifact and its verification results reproducible.
> The core allowed set was computed from the pack's `meta` lexicon plus
> `trusted-words.tsv`, `english-nepali.tsv` and `common-spelling-preferences.json` as they
> existed during the experiment.

## Run the guarded core with the real Rust engine

This requires a temporary checkout/build; production files are not changed.

```sh
# In a temporary copy of this repository:
git apply /path/to/shadow-instrumentation.patch
# Build the experimental shared library with external pack/model loading:
CARGO_TARGET_DIR=/tmp/nep-exp-target cargo build --release \
  --manifest-path engine/Cargo.toml --features external-pack,external-model

# Prepare a data directory with the guarded pack and the production char model:
mkdir -p /tmp/nep-exp-data
cp docs/artifacts/transliteration-compression/core_guarded_exact2.pack \
   /tmp/nep-exp-data/neptype.pack
cp engine/data/translit.model /tmp/nep-exp-data/translit.model

# Run the public verify suite against the guarded pack:
export NEPTYPE_ENGINE_LIBRARY=/tmp/nep-exp-target/release/libneptype_engine.dylib
export NEPTYPE_DICTIONARY_DIR="$PWD/build/shared-engine/dictionaries"
export NEPTYPE_DATA_DIR=/tmp/nep-exp-data
export NEPTYPE_SHADOW_PACK_BYTES=11001534
export NEPTYPE_SHADOW_PACK_ID=50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7
python3 evaluation/verify/verify.py \
  --results /tmp/verify-core-guarded.json \
  --report /tmp/verify-core-guarded.md
```

Expected output: the same table as `verify-core_guarded_exact2.md` — 0 broken, 0 fell out
of top 5 for every set. `NEPTYPE_LOOKUP_LOG` / `NEPTYPE_POOL_LOG` are only needed when
re-deriving the protected-key/spelling lists; leave them unset for normal verification.

## New character generator model

`translit_ak_m1_2.model` is a 22,369,905-byte `NTXLIT1` model (order 4, min3=1, min4=2)
trained from the official Aksharantar Nepali train split (no evaluation/validation keys;
see report §5). It is included for inspection/reproduction of the candidate-coverage
experiments. It is **not** loaded by the production engine in this PR and the reranker
that would turn its candidate lists into top-1 choices is not implemented.

## HTML artifacts

- `report.html` — static evidence dashboard (architecture change, 287 MB breakdown,
  regression guard tables, char-model results, benchmark context, open questions).
- `comparison-snapshot.html` — static snapshot of the local comparison studio with
  precomputed examples from the original full engine vs the guarded core, plus per-word
  top-5 candidates from the new 22.4 MB and shipped 17.6 MB char models.

Both are self-contained static HTML; open them locally in a browser. They do not call an
engine or network when opened.

## Caveat

These are experimental artifacts for review. They are not a production pack format, not
signed/versioned for word updates, and not intended to be merged as-is. The guarded core
proves the regression mechanism on all available public checks and engine tests; private
`reviewed`/`variants`/`typos` sets still need to be run when available.
