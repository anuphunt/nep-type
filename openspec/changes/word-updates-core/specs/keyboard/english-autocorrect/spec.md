# Spec Delta

## MODIFIED Requirements

### Requirement: Nepali words, names, and places are protected in both modes

The Nepali word guard SHALL apply in both English and Nepali + EN modes. Autocorrection MUST NOT automatically change Roman Nepali words or common Nepali chat words, names, and places, using existing Nepali evidence plus a documented project-authored keep list, each bundled with the app or taken from a verified word update; any new list MUST state its source and reuse terms.

#### Scenario: Common Nepali names and places stay as typed in English mode

- **WHEN** the person types `sita`, `binod`, `didi`, `jasto`, `kathmandu`, `nepal`, `nepali`, or `pokhara` and presses Space in English mode
- **THEN** the typed word stays unchanged and no English word replaces it

#### Scenario: Same protected words stay in Nepali + EN mode

- **WHEN** the person types `sita`, `binod`, `didi`, `jasto`, `kathmandu`, `nepal`, `nepali`, or `pokhara` and presses Space in Nepali + EN mode
- **THEN** no English autocorrection changes the word

#### Scenario: Guard list has documented provenance

- **WHEN** a maintainer reviews the project-authored keep list
- **THEN** its header states the source, project MIT reuse terms, and that it adds no undocumented third-party data

### Requirement: Offline and no new third-party data

Autocorrection SHALL use existing English/Nepali data plus a small documented project-authored MIT keep list, each bundled with the app or taken from a verified word update, and run entirely on the device. The correction itself MUST NOT add a new model, undocumented third-party dataset, download, or network request, or send typed text anywhere.

#### Scenario: Correction works offline

- **WHEN** the device has no network connection and the person types `teh` followed by Space
- **THEN** the correction still works using the engine data on the device

#### Scenario: New guard list is documented

- **WHEN** the keep list is added to the engine data
- **THEN** its header records that it is project-authored under the project MIT licence, with no third-party source or reuse restriction omitted
