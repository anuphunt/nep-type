# Proposal

## Why

`word-updates-core` lets reviewed word fixes reach people between app releases, but each platform
has to fetch them and load them itself. Linux comes after the other platforms.

Linux is different in three ways. It has no package yet, only a source preview that nobody may
give out. Its keyboard is a Python program started by IBus, which asks a separate engine process
for words. And many people would only use the keyboard and never open the typing pad, so
something else must make the daily check.

## What Changes

- A small program, `neptype_words`, makes the daily check and ends. A systemd user timer starts it
  every hour, and it makes a request only when a check is due. The typing pad starts the same
  program when it is opened, which also covers systems without systemd.
- The files are kept for each user in `$XDG_DATA_HOME/neptype/words`.
- The keyboard's engine process loads the saved words before it answers anything. A new engine
  process is started for each text field today, so new words arrive at the next field the person
  goes to. Nothing is restarted for this and typing is not interrupted.
- The typing pad loads the saved words when it starts. It is never closed to apply new ones.
- All of this is on only in an installed package. A source checkout makes no request and uses its own
  words, unless a developer asks for it.
- The pad's About text and the privacy policy say that the check happens.

There is no setting to turn this off and no notice when words change. The rules for the file, its
signature, timing and requests are in `word-updates-core` and are not repeated here.

Not in this change: the package itself, making the IBus keyboard ready for daily use, a "Wrong
word?" link, My words, and Flatpak or Snap packages.

## Capabilities

### New Capabilities

- `linux-word-updates`: what makes the daily check on Linux, where the words are kept, when the
  keyboard and the pad start to use new ones, and what people are told.

### Modified Capabilities

None. No main spec covers the Linux frontends.

## Impact

- **Depends on** `word-updates-core`, including its Python calls. The part people would notice also
  waits for a NepType package for Linux, which no change describes yet.
- **Linux**: new `platforms/linux/neptype_words/` and `platforms/linux/systemd/`; `settings.py`,
  `bridge.py`, `app.py` and `prepare_preview.py`, with tests.
- **Engine**: `neptype-conformance` accepts `--words <folder>` and a `words_revision` operation.
  Without them it works as today.
- **CI**: `.github/workflows/shared-engine.yml` and `scripts/verify-local.sh` also build an engine that
  accepts the test key, for the Linux tests only.
- **Dependencies**: no new library. A package must depend on the system's certificates
  (`ca-certificates` on Ubuntu).
- **Website**: the privacy policy in English and Nepali, published with the first Linux package.
- **Releases**: each Linux release that reads word updates is added to
  `engine/data/word-update-releases.json`.
