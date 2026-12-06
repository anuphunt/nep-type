# NepType on Nepalipi transliteration benchmark v1.1.0

Run date: 2026-12-06. Benchmark: [Nepalipi/transliteration-benchmark](https://github.com/Nepalipi/transliteration-benchmark) tag `v1.1.0` (commit `bdaf9dba`), scored with its own `score.mjs` and `score-sentences.mjs` (Node 20.20.1; its five tests pass on it).

Tool: NepType 0.1.7 (Mac; Windows 0.1.4-preview.1 ships the same dictionary), shared engine with dictionary `77fb2c90cd99ef6687f508c965af49d794a2dfe415281249f3bbf58e7aec32d7`. A fresh engine was used: no personal preferences or learning. Two settings, each scored separately:

- `all-nepali`: All Nepali mode, which always writes Nepali.
- `mixed`: mixed mode, the app default, which may keep an English word in Roman letters.

## Files

| File | What it is |
|---|---|
| `adapter.py` | Produces every prediction file from the engine |
| `predictions-<mode>.json`, `report-<mode>.json` | Word benchmark (4,092 cases): top five ranked suggestions, and the scorer's report |
| `sentence-predictions-<mode>.json`, `sentence-report-<mode>.json` | Long sentences, editor mode: each sentence converted by the engine's document function with default choices accepted (the engine, not captured from the app's UI) |
| `token-predictions-<mode>.json`, `composition-report-<mode>.json` | Long sentences, word-composition mode: ranked suggestions for all 1,252 tokens |
| `errors.log` | Failures (none) |

## Reproduce

```sh
scripts/build-shared-engine.sh
git clone --branch v1.1.0 https://github.com/Nepalipi/transliteration-benchmark.git /tmp/tb
python3 -I evaluation/nepalipi/benchmark-v1.1.0/adapter.py "$PWD" /tmp/tb /tmp/out
cd /tmp/tb
node score.mjs /tmp/out/predictions-all-nepali.json --tool "NepType (all-nepali mode)" --tool-version 0.1.7
node score-sentences.mjs /tmp/out/sentence-predictions-all-nepali.json --mode editor
node score-sentences.mjs /tmp/out/token-predictions-all-nepali.json --mode word-composition
```

## Tuning disclosure

Engine changes in November and December 2026 were checked against these benchmark sets, including a goal to pass 60% first choice on `balanced-2000`. No benchmark inputs or references were added to the engine's data, but these results are a regression check, not a blind test.
