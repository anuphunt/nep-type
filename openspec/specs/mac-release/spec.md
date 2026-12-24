# mac-release Specification

## Purpose
What a Mac release commit sets so that installed copies are offered the update, and what the source it is built from must contain.
## Requirements
### Requirement: Packaging defaults name the release being prepared
`scripts/package-mac.sh` SHALL default to the Mac version and build number of the release being prepared. They SHALL never be lower than `version` and `build` in `landing-page/mac-release.json`. In the commit that prepares a release, and until that release is published there, both SHALL be higher, so that Sparkle offers the new release to every installed copy that updates itself (Mac 0.1.8 and later).

#### Scenario: Mac 0.1.12 is prepared after 0.1.11 (build 12)
- **WHEN** `scripts/package-mac.sh` runs with `NEPTYPE_MAC_VERSION` and `NEPTYPE_MAC_BUILD` unset while `landing-page/mac-release.json` lists version 0.1.11 and build 12
- **THEN** it stamps the app and the input source with `CFBundleShortVersionString` 0.1.12 and `CFBundleVersion` 13

### Requirement: Mac release source keeps the suggestion bar up to date
The source a Mac release is built from SHALL read only the converted word when macOS asks the input source for its suggestions or its menu, so that letters still waiting for their suggestions are not taken and the bar is redrawn when their suggestions arrive.

#### Scenario: macOS reads the suggestions while a letter is waiting
- **WHEN** the input source built from the release commit runs `--mode-menu-check`
- **THEN** it prints `Pending read callbacks: true` and exits with status 0

