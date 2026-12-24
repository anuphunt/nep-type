## Context

A Mac release is made in two commits, as for 0.1.10 (7ca329b, 1aefb04) and 0.1.11 (237714a, c4c5582):

1. "Set release versions": the defaults in `scripts/package-mac.sh` change. The maintainer then runs that script on their Mac (Developer ID identity, notarytool profile and Sparkle private key from the Keychain), tags that commit `mac-v<version>` and publishes the DMG, its `.sha256` and `release.json` as a GitHub release.
2. "Publish Mac <version> on neptype.com": `landing-page/mac-release.json` gets the DMG's URL, size, SHA-256, EdDSA signature, build, date and notes. `landing-page/mac-appcast.mjs` builds the Sparkle feed from that file, so merging it is what offers the update.

`scripts/build.sh` writes a fixed local version (0.1.2, build 3) for development builds; release commits have never changed it.

## Goals / Non-Goals

**Goals:** step 1 for Mac 0.1.12, from a `main` that holds a4bd5b4.

**Non-Goals:** step 2, the tag, the GitHub release, signing and notarizing; version changes for Windows, iPhone or Android; any change to app code or to `scripts/build.sh`.

## Decisions

- **Build 13.** Sparkle compares `CFBundleVersion`; the published build is 12, and each earlier release added one.
- **Only `scripts/package-mac.sh` changes.** It is the only place the Mac release version lives; `mac-release.json` needs values that exist only after the DMG is signed.
- **The stamp is checked on the real DMG.** `package-mac.sh` cannot run without the maintainer's Keychain, so before merge only its two default lines are read. The maintainer packages with `NEPTYPE_MAC_VERSION` and `NEPTYPE_MAC_BUILD` unset, since either would override the defaults, and reads the version and build of the app and input source inside the DMG.

## Risks / Trade-offs

- The issue's cause was found by reading code, not reproduced live → the manual check on the released build stays open as a task for the maintainer.
