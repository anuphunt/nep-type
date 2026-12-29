## MODIFIED Requirements

### Requirement: Release pass mark

On every platform except the Mac, Windows, Android and the iPhone, voice typing SHALL NOT be released to the public until,
with the voice library, model and engine of that release and the default flags, at least 70%
of the reference English words are correct in the read set and at least 70% in the held-out
set, each on its own and not rounded up; no silence or noise fixture gives text; and the
scores are no worse than the baseline allows. A set with fewer than 5 speakers SHALL count
as not measured, and the mark as not met. The Beta label SHALL NOT excuse a release from the
mark.

On the Mac, 70% on each set is a goal. A public Mac release with voice typing SHALL need
instead: the maintainer's go-ahead after testing that exact signed build; with the voice
library, model and engine of that release and the default flags, scores no worse than the
baseline allows and no text from any silence or noise fixture; and the Beta label. The check
SHALL still report on the Mac whether the mark is met, the score of each set, and each
set that was not measured.

On Windows, 70% on each set is a goal too. A public Windows release with voice typing SHALL
need instead: the maintainer's go-ahead for that release; with the voice library, model and
engine of that release and the default flags, scores no worse than the baseline allows; no
text from any silence or noise fixture, on the Mac and on Windows; and the Beta label. The
volunteers' recordings stay on the maintainer's Mac, so the scores SHALL be measured there,
from the commit that is released.

On Android, 70% on each set is a goal too. A public Android release with voice typing SHALL
need instead: the maintainer's go-ahead after testing that exact signed build; with the voice
library, model and engine of that release and the default flags, scores no worse than the
baseline allows; no text from any silence or noise fixture, on the Mac and on Android; and the
Beta label. The volunteers' recordings stay on the maintainer's Mac, so their scores SHALL be
measured there, from the commit that is released. The Nepali set and the fixtures SHALL also
run through the arm64 Android library of that commit, which MAY be on an emulator, and a run
on the Mac alone SHALL NOT count as that. The report SHALL still say whether the mark is met,
the score of each set, and each set that was not measured. A test on a real phone SHALL NOT be
a condition.

On the iPhone and iPad, 70% on each set is a goal too. A public iPhone release with voice typing
SHALL need instead: the maintainer's go-ahead after testing that build; with the voice library,
model and engine of that release and the default flags, scores no worse than the
baseline allows and no text from any silence or noise fixture; and the Beta label. The
volunteers' recordings stay on the maintainer's Mac and SHALL NOT be put on a phone, so the
scores SHALL be measured there, from the commit that is released. The silence and noise fixtures
SHALL also run through the arm64 iOS library of that commit, which MAY be on a simulator, and a
run on the Mac alone SHALL NOT count as that.

Private test builds for invited testers are not a public release.

#### Scenario: One set is below the mark

- **WHEN** the read set scores 82% and the held-out set 69.6%
- **THEN** the mark is reported as not met, and voice typing stays out of public releases on every platform except the Mac, Windows, Android and the iPhone

#### Scenario: Recordings are not complete

- **WHEN** only the maintainer has been recorded
- **THEN** the scores are printed and the mark is reported as not met because it was not measured

#### Scenario: Mark is met

- **WHEN** both sets have at least 5 speakers and score at least 70%, and the fixtures and the baseline rule pass
- **THEN** the check reports the mark as met, naming the model, the library build and the platform it ran on

#### Scenario: Mac release below the goal

- **WHEN** the mark is not met on the Mac, the baseline rule and the fixtures pass, and the maintainer has tested the signed build and given the go-ahead for it
- **THEN** that build may be released to the public as Beta, and the mark is still reported as not met

#### Scenario: Mac build changed after it was tested

- **WHEN** a Mac release is built again after the maintainer tested it
- **THEN** the new build needs its own test and go-ahead before it is public

#### Scenario: Mac scores are worse than the baseline

- **WHEN** the voice accuracy check fails on the Mac against the baseline, or a silence or noise fixture gives text
- **THEN** voice typing is not released to the public on the Mac

#### Scenario: Engine changed after the check ran

- **WHEN** the voice library, model or engine changed after the last voice accuracy check on the Mac
- **THEN** the check is run again on the release's code before that release is public

#### Scenario: Windows release below the goal

- **WHEN** the mark is not met, the voice accuracy check passes on the Mac from the commit that is released, the fixtures give no text on Windows, and the maintainer has given the go-ahead for that release
- **THEN** the Windows version may be released to the public as Beta, and the mark is still reported as not met

#### Scenario: Windows release without a voice accuracy check

- **WHEN** the voice library, model or engine changed after the last voice accuracy check on the Mac
- **THEN** the check is run again on the release's code before a Windows release with voice typing is public

#### Scenario: Android release below the goal

- **WHEN** the mark is not met on Android, the baseline rule and the fixtures pass, no real phone was measured, and the maintainer has tested the signed build and given the go-ahead for it
- **THEN** that build may be released to the public as Beta, and the mark is still reported as not met

#### Scenario: Android build or engine changed

- **WHEN** an Android release is built again after the maintainer tested it, or its voice library, model or engine changed after the last voice accuracy check on the Mac and on Android
- **THEN** the new build needs its own test and go-ahead, and the check is run again if one of those three changed, before it is public

#### Scenario: Android scores are worse than the baseline

- **WHEN** the voice accuracy check fails against the baseline on the Mac or with the Android library, or a silence or noise fixture gives text
- **THEN** voice typing is not released to the public on Android

#### Scenario: iPhone release below the goal

- **WHEN** the mark is not met, the voice accuracy check passes on the Mac from the commit that is released, the fixtures give no text through the arm64 iOS library, and the maintainer has tested the iPhone build and given the go-ahead for it
- **THEN** that build may be released to the public as Beta, and the mark is still reported as not met

#### Scenario: iPhone build or engine changed

- **WHEN** an iPhone release is built again after the maintainer tested it, or its voice library, model or engine changed after the last voice accuracy check on the Mac and the last fixture run through the iOS library
- **THEN** the new build needs its own test and go-ahead, and the check and the fixture run are done again if one of those three changed, before it is public

#### Scenario: iPhone scores are worse than the baseline

- **WHEN** the voice accuracy check fails against the baseline for the code of an iPhone release, or a silence or noise fixture gives text on the Mac or through the iOS library
- **THEN** voice typing is not released to the public on the iPhone
