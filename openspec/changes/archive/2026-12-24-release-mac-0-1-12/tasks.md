## 1. Version

- [x] 1.1 In `scripts/package-mac.sh`, set the default version to 0.1.12 and the default build to 13; verify both are higher than `version` and `build` in `landing-page/mac-release.json`

## 2. Checks

- [x] 2.1 Verify a4bd5b4 is an ancestor of the branch and not of `mac-v0.1.11`
- [ ] 2.2 Build the engine and run `swift test`; verify it passes (not run: the Mac used has no XCTest and CI had no Mac runner; the maintainer chose to merge without it)
- [x] 2.3 Run `bash scripts/build.sh`, then run the built `NepTypeInput --mode-menu-check`; verify it prints `Pending read callbacks: true` and exits 0
- [x] 2.4 Read the `neptype_version` and `neptype_build` default lines in `scripts/package-mac.sh`; verify they are 0.1.12 and 13

## 3. Manual, for the maintainer after merge

- [ ] 3.1 Manual: with `NEPTYPE_MAC_VERSION` and `NEPTYPE_MAC_BUILD` unset, run `scripts/package-mac.sh` on the merge commit; verify the app and the input source inside the DMG read `CFBundleShortVersionString` 0.1.12 and `CFBundleVersion` 13. Then tag the commit `mac-v0.1.12`, publish the GitHub release and commit the new `landing-page/mac-release.json`, with `notes` that cover every change listed in the proposal
- [ ] 3.2 Manual: on the released build, type `valid` and a few other words quickly in a browser text box; verify the bar always shows every letter typed. Also verify the hidden-suggestion count shows beside the hint button and the shortcuts panel has the Show all / Show fewer row
