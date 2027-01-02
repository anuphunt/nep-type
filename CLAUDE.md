# CLAUDE.md

Guidance for AI coding agents (and humans) working in this repository. Read this
first, then [README.md](README.md), [CONTRIBUTING.md](CONTRIBUTING.md) and the
README of the platform you are changing.

## What this project is

NepType is a free, open-source (MIT) Nepali typing keyboard. People type Roman
Nepali (`ma office janchu`) and get Devanagari (`म office जान्छु`), with English
words kept when they choose **Nepali + EN**. Everything runs offline on the
device: no accounts, no model downloads, and typed text is never sent anywhere.

## Layout

| Path | What it holds |
| --- | --- |
| `engine/` | The shared Rust engine: the only production implementation of conversion, ranking, corrections, composition and undo/redo |
| `engine/data/manifest.json` | Pinned dictionary sources and pack fingerprint |
| `data/sources/`, `data/compiled/` | Dictionary inputs and their attribution notices |
| `Sources/NepaliCore` | Swift adapters for the Rust engine |
| `Sources/NepaliKeyboard`, `Sources/NepTypeInput` | Mac typing pad and InputMethodKit input source |
| `platforms/ios`, `android`, `windows`, `linux` | Native frontends; each has its own README with build and test steps |
| `landing-page/` | neptype.com website (same engine compiled to WebAssembly) |
| `evaluation/` | Accuracy checks, benchmarks and historical measurement records |
| `scripts/` | Build, packaging and verification scripts |
| `openspec/` | Specs: agreed behavior in `specs/`, work in progress in `changes/` |
| `.claude/skills/` | Shared agent skills, including the spec-first pipeline |
| `shared/` | C ABI header, bindings and engine architecture notes ([shared/README.md](shared/README.md)) |

Native frontends handle UI, shortcuts, clipboard and secure fields only. Do not
add language logic outside `engine/`; there is no Swift, Java, JS or Python
engine fallback.

## Build and test

Requirements: Rust via rustup (pinned by `rust-toolchain.toml`), Python 3, and
Xcode command-line tools for Apple builds. Node 22 for the website.

```sh
cargo test --locked --release --manifest-path engine/Cargo.toml   # engine
cargo build --locked --release --manifest-path engine/Cargo.toml   # engine library for swift test
swift test                                                         # Swift core
bash scripts/build.sh                                              # local Mac app in build/
bash scripts/verify-accuracy.sh                                    # accuracy vs baseline
bash scripts/verify-local.sh                                       # most checks CI runs
npm --prefix landing-page ci && npm --prefix landing-page test     # website
python3 scripts/engine-data.py check                               # dictionary pack matches manifest
```

After intentionally changing dictionary sources, run
`python3 scripts/engine-data.py refresh`, review the diff and commit the sources
and manifest. `engine/data/neptype.pack` is generated and stays out of Git.

CI (`.github/workflows/`) runs the engine tests, the accuracy check, the iOS
builds, the Android build and the website tests on every pull request.

## Rules for changes

- **Larger changes start with a spec.** For a new feature, changed typing
  behavior, a new data format or work across platforms, follow
  [CONTRIBUTING.md](CONTRIBUTING.md#larger-changes-start-with-a-spec): write the
  spec, review it, implement, review the code, then sync and archive. In Claude
  Code use the `dev-pipeline` skill. Other agents can follow the steps in
  `.claude/skills/dev-pipeline/SKILL.md`. Contributors stop after the spec review
  until the maintainer approves the spec. Small fixes, word corrections and docs
  need no spec.
- **Nepali only.** NepType is a Nepali keyboard. Do not add Hindi words, Hindi
  spellings or Hindi examples to word lists, suggestions, tests or docs. When
  pulling from mixed Indic corpora, filter to Nepali.
- **Never lose the user's text.** Keep the original Roman word available as a
  choice. Preserve the cursor, undo/redo, URLs, emails, inline code, numbers,
  emoji and existing Devanagari.
- **Accuracy is measured.** Typing changes must keep `scripts/verify-accuracy.sh`
  passing. Update the baseline only for an intended improvement, and say why in
  the pull request. Historical files under `evaluation/` are records: do not
  rewrite their measured values or hashes.
- **Third-party data needs terms.** New dictionaries, word lists, fonts, icons
  or other material need a documented source and explicit reuse terms. Keep the
  attribution with the files and update
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). A repository's code license
  does not automatically cover its datasets.
- Keep changes focused, and describe in the pull request how you checked them.
- **Screenshots for UI changes.** When a pull request changes anything people
  see (app screens, keyboards, the website), put screenshots in its
  description: before and after where that helps, on a small and a large
  screen. Phones: for example iPhone SE and a Pro Max. Mac: 1280 × 800 and
  1920 × 1080 or larger. Windows: 1366 × 768 at 100% scaling and
  1920 × 1080 or larger at 150%. Commit the images to the
  `pr-screenshots` branch under `pr<number>/`, never to the change itself, and
  link them by that commit's hash. Use sample text, not personal data.
- **Remove your worktree when its pull request is merged or closed.** Each one that
  builds the engine uses several gigabytes. First check that it has no uncommitted
  or unpushed work, that no other session is using it, and that
  `git status --ignored` shows no private file kept only there (signing settings,
  `*.local.*`, `.env*`); if it does, tell the maintainer instead. Then run
  `git worktree remove <path>` without `--force`. Never remove a worktree another
  session made unless the maintainer asks.
- **Markdown only when it is truly needed.** Do not create or update `.md`
  files (docs, logs, notes, READMEs) unless the change cannot be understood or
  used without them. Explain changes in the pull request instead. Never commit
  `.md` files without the maintainer's approval of each file by name. The one
  exception is OpenSpec files in `openspec/` for a change that needs a spec: the
  maintainer reviews those in the pull request.

## Security and privacy (this repository is public)

- **Never commit secrets.** No API keys, tokens, passwords, signing
  certificates (`.p12`, `.p8`), provisioning profiles, keystores or private
  keys. `.gitignore` blocks the common ones; GitHub secret scanning with push
  protection and Dependabot security updates are enabled on the repository.
- **Local configuration stays local.** Analytics and release settings go in
  ignored files, filled in from the committed examples:
  `landing-page/.env.example` → `.env.local`, and
  `platforms/ios/Analytics.local.xcconfig.example` → `Analytics.local.xcconfig`.
  Only public, browser-visible IDs (such as the GA measurement ID in
  `netlify.toml`) belong in committed files.
- **Mac updates are signed.** The Sparkle EdDSA private key lives only in the
  release maintainer's Keychain. Only the public key is committed. Never
  generate, export or commit a private key into the repository folder.
- **No personal data in commits.** Do not commit absolute home paths
  (`/Users/<name>/...`), email addresses, screenshots of personal desktops,
  device logs or browser captures of signed-in dashboards. Use paths relative
  to the repository root (in Python, `Path(__file__).resolve().parents[n]`).
- **Internal notes stay out of Git.** Planning, audit and setup notes listed in
  `.gitignore` are kept locally on purpose. Do not un-ignore or force-add them.
- **The apps send no typed text.** The keyboards have no network access for
  typing. Website analytics start automatically unless the visitor turned them off
  or their browser sends Do Not Track or Global Privacy Control, and must never
  capture typed input. Keep it that way, and keep the analytics privacy tests in
  `landing-page/tests/` passing.
- **Before pushing,** check `git status` for untracked files you did not mean
  to add, and never use `git push --all` or `--mirror` (local backup and agent
  checkpoint refs are not meant for GitHub).

Report security problems privately to the maintainer through GitHub rather than
in a public issue.
