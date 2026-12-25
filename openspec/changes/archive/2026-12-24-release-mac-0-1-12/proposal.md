## Why

On Mac 0.1.11 the suggestion bar can stay one letter behind the typed text (issue 357). The fix is already on `main` (a4bd5b4, pull request 285), but `mac-v0.1.11` was tagged before it, so Mac users keep the bug until a new release is cut from `main`.

## What Changes

- `scripts/package-mac.sh` packages Mac **0.1.12 (build 13)** by default, instead of 0.1.11 (build 12). Build 13 is higher than the published build 12, so Mac 0.1.8 to 0.1.11 see it in the Sparkle feed.
- No app code changes. The release is built from current `main`, which already holds the fix and its check (`checkPendingReadCallbacks`, run by `NepTypeInput --mode-menu-check`).
- The same build also ships the other Mac changes made on `main` since `mac-v0.1.11`:
  - Shortcut hints open from a small button beside the suggestion row instead of an always-shown strip (56b6f0f), with a count of hidden suggestions beside it and a Show all / Show fewer row in the shortcuts panel (82f4211, a4bd5b4).
  - After Return keeps a word, the next letter starts a new word (4029a0b).
  - Typing pad: copying when there is no text leaves the clipboard as it was (83a13b7), and undo puts the cursor back after clear, delete and select-all edits (2972d3d).
  - The purnabiram is written after Nepali text in more cases, and punctuation after a picked suggestion keeps the picked word (0d86bc9).
  - Engine word fixes, including the words reported in issues 299, 302 to 314, 328, 342, 344 and 345.
- Out of scope, left to the maintainer after merge because they need the maintainer's Keychain: building, signing and notarizing the DMG, the `mac-v0.1.12` tag and GitHub release, and the follow-up commit that points `landing-page/mac-release.json` (website download and Sparkle feed) at the new DMG.

## Capabilities

### New Capabilities
- `mac-release`: what a Mac release commit must set so that installed copies are offered the update, and what the release source must contain.

### Modified Capabilities

None.

## Impact

- `scripts/package-mac.sh`: two default values.
- Nothing users see changes until the maintainer publishes the release.
