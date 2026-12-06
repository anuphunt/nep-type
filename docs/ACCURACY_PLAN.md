# NepType accuracy plan

Written 2026-12-05 for whoever picks this work up next. It is self-contained: read this
file, then start at "Work, in order".

## Goal

Make NepType's first suggestion right more often on text people really type, measured on
the real-sentence test set in `evaluation/realtext/`. The number to move is **first-choice
word accuracy, mixed mode: 70.3% today** (chat 90.7%, everyday 82.3%, formal 53.3%).

## Where things stand

- Branch: `engine/fallback-suggestions` (pushed). Main and the live site are unchanged.
- **The release is on hold.** Do not merge to main, deploy the website, or build and
  publish Mac or Windows installers until the owner says so. See "Release" at the end.
- What the branch changes compared with main:
  - `engine/src/fallback.rs` (new): reads a Roman word several ways and returns readings
    that exist in the dictionary's word list (`known`) or are plain readings (`raw`).
  - `engine/src/core.rs`, `base()`: a word with no dictionary entry still gets the old
    letter-by-letter spelling (`phonetic()`) first, then up to five fallback suggestions.
    A word with an entry gets up to three extra word-list alternatives after its entries.
  - `engine/src/dictionary.rs`: `spelled()` and `spelling_starts()` look up the word list.
  - First choices are identical to main on all 2,286 cases in
    `shared/fixtures/standalone-baseline.jsonl`; only suggestion lists are longer.
  - `evaluation/nepalipi/run.py`: scores NepType on Nepalipi's published benchmark words.
  - `evaluation/realtext/`: the real-sentence test set and its scorer.

## What we learned (do not relearn this the hard way)

1. **The dictionary's word list cannot be trusted as a list of correct words.** It has
   2.4 million spellings. It contains misspellings (शमाज, वयक्त, कर्तवय) and lacks very
   common words (समाज, विकास, शिक्षा, राष्ट्र, व्यक्त, निर्माण, सरकार). In a 76-word
   formal sample, the correct spelling was absent for 45 words.
2. **The Nepalipi benchmark flatters word-list approaches.** The word list contains 100%
   of that benchmark's answers. An earlier version of the fallback preferred word-list
   words and scored 73% first match there (from 52%), while getting worse on real text
   (43 of 90 words on a formal paragraph, against 47 before). Treat Nepalipi as a
   secondary check only. Never report it as proof of real accuracy.
3. **Letter rules alone cannot fix formal words.** `nirman` → निर्माण, `rashtra` → राष्ट्र,
   `aabhar` → आभार need knowledge of the real word (ण, ष, long आ).
4. **A competing project** (transliterationlm, shown in a public X post on 2026-12-04)
   got about 88 of 90 words right on the same paragraph, apparently with a small
   sentence-level model. A dictionary-only NepType can get close on everyday text but
   should not be expected to beat that on formal text.

## Rules for this work

- **The test sets stay authentic.** Never add sentences or answers from
  `evaluation/realtext/sentences.tsv` or from the Nepalipi data to the engine, the
  dictionary, the preferences file or any rule table. Never edit an answer to fit the
  engine. Do not tune rule costs against the real-sentence set; when a fix is aimed at
  misses seen there, first add a fresh batch of sentences that test the same thing, and
  report the old and new batches separately.
- **NepType works only with Nepali** (owner's rule, 2026-12-05). No Hindi words or
  sentences anywhere: not in word lists, suggestions, test sentences or answers,
  examples or articles. Every data source must be Nepali text, with Hindi and other
  Devanagari languages (Maithili, Bhojpuri, Marathi, Sanskrit passages) filtered out,
  and the filter described and counted. When a Roman input could be a Nepali or a Hindi
  word, the Nepali word wins; a Hindi-only word is never suggested. Words Nepali shares
  with Hindi (का, की, के, को, से, एक, लिए, the particle है) are Nepali.
- **Every change is judged by the real-sentence score**, with chat and everyday not
  allowed to drop. Report first choice, top five and whole-sentence counts per style.
- **Review first-choice changes.** After any engine change, regenerate the snapshot (see
  "How to run things") and read the list of cases whose `output` changed before accepting.
- **Commit on the branch only**, with honest messages. Ask the owner before any merge,
  deploy, release, or anything else that leaves this machine besides pushing the branch.
- **Leave unrelated untracked files alone** (`launch-video/`, `.claude/`,
  `evidence/platforms/`, the files ending in " 2").
- The app's promise is that it works offline and text stays on the device. No runtime
  call to a cloud service.

## How to run things

```bash
# Engine tests (from engine/)
cargo test --release --locked

# Rebuild the shared library the Python tools load, then cross-platform parity
bash scripts/build-shared-engine.sh
bash shared/tests/run.sh

# The number that matters
python3 evaluation/realtext/run.py --misses

# Secondary check; prints NepType beside published engines
python3 evaluation/nepalipi/run.py

# Website tests (include article examples that must match the engine)
npm --prefix landing-page test
```

Other checks CI runs, worth running before pushing: `shared/tests/abi_smoke.py`,
`shared/tests/product_experience.py`, `portable-core/tests/conformance.py`,
`portable-core/tests/safety_corpus.py`, `shared/tests/native_release_dictionary.py`,
`shared/tests/windows_pad_regression.py` (see `.github/workflows/` for arguments and
environment variables), and `swift test --disable-sandbox`.

Notes:

- `engine/data/neptype.pack` is not in Git; `scripts/fetch-runtime-dictionary.py`
  fetches it. The pack has a pinned ID
  (`77fb2c90cd99ef6687f508c965af49d794a2dfe415281249f3bbf58e7aec32d7`) that tests check,
  so prefer adding new data as a separate small versioned file (the way
  `engine/data/common-spelling-preferences.json` works) over rebuilding the pack.
- To regenerate `shared/fixtures/standalone-baseline.jsonl`, add a temporary test in
  `engine/tests/` that runs `neptype_engine::dispatch(&case["request"])` for each line,
  writes the result back as `expected` (for `session` cases keep only `trace`, as
  `engine/tests/parity.rs` does), then delete the temporary test. Compare `output` fields
  with `git show main:shared/fixtures/standalone-baseline.jsonl`.
- To compare with the live engine, add a detached worktree of `main`, symlink
  `engine/data/neptype.pack` into it, build with a separate `CARGO_TARGET_DIR`, and pass
  the library through `NEPTYPE_ENGINE_LIBRARY`.
- Python binding: `shared/python/neptype_engine.py` (`Engine().candidates(roman, mode)`,
  `Engine().document(text, mode)["output"]`; mode 0 is mixed, 2 is All Nepali).

## Work, in order

### 0. Owner checks the test set (owner, about 15 minutes)

The 116 sentences and their answers were written with an LLM. The owner reads Nepali and
should skim `evaluation/realtext/sentences.tsv`, fix wrong Nepali, and fix Roman spellings
people would not type. Adding real lines from the owner's own chats is welcome. Later
numbers depend on this file being right; record any corrections in a commit of their own.

### 1. Context fix for `ma` and `pani` (about a day)

- **Problem:** `ma` always becomes म; after a noun it should be मा (about 25 misses in the
  test set). `pani` becomes पनि when पानी (water) is meant (6 misses).
- **Before changing code:** add at least 30 new sentences to the test set that exercise
  these words both ways, including traps such as "timi ra ma" (म), "ma pani aauchu"
  (पनि), "ma ghar ma chu" (first म, second मा), and पानी near पर्यो, खाने, चिसो, तातो.
- **Where:** `context()` in `engine/src/core.rs`, which already picks a preferred spelling
  per token using neighbouring words. `ma` → म currently comes from the compatibility
  layer in `engine/data/common-spelling-preferences.json`.
- **Rule of thumb:** म at the start of a sentence or clause and before a verb phrase
  about the speaker; मा after a noun or pronoun-possessive phrase. Keep the other
  spelling as the second suggestion.
- **Also consider:** joining को, ले, लाई, बाट, हरू to the word before is standard Nepali
  spelling. Do not change spacing in this step; note what it would take.
- **Done when:** `ma` and `pani` are right in at least 90% of their occurrences across old
  and new sentences, chat and everyday first-choice scores do not drop, article tests in
  `landing-page/tests/` still pass (some article examples state `ma` → म; update an
  article only if its claim is now wrong, and say so).

### 2. Trusted word list with frequencies (a few days; the biggest gain)

- **Problem:** the engine has no reliable knowledge of which Nepali words are real and
  common. This is what holds formal text at 53%.
- **Step 2a, choose the source (bring the owner a short comparison before building):**
  candidates are a Nepali Wikipedia dump and a Nepali news corpus. For each, record the
  licence, whether commercial redistribution of a derived word-frequency list is allowed,
  size, and spelling quality on a sample of 200 words. The project's existing sources are
  noted in `data/sources/`; the Aksharantar notice there says its redistribution rights
  are unresolved, so do not lean on it further. Never build this list from either test set.
- **Step 2b, build it:** a script under `scripts/` that produces a sorted list of about
  100,000–200,000 words with counts, filtered to Devanagari, with a recorded source
  revision and hash. Keep the shipped file small (aim for a few megabytes; it is embedded
  in every app and in the website's WebAssembly).
- **Step 2c, use it in the engine:**
  - In `fallback::suggestions`, rank readings by frequency in the trusted list. A reading
    that is a trusted word may go ahead of the letter-by-letter spelling; a word found
    only in the old 2.4 million list may not.
  - In `base()`, when a dictionary entry competes with a trusted word that is an ordinary
    reading of the same letters (शमाज against समाज), put the trusted word first. Reviewed
    entries and `common-spelling-preferences.json` still win over everything.
  - The fallback's reading costs were set partly by hand and partly against Nepalipi dev
    words. Revisit them only with evidence from the trusted list, not from the test sets.
- **Done when:** formal first choice improves clearly (aim: from 53% to 70% or better;
  this is an aim, not a measured promise), chat and everyday do not drop, the snapshot's
  changed outputs have been read and look right, and app and WebAssembly size growth is
  reported.

### 3. Audit first choices for the most-typed words (one or two days)

- **Problem:** for common Roman words the dictionary's first entry is sometimes a
  misspelling, and users see that on every use.
- **How:** take the few thousand most frequent trusted words, generate the Roman forms
  people type for them, and check the engine's first suggestion for each. An LLM may flag
  suspects and propose corrections; the owner confirms a sample (see step 4 for how to
  trust the LLM). Confirmed corrections go into
  `engine/data/common-spelling-preferences.json`, which already holds 1,098 such entries.
- **Done when:** first-choice accuracy on the audited words is reported before and after,
  and the real-sentence score does not drop.

### 4. Strengthen the test set (ongoing, half a day to start)

- Add a mixed Nepali-and-English set (the current one has no English words) with its own
  answers for mixed mode and All Nepali mode.
- Add real typed lines from the owner and, if possible, a few other people, since the
  current Roman side reflects one author's guess at typing habits.
- **Using an LLM as a judge (G-Eval style):** useful for writing the answer key, for
  deciding whether a mismatch is an accepted variant (हरु/हरू, संकट/सङ्कट) and for the
  audit in step 3. Ask for a yes/no verdict per word, not a 1–5 score. Before relying on
  it, compare its verdicts with the owner's on about 200 words. The day-to-day score
  stays plain word matching against the answer key, so it is the same on every run.
  This needs an API key and sends sample sentences (never user text) to that service;
  get the owner's agreement first.

### 5. Decide on a small built-in model (decision, after 1–3 are measured)

- **When it is justified:** if formal text and names are still clearly behind after the
  word list, a small sentence-level model is the way to close the gap.
- **What to find out first, offline, without shipping anything:** accuracy on the
  real-sentence set, model size, speed per word on a phone, and memory use inside an iOS
  keyboard extension, which has a tight limit.
- **Shape:** reviewed dictionary entries and the user's saved spellings keep deciding
  common words; the model handles what the dictionary does not know. The trusted word
  list and the test sets from steps 2 and 4 are its training check and its exam.
- Bring the owner the measurements and a recommendation; do not start building it
  without a decision.

## Release (only when the owner lifts the hold)

- A sensible bar: the context fix is in, the real-sentence score is up with no style
  down, and all checks under "How to run things" pass.
- Website: Netlify builds from `main` (`netlify.toml`), so deploying means merging to
  main. Open a pull request so the "Shared Rust engine" and "Windows installer" workflows
  run on it first.
- Mac: follow `docs/MAC_RELEASE.md`. Next version is 0.1.7, build 8 (set in
  `scripts/package-mac.sh`). Signing identity and notary profile exist on the owner's
  machine. Then update `landing-page/mac-release.json`.
- Windows: follow `docs/WINDOWS_RELEASE.md`. Important: the installer now on main is the
  machine-wide system keyboard (0.1.4-preview.1), which has never been published; the
  public download is the pad-only 0.1.3-preview.1, and `landing-page/windows-release.mjs`
  only accepts `systemKeyboard: false`. Publishing would be the first release of that
  keyboard, so the owner must decide that separately.
- iOS and Android apps also embed the engine and need their own builds to pick it up.
