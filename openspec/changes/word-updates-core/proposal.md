# Proposal

## Why

When someone reports a wrong word, the fix waits for the next app release on every
platform, even when it is one line of data. Of the 35 commits so far that changed
`engine/data/common-spelling-preferences.json`, 14 changed no engine code and no engine data
outside the small word lists. Those fixes could reach people within days if the apps could
fetch those lists between releases.

The 287 MB dictionary pack does not need to move. It stays inside the apps, and typing
stays offline.

## What Changes

- Define a **word update**: one signed text file holding the small reviewed word lists the
  engine already applies on top of the pack (about 146 KB, roughly 27 KB when the web
  server compresses it). It replaces those lists as a whole. The pack, the
  transliteration model and engine code are never downloaded.
- Give word updates a revision number and an engine compatibility number. Every app has
  the newest published revision built in, and uses a downloaded one only when it is newer,
  signed by NepType and made for that engine. Otherwise it uses its built-in words.
- Add functions to the shared engine that decide whether a download is needed, check and
  save it, load it, and report the revision in use. Platforms only fetch and schedule.
- Fix the rules all platforms share: one check a day, made by the app or its updater and
  never by the keyboard, with nothing in the request that identifies the person.
- Add a publishing command that builds the file, signs it with a new key kept in the
  maintainer's Keychain, and refuses to publish if any supported app release gets worse.
- Serve the files as plain files at `https://neptype.com/updates/words/v1/`.
- Keep the spellings a person chose in a saved typing pad draft on Android, iPhone and Mac, even
  when a word update no longer offers them.
- Accept the word update revision in word reports, so a report that is already fixed can be
  recognised.

Apps already released are not affected: they never look for these files.

Not in this change: fetching, scheduling, storage folders and screens on each platform.
Those are the later changes `word-updates-android`, `word-updates-ios`,
`word-updates-macos`, `word-updates-windows` and `word-updates-linux`. The website's own
typing pad keeps getting new words when the website is deployed. Fixes that need engine
code or other engine data still need a release. That includes English mode suggestions: a new
everyday English word is kept in Nepali + EN at once, but suggested only after a release. The
newer voice typing lists and the emoji names are not in the file either, so fixes to dictated
words still need a release.

## Capabilities

### New Capabilities

- `word-updates`: what a word update is, when the engine accepts and uses one, what happens
  when it cannot, and the network and privacy rules every platform follows.
- `word-update-publishing`: how a word update is built, tested against supported releases,
  signed, published and withdrawn.

### Modified Capabilities

- `keyboard/english-autocorrect`: the Nepali words it protects may come from a verified word
  update as well as from the app. The correction itself still makes no network request.

## Impact

- **Engine**: `engine/src/dictionary.rs` and `english.rs` read the small lists from one
  place that can be the built-in or the downloaded copy; new `engine/src/words.rs`; new C
  functions in `ffi.rs` and `shared/include/neptype_engine.h`; the engine ABI number goes
  up by one, with every adapter that checks it. The composer's `restoreChoices`, which the
  Swift and Android pads already use to open a draft, keeps every saved choice.
- **Dependency**: `ed25519-dalek` (BSD-3-Clause) for signature checks, native builds only.
- **Scripts and CI**: `scripts/word-update.py`, a `--words` option in
  `evaluation/verify/verify.py` and `evaluation/english-autocorrect/verify.py`, and a CI check of
  the published files with a small program built from the engine.
- **Website**: `landing-page/build.mjs` copies the files, `netlify.toml` sets caching, and
  the report endpoint accepts one more field.
- **Maintainer**: two new signing keys, one kept offline as a backup. Publishing a word
  update needs a website deploy.
- **Text**: `README.md` says there are no network requests, and the Mac About box says that the app
  uses the internet only for updates. Each platform change checks its own app, store and website
  text and corrects what it makes untrue before it ships.
