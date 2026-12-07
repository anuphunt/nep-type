# Accuracy check

`verify.py` runs every word and sentence we have through the shared engine and compares the result
with a stored baseline. It fails when a change breaks a word that worked before, and lists every
word a change fixes, so accuracy can only go up on purpose.

```sh
bash scripts/verify-accuracy.sh            # build the engine, then check (about 2-3 minutes)
python3 evaluation/verify/verify.py        # check without rebuilding
python3 evaluation/verify/verify.py --quick   # one case in ten, while iterating
python3 evaluation/verify/verify.py --update  # accept the current results as the new baseline
```

## What counts as broken

Each case is stored as one code: `1` right as the first choice, `2`–`5` right but lower in the top
five (`t` for sentence words), `0` not in the top five. The check fails when:

- a case that was `1` is no longer `1`, or
- a case that was in the top five drops out of it.

Fixes, and moves inside the top five, never fail the check.

When a change is meant to trade a few words for many more, read the **Broken** list, then run
`--update` and commit the new `baseline/` and `CHANGES.md` with the engine change. The pull request
diff then shows exactly which words changed, line by line.

## The sets

Words are checked in mixed mode (the app default) and in All Nepali mode where the set has an All
Nepali answer. Sentences are converted whole, so neighbouring words count, and every word is scored.

| Set | Cases per mode | Source | Where it runs |
|---|---:|---|---|
| `realtext` | 1,963 words in 389 sentences | `evaluation/realtext` | everywhere |
| `nepalipi-sentences` | 2,574 words in 120 sentences | Nepalipi benchmark v1.1.0 (MIT), copied in `data/` | everywhere |
| `nepalipi-words` | 4,092 | Nepalipi benchmark v1.1.0 | everywhere |
| `english-kept` | 40,196 (mixed only) | common English words should stay in Roman letters | everywhere |
| `english-in-nepali` | 41,996 (All Nepali only) | English words in Nepali letters, `engine/data/english-nepali.tsv` | everywhere |
| `reviewed` | 61,964 | reviewed Roman to Nepali pairs | this machine only |
| `variants` | 224,036 | every spelling variant of the 109,000 most used Nepali words | this machine only |
| `typos` | 503,829 | typing slips of those words, with the word that was meant | this machine only |

That is about 1.68 million checks with all sets, or about 100,000 in CI.

The last three come from the private dictionary exports in `data/compiled/`, which are not in git.
Their baseline would contain those Roman spellings, so it is kept in the git-ignored
`private-baseline/` folder, and the committed `CHANGES.md` lists words from the public sets only.
CI and any checkout without the exports skip them.

## Reading the numbers

The scores tell you whether something changed, not how good the engine is for users.

- `reviewed`, `variants` and `typos` are the engine's own data. They should be near 100% (typos:
  the meant word in the top five), and they catch a change that breaks what the dictionary already
  knows. They say nothing about words outside it.
- `realtext` is the closest to real typing. It was written for NepType and has not been
  speaker-reviewed.
- The Nepalipi sets have already been used to check engine changes and come from the same public
  data as part of the engine's old word list. Never tune against them; use them as a regression check.

The sentence keys include a line number (`sentences.tsv:12#3`), so editing a test file shows those
lines as new cases rather than as changes.
