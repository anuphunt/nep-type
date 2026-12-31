# Design

## Context

`engine/src/dictionary.rs` builds one `Dictionaries` value on first use and keeps it in a
`OnceLock`. It reads the 287 MB pack, then puts the entries of
`common-spelling-preferences.json` on top. Four smaller lists are embedded beside it. These
are the files word fixes touch:

| File in `engine/data/` | Used for |
| --- | --- |
| `common-spelling-preferences.json` (`spellings`, `forms`) | First spellings; `spellings` also feed completions |
| `english-everyday-words.txt` | English words kept in Nepali + EN |
| `english-or-nepali-words.txt` | Words the sentence decides |
| `non-nepali-words.txt` | Words never suggested |
| `nepali-keep-words.txt` | Nepali words English autocorrect leaves alone |

`english-suggestions.tsv` is built from `english-everyday-words.txt` and is not in the file.
A new everyday word is therefore kept in Nepali + EN, but English mode suggests it only after
a release.

Thirteen caches in `core.rs`, `fallback.rs`, `signals.rs` and `english.rs` keep results worked
out from these lists for as long as the engine library is loaded.

Limits that shape the design:

- The Android keyboard has a test that forbids network code, and the Windows installer check
  forbids network libraries in the keyboard. The iPhone keyboard has no network without Full
  Access. Fetching therefore belongs to the app.
- Mac and Windows feeds are already plain files on neptype.com. Production deploys are
  started by hand with a build hook.
- Sparkle's `generate_keys` and `sign_update` already sign releases with Ed25519 from the
  Keychain.

## Goals / Non-Goals

**Goals:** word-only fixes reach people without a release; one implementation of the
trust and revision rules; a failure always ends in built-in words; platforms write as little
as possible.

**Non-Goals:** downloading the pack, model or code; changing words in a running keyboard;
partial updates; per-person or staged delivery; updating the website's typing pad.

## Decisions

### 1. Replace the small lists as a whole

The file carries the complete lists. Partial updates would save little at about 27 KB on the
wire and would add ordering and missing-step problems. Replacing also allows removals.
Downloading a new pack was rejected: it is about 2,000 times larger and has not changed
since November.

Three other small lists, `voice-loanwords.tsv`, `nepali-number-words.tsv` and `emoji-words.tsv`, are
not in the file, so a fix to a dictated word still needs a release. They stay out for now
(decision 13).

### 2. One plain text file with the signature on its first line

```text
NEPTYPE-WORDS <base64 signature, 88 characters>\n
{"compatibility":1,"revision":42,"published":"2027-01-10","license":"MIT",
 "spellings":{},"forms":{},"english_everyday":[],"english_or_nepali":[],
 "non_nepali":[],"nepali_keep":[]}
```

The signature covers every byte after the first line break. The JSON is written on one line
with sorted keys, so the same lists give the same bytes.

- One file, not a file and a separate signature, so the two can never be saved out of step.
- Compatibility and revision are inside the signed part, so neither can be changed.
- It is not gzipped by us. The web server compresses it and the platforms' HTTP clients
  unpack it, so the engine never unpacks untrusted data and needs no gzip dependency.

`latest.json` is `{"revision":42}` and is not signed. Someone who changes it can cause a
failed download or hide an update, which blocking the connection would do as well. The app
builds the file address from the number and never follows an address from the server.

### 3. The engine owns every rule; platforms own fetching

New functions in `neptype_engine.h`, in native builds only:

| Function | Result |
| --- | --- |
| `uint32_t neptype_words_compatibility(void)` | Number for the folder, `v1` |
| `int64_t neptype_words_wanted(const char *folder, const char *latest, size_t length)` | Revision to download, 0 for none, -1 if `latest.json` cannot be read |
| `int32_t neptype_words_save(const char *folder, const uint8_t *data, size_t length)` | 0 saved, 1 refused, 2 not newer, 3 could not be written |
| `int64_t neptype_words_load(const char *folder)` | Revision in use, after choosing between the saved and built-in words |
| `int64_t neptype_words_revision(void)` | Revision in use |

A platform calls `neptype_words_load` once, after the pack is loaded and before
`neptype_engine_create`, `neptype_dictionary_id` or any query. All of these read the lists and
so settle on the built-in words when nothing was loaded; `neptype_words_revision` does the
same. So do calls that need no engine handle or look unrelated: `neptype_learned_pick`, which works
out the engine's own first word, `neptype_engine_continued_candidates`, `neptype_composer_query`,
and `neptype_engine_full_stop` for some words with capitals inside. A later `load` changes
nothing and returns the revision in use, which is how a caller sees that it was too late. The
adapters make the order hard to get wrong: the C++ and Python constructors take the words
folder and load it before they create the engine, and Swift's `ready` loads it after the pack,
from a folder set before the first engine call.

C++ has a second loader. `NepaliDigitsDefaults` (`platforms/windows/include/nepali_digits.h`) opens
the same library and sends a query without an `Engine`. The Windows typing pad runs it on its own
thread when a menu opens before the pad's engine is ready, which would settle the pad on the
built-in words. It therefore takes the words folder too, and loads it after the pack and before its
query.

`wanted` and `save` do not touch the words in use, so the app can call them at any time.
Every function catches a Rust panic at the boundary and returns its failure value; `load` then
falls back to the built-in words.

The saved file is `words.txt` in a folder the platform chooses. `save` checks the file,
writes a temporary file beside it with a name unique to the process, flushes it, checks the
saved revision again and renames. It makes the folder if it is missing, and removes temporary
files of its own that are over an hour old, which an interrupted save leaves. `load` never writes, because some keyboards can only read
the folder.

The engine ABI number goes up by one from whatever `main` has, which was 5 on 2026-12-30.

### 4. Words are fixed while the engine stays loaded

Reloading would mean clearing thirteen caches and replacing a value handed out as
`&'static`, all while people type. New words apply when the engine library is next loaded. Except
on Windows that means when the process next starts, which is not the same as closing and opening
the keyboard:

- **Android:** the app and the keyboard share one process, which can live for days.
- **iPhone:** the keyboard is its own process. How often iOS ends it has not been measured.
- **Mac:** the input method can stay open for days.
- **Windows:** the keyboard frees the engine DLL when the person switches to another keyboard
  (`Deactivate` in `live_service.cpp`). If nothing else in that app holds the DLL, switching back
  loads it afresh and chooses the words again. Otherwise the app keeps its words until it is
  reopened. `word-updates-windows` tests switching away and back.
- **Linux:** the Python IBus program can stay open until logout, but the engine runs in a separate
  process, `neptype-conformance`, which ends on every focus change, reset or disable. It uses the Rust
  library directly, so `word-updates-linux` must load the words there.

Each platform change must say when its engine is loaded again and so when new words apply. This
change adds no restart.

### 5. One source for the lists inside the engine

`words.rs` holds a `Words` value in a `OnceLock`: the loaded file, or the embedded lists
parsed into the same shape. `Dictionaries::shared`, `non_nepali`, `stays_english`,
`either_language` and `is_nepali_keep_word` read it. Only one copy is parsed, so the iPhone
keyboard does not hold both.

The content checks refuse, never repair: every list present, Roman keys lower-case a to z
and at most 64 letters, 1 to 16 spellings for each, every value NFC, not blank, without control
characters and at most 64 characters. A revision is from 1 to 999999999. The NFC check uses
`unicode-normalization`, for native targets only like the signature library. The four plain lists must be sorted by UTF-8 bytes with no entry twice, because
the engine finds words in them by binary search. Values need not be Devanagari: `veg` and
`korea` are kept in Roman letters on purpose. The build of the built-in lists runs the same
checks in a test.

### 6. Built-in revision

`engine/data/word-update.json` holds `{"compatibility":1,"revision":42}` and is embedded.
Publishing raises it in the same pull request as the signed file. A build made from `main`
between two publications can hold fixes newer than its number says. That is safe: an equal
revision never replaces the built-in words, and the next revision contains those fixes too.
Word updates must therefore be made from `main`.

Before the first publication the revision is 0. Publishing also writes the commit it was made from
as `commit`, which the engine ignores and the next publication compares with for its warnings.

Only compatibility 1 exists, and publishing and the CI check cover only the current engine's
number. Whether 1 still gets new revisions once 2 exists is an open question below. The change
that introduces 2 must also say how the built-in revision is checked before the first file for 2.

### 7. Two keys, separate from the app update key

`generate_keys --account neptype-words` creates the main key. The backup is made under its
own account, exported to offline storage outside the repository, and removed from the
Keychain. Both public keys go in `engine/data/word-update-keys.txt`, main first.

- **Main key lost:** sign with the backup; installed apps accept it.
- **Main key stolen:** the thief also needs a way to serve the file. Secure the website, then
  release apps with that key removed. Installed apps trust it until they update. The change that
  removes the key first publishes a revision signed with the backup and takes down the files
  signed with the old key, which the CI check would refuse.

`publish` signs with the main key unless `--account` names the backup's account, after
the backup was imported into the Keychain for that purpose. It normally refuses unchanged
lists, but allows them when the newest published file was signed with a different key from the
one it is using, so the backup can take over without a word fix. The new file still gets a new
revision and every check.

`ed25519-dalek` with `verify_strict` does the check. It is maintained, widely used and works
with the `sha2` version the engine has. Writing our own was rejected. An empty key file means
every file is refused.

Tests need a private key, so a fixed test key is accepted only with the existing
`checkout-pack` feature, which shipped builds leave off. Tests on a normal release build prove
that the library and the CI check (decision 9) refuse it.

### 8. Testing older releases

`engine/data/word-update-releases.json` lists each release that reads word updates: name,
commit and compatibility. The release steps of each platform add their entry. Releases with
the same engine files are tested once.

`scripts/word-update.py publish` then does this:

1. Build the content, sign it and write it to a temporary folder.
2. For each listed release with the current compatibility number, export its commit with
   `git archive`, reuse the pack when the fingerprint is the same, build its engine and keep
   the library in a cache by commit. The cache is in the user's cache folder, outside the
   repository, so cloud-synced folders do not fill up. The export lacks the private
   dictionary files in `data/compiled/`, without which `verify.py` skips three sets. Link
   them in after checking them against the release's `manifest.json`, and keep a copy in the
   cache by fingerprint for when they change.
3. Run that release's `verify.py`, and the current English autocorrect check with that release's
   library, without the word file (kept in the cache) and with it. The file goes in through
   `neptype_words_save` and `neptype_words_load`, exactly as an app would do it.
4. Compare the two runs. This needs no old private baseline, and the release's own baseline is
   not used. A case that got worse fails unless the current baseline has an equal or worse
   result; for autocorrect there is no such exception, because the current cases are used. The
   command lists the sets that ran, and any skipped set fails. The current engine is compared
   with its own baseline, private sets included.
5. Compare every entry added, changed or removed since the last publication with the current
   engine, as in the table below. Reviewed exceptions are in
   `engine/data/word-update-differences.tsv`. For the same entries, also ask each release with the
   newest published file, and list the spellings it offered then and no longer offers. This list
   does not fail the command. It shows whose learned words would stop coming first (decision
   12). A release made after that file has it built in and refuses to save it, so it is asked as it
   is. The first publication has nothing to compare here, as no released app reads word
   updates yet.
6. Move the files into `data/word-updates/v1/` and raise the built-in revision only if all
   releases passed. Otherwise delete the signed file.

| List | What must match the current engine |
| --- | --- |
| `spellings`, `forms` | First suggestion for the Roman word in both Nepali modes |
| `english_everyday`, `english_or_nepali` | The same, and the word written inside one fixed English and one fixed Nepali sentence in Nepali + EN |
| `nepali_keep` | The automatic correction of the word, or none, in English and in Nepali + EN |
| `non_nepali` | First suggestion for its Roman spellings in both Nepali modes, and whether the word is offered at all |

Words in `non_nepali` are Devanagari, and the dictionary has no Roman spelling for most of them.
A committed file, `engine/data/word-update-roman.tsv`, gives at least one for each word added or
removed; without it the command stops.

The command also warns, without failing, when `english_everyday` or any file in `engine/data/`
outside the lists changed since the last publication, because those effects need a release. It
ignores the `word-update*` files, which hold no words the engine uses, and `manifest.json` when
only its digest of `common-spelling-preferences.json` changed, as every spelling fix does that.
A changed pack `id` still warns.

Testing the real signed file with the real library was chosen over an unsigned test mode,
which would add a way around the signature check. Builds run one after another; the
accuracy check already uses several processes.

### 9. Where the files live

The files are committed in `data/word-updates/v1/`, so CI tests the bytes that will be
served. CI cannot use `neptype_words_save`, which refuses the newest file once its revision is
built in. A small program that is not shipped, `engine/src/bin/neptype-word-check.rs`, runs the
engine's signature, compatibility and content checks on the files it is given. It comes from
the plain `cargo build --release` that CI already does for the shipped library, so it accepts
only the keys in `word-update-keys.txt`. A Rust test or example would turn on `checkout-pack`
and accept the test key too.

`build.mjs` copies the files to `updates/words/v1/`. A separate host was considered, so a fix
would not publish other website changes waiting on `main`. It would add another service to look
after.

The newest ten files are kept, about 1.5 MB. Deploys are started by hand, so one deploy can
carry several revisions, and the file that was live before it must still be there for an app
that is between its two requests.

If the shared deploy becomes a problem, Netlify can forward the same address elsewhere
without an app update; the forwarding must be a rewrite, because apps refuse redirects to
another host.

### 10. What platforms must do

Each platform change says when saved words start to apply (decision 4). The folder it chooses
must be readable whenever the keyboard can start. The Android keyboard starts before the first
unlock, so there it must be device-protected storage. In the normal files folder the keyboard
would settle on built-in words at boot and keep them after the unlock. `word-updates-android`
tests this on a device.

Each platform change also chooses the scheduler and the HTTP client, sets the
`User-Agent` to `NepType` (Android's default names the phone model), sets `Accept-Language` to `*`
where the system would send the person's languages (iPhone and Mac), turns off cookies, and corrects the privacy text and store answers it makes untrue. The order is Android first, to
prove the whole path, then iPhone, then the desktops.

### 11. No setting to turn word updates off

Decided by the maintainer on 2026-12-30. Word updates are always on, like the existing app
update check: the download is small and the request identifies no one. An off switch would
leave some people with known mistakes until their next app update. Platform changes add no
such setting, and their privacy text says that the check happens.

### 12. My words, learned words and saved drafts

**My words** is the list a person fills in by hand (change `my-words`, issue 315, merged on
2026-12-30 for iPhone and Android). Decided by the maintainer on 2026-12-30: a word update never clears those words. The list
is stored apart from the word lists, and the engine puts a saved word in place after it has made and
filtered its own suggestions, so an update that drops the word or adds it to `non_nepali` should not
remove it. That comes from reading the code, so task 3.8 tests it. A saved word with a Nepali ending
can still move between first and second place, because `my-words` compares it with the engine's own
first word.

**Learned words** apply to new typing and work as `learned-word-choices` already says: a learned word
is moved to the front only where the engine offers it. If an update removes that spelling or adds
the word to `non_nepali`, the engine's own order applies. The stored table does not change, so the
word leads again if it comes back. This needs no engine code. Someone who always wants a word can add
it to My words.

**Saved drafts** hold text already written, so a chosen spelling must not disappear from them. The
Android and Swift pads save the Roman text and the chosen spellings by position. To open a draft,
both `LocalExperience` files send them in the `restoreChoices` field, which `composer_update` in
`lib.rs` reads. It drops a saved choice in two cases that a word update can cause:

- **The spelling is no longer offered.** `choose_at` in `core.rs` ignores a value that neither
  `candidates` nor My words has. An update that removes `haina` → `होइन` would turn a chosen `होइन`
  into `हैन`.
- **The word has become literal.** Whether a word with a capital inside, such as `chinDina`, is
  converted or stays as typed depends on the word lists. An update that removes `chindina` →
  `चिन्दिनँ` makes it literal, and `restoreChoices` skips literal words. Deleting the My words entry for
  a name such as `eSewa` does the same today.

`restoreChoices` will keep the saved choice in both cases:

- It does not ask `candidates` or My words.
- It also accepts a literal word that `takes_saved` allows: letters only, with a capital inside, and
  not after `@` or `#`. Once the choice is stored, `open_names` keeps the word open for editing.
- It still ignores a position where no word starts, every other literal word (URL, email, path,
  code) and everything in English mode. A value must be at most 1,024 bytes without control characters.
- Each choice stays an undo step, as today. Later edits keep or drop it by the existing rules.
- `choose` keeps its check, so typing and tapping cannot insert other text.
- Joined words such as `chhaina/bhanchu` are not solved by this. The engine converts them only while the
  lists make it sure of every part. If an update makes it unsure of `bhanchu`, for example by removing it, the
  whole pair becomes literal and a choice for `chhaina` is lost. Accepted by the maintainer on
  2026-12-30: it should be rare, the Roman text stays, and the person can write the pair with a space and
  pick again if the spelling is still offered. Keeping it would mean splitting such pairs in `context`,
  `words` and `retain_choices`, with tests for paths that must stay as typed.
- Only the engine changes. The Swift and Kotlin code, the header and the JNI code stay as they are for
  this.

The engine can no longer notice a choice that does not belong to its word. That is acceptable: the
app writes the text and choices together in one file and replaces it in one step.

A word picked from My words is a choice too, so it stays in a saved draft after its entry is deleted, as
it already does while the pad is open. The `my-words` rule that a reopened draft is converted with the
list as it is then covers the words nobody picked.

Words nobody chose may be converted with the new words (decided by the maintainer on 2026-12-30). The
Roman text stays the same, and app updates already do this. Saving every converted word would change
the draft format and keep known mistakes.

The Windows pad saves only the text and mode, and the Linux pad saves no draft, so neither has saved
choices to lose.

### 13. The newer small lists stay out for now

Decided by the maintainer on 2026-12-30. `voice-loanwords.tsv`, `nepali-number-words.tsv` and
`emoji-words.tsv` are not in a word update, so fixes to dictated words and emoji names wait for a
release. They would need more checks on every release, and the emoji list also a licence in the file.
A file replaces its lists as a whole and a missing list is refused, so adding one later needs a
format decision.

## Risks / Trade-offs

- [A bad correction is signed and spreads in a day] → The checks run on every supported
  release, and a higher revision replaces it. Signing cannot catch a wrong word.
- [A signed file makes an engine crash at every start] → The content checks refuse odd data,
  panics are caught at the boundary while loading, and every supported release runs the full
  accuracy set with the file before it is published.
- [Testing takes longer with each release] → Libraries are cached and identical engines are
  tested once. If it becomes too slow, a new compatibility number could end the testing of
  old releases, depending on the open question below.
- [neptype.com sees the device's IP address] → Unavoidable for a download. Nothing else is
  sent, and the privacy text must say so.
- [A fix also needs code or other engine data] → It waits for a release as today. 21 of the 35
  past commits did. `publish` warns about such changes.
- [Mac releases are signed on one computer, and so are word updates] → The offline backup key.

## Migration Plan

1. Merge this change with revision 0. Nothing downloads, so no app behaves differently.
2. The maintainer creates the keys and commits the public ones. No app may ship with word
   updates before this.
3. Publish revision 1 as a trial and check it with the current engine.
4. Ship `word-updates-android`, publish a real fix, and see it arrive. Then continue with the
   other platforms.

To undo: publish a higher revision with the earlier lists. To stop the feature, leave
`latest.json` as it is; apps keep the words they have.

## Open Questions

- Once a new compatibility number exists, should apps still on the older number keep getting new
  word updates? This change neither promises nor rules it out. It needs deciding only when
  compatibility 2 is planned.
  - Yes, for as long as their releases pass the checks. People who do not update still get word
    fixes, but every fix must be built and tested for both numbers.
  - Yes, for a fixed time after the new number ships, then they keep the words they have.
  - No. They keep the words they have until they update the app. This is the least work.

  Recommendation: a fixed time, so most people have updated before the fixes stop.
