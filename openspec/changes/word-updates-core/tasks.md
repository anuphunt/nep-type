# Tasks

## 1. One source for the word lists

- [x] 1.1 Add `engine/src/words.rs` with the `Words` value, built from the embedded lists,
  and make `Dictionaries::shared`, `non_nepali`, `stays_english`, `either_language` and
  `is_nepali_keep_word` read it. Two tests read the list constants directly and must keep working:
  `engine/tests/suite/mixed_english.rs` and the keep list test in `english.rs`. Every engine test
  and `scripts/verify-accuracy.sh` pass with no baseline change.
- [x] 1.2 Add the content checks and a unit test for each refusal: missing list, empty
  spellings, blank value, Roman key with other characters, too long, not NFC, plain list out of
  order, repeated entry. Test that the embedded lists pass and that an unknown field is ignored.
- [x] 1.3 Add `engine/data/word-update.json` with compatibility 1 and revision 0, and embed it.

## 2. Signature and revision rules

- [x] 2.1 Add `ed25519-dalek` and `unicode-normalization` for native targets only, with the licences
  of both and of what they bring in `RUST-LICENSES.txt`. Confirm the WebAssembly build includes neither.
- [x] 2.2 Add `engine/data/word-update-keys.txt` and the test key behind `checkout-pack`.
- [x] 2.3 Read and check a word file: size limit, first line, signature, compatibility, then
  content. Unit tests: valid, one byte changed in each part, cut short, empty, over 2 MB,
  backup key, wrong compatibility.
- [x] 2.4 Choose between saved and built-in words. Unit tests: higher, equal and lower
  revision, no file, unreadable file.
- [x] 2.5 Save through a temporary file and rename. Tests: older revision refused, folder that
  cannot be written, leftover temporary file from an interrupted save, two savers at once.

## 3. Engine interface

- [x] 3.1 Add the five functions to `ffi.rs` and `neptype_engine.h`, catching panics at the
  boundary, and raise the ABI number: in `ffi.rs`, the header comment, the check in
  `engine/tests/suite/learned_choices.rs` and every adapter that checks it (C++, JNI, Python).
  `shared/README.md` also states it (task 6.2).
- [x] 3.2 Add thin wrappers for Swift, JNI, C++ and Python. The C++ and Python constructors take
  an optional words folder and load it before `neptype_dictionary_id` and
  `neptype_engine_create`; Swift's `ready` loads it after the pack. Test that each of the three
  uses the saved words. Give `NepaliDigitsDefaults` the same folder, loaded after the pack and
  before its query, and pass it wherever Windows creates one. Test in `nepali_digits_test.cpp` that
  asking it first and then creating an `Engine` uses the saved words.
- [x] 3.3 Add an end-to-end engine test, in its own process, that saves and loads a file and
  gets the corrected word, and English autocorrect leaves a keep word added by the file alone. In
  further processes of their own: loading after `neptype_engine_create`, `neptype_dictionary_id`,
  a query, `neptype_words_revision`, `neptype_learned_pick` or
  `neptype_engine_continued_candidates` changes nothing; and with 42 in use, saving 43 leaves
  `revision` and the suggestions at 42, `wanted` returns 0 for 43 and a second `load` returns
  42.
- [x] 3.4 Test a learned word with loaded word updates, each in its own process: one that puts
  another spelling first (the learned word still leads and the typed Roman word is offered), one
  that removes the spelling and one that blocks the word (the engine's order applies). The same
  table with the built-in words puts the learned word first again.
- [x] 3.5 Test a normal release build through the Python adapter: a file signed with the test
  key is refused.
- [x] 3.6 Measure keyboard start with and without a saved file on a release build, and record
  the added time in the pull request.
- [x] 3.7 Make `restoreChoices` in `composer_update` keep saved choices that are no longer offered,
  also on a word with a capital inside that has become literal (design decision 12). Joined
  words such as `chhaina/bhanchu` are left as they are. Both
  `LocalExperience` files already send the field. Engine tests: with a loaded word update that removes
  the chosen spelling, the restored choice is kept and `choose` still refuses that spelling; with one
  that removes `chindina`, `chinDina` keeps its chosen चिन्दिनँ; `eSewa` keeps the word picked from My
  words after the entry is deleted; a URL, an email, a path, code, `@eSewa`, `#eSewa`, a position
  where no word starts, English mode and a value that is too long or has a control character are
  ignored. Test in `LocalExperienceTests.swift` that a draft with a choice the engine does not offer
  opens with it. The Android unit tests do not load the engine, so check the same draft there on an
  emulator.
- [x] 3.8 Test My words with loaded word updates, each in its own
  process: one that puts another word first, one that removes the saved word and one that lists it as
  not Nepali. The saved word comes first in the keyboard and the pad, in Nepali + EN and All Nepali,
  and the stored list is unchanged.

## 4. Publishing

- [x] 4.1 Add `scripts/word-update.py build`, which writes the content for a revision, with a
  test that the same lists give the same bytes.
- [x] 4.2 Add signing with Sparkle's tools under the `neptype-words` account. Confirm that the
  installed Sparkle version supports accounts in both tools. Test, with a stand-in signing
  tool, a missing key and a key that matches neither public key.
- [x] 4.3 Add `--words <folder>` and machine-readable results, with the sets that were skipped, to
  `evaluation/verify/verify.py` and `evaluation/english-autocorrect/verify.py`. With `--words`,
  every process, workers included, compares the revision in use with the one in the folder's
  file; if they differ, the run stops with an error and writes no results. Test that with a file
  the engine refuses, and with one worker on built-in words, which must not hang the run.
- [x] 4.4 Add the release list, the engine export with the private dictionary files, build and
  cache by commit, and the comparison rules. Test the comparison with recorded results: worse
  case, case the current baseline has equal or worse, correction that differs, reviewed
  difference, refused file, skipped set, a spelling no longer offered (listed, no failure), a
  removed keep word that lets autocorrect change a Nepali word, a good Nepali word added to the
  non-Nepali list, an entry of each plain list that differs from the current engine, and a
  non-Nepali word without a Roman spelling. Test that a private file with the wrong fingerprint is
  not used.
- [x] 4.5 Add `publish`, which runs all steps, refuses uncommitted or unchanged lists, warns about
  changes that need a release, keeps the newest ten files and leaves nothing behind after a
  failure. Test in a temporary repository: each refusal; unchanged lists published with the
  backup key and refused with the same key; no warning for a spelling-only fix, and a warning for
  a new everyday English word, a changed `trusted-words.tsv` and a changed pack `id`; and the
  removal of the eleventh file.
- [x] 4.6 Add `neptype-word-check` and `check`, and run `check` in CI with the release build:
  published files pass the engine's checks, `latest.json` names the newest file, and the
  built-in revision matches. Test an edited file, a file signed with the test key, a forgotten
  revision and a repository with nothing published yet.

## 5. Website and reports

- [x] 5.1 Copy `data/word-updates/` into the build and fail when `latest.json` names a missing
  file. Before the first publication there are no files and the build passes. Add a build test
  for each.
- [x] 5.2 Set the caching headers in `netlify.toml`, with a test for both kinds of file.
- [x] 5.3 Read `words` from the report link in `report-form.mjs` and send it, accept it in
  `report-server.mjs` and show it in `report-github.mjs`. Tests: valid number, missing, text,
  negative, too large, and a link whose number reaches the sent report.

## 6. Finish

- [ ] 6.1 Run the engine tests, `swift test`, `scripts/verify-accuracy.sh`, the website tests
  and `scripts/verify-local.sh`, and record the results in the pull request.
- [ ] 6.2 Ask the maintainer to approve, by name, the documentation this needs: publishing
  steps and key care in `shared/README.md`, the signing rule in `CLAUDE.md`, and
  `THIRD_PARTY_NOTICES.md` for `ed25519-dalek` and `unicode-normalization`.

## 7. Manual, by the maintainer

- [ ] 7.1 Create the main and backup keys, store the backup offline, remove it from the
  Keychain, and commit the two public keys.
- [ ] 7.2 Sign a file with each key and confirm that a normal release build accepts both.
- [ ] 7.3 Publish revision 1 as a trial and deploy the website. Confirm that both files are
  served from neptype.com with the right caching and that the word file is compressed.
