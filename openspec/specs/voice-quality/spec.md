# voice-quality Specification

## Purpose

Defines the size, memory, load-time and speed budgets of voice typing and the accuracy
check that measures regressions.
## Requirements
### Requirement: Reference devices are named

Budgets SHALL be measured on named reference devices, which are real hardware. This
change's is the maintainer's Apple silicon Mac. Each platform change SHALL name the
reference device for its platform, or say that there is none, and a budget SHALL NOT be reported as met for a
platform until it has been measured there. A run on a simulator, an emulator, a virtual
machine or under Rosetta SHALL count as evidence that a feature works and SHALL NOT
count as a measurement of speed or memory. Hosted CI runners are virtual machines: their
figures SHALL be recorded to catch regressions and SHALL NOT be reported as a budget met.
A platform with no measured reference device
MAY ship voice typing as Beta, and its release notes SHALL then say that speed and
memory were not measured on real hardware.

#### Scenario: CI watches for regressions

- **WHEN** the budget measurements run in CI
- **THEN** load time, time to final text and peak memory are printed for macOS arm64 and Linux x86_64 beside the figures committed in `evaluation/voice/budgets.json`, and no budget is reported as met from them

#### Scenario: Unmeasured platform is not claimed

- **WHEN** a platform has no recorded measurement on its named reference device
- **THEN** the budgets are reported as unverified for that platform

#### Scenario: Simulator run

- **WHEN** voice typing passes its tests on a simulator or emulator only
- **THEN** the tests are reported as passed and the budgets as unverified

### Requirement: Voice typing is labelled Beta

Every place a NepType app introduces, describes or switches on voice typing SHALL label
it "Beta" in English and "बिटा" in Nepali, until a later change removes the label.

#### Scenario: Label is shown

- **WHEN** a person sees voice typing in setup, settings or a first-use hint, in either language
- **THEN** the Beta label is shown with it

### Requirement: Size budget

The model SHALL be stored once per package and the voice library SHALL add at most 6 MB
per architecture to a package.

#### Scenario: Package growth is checked

- **WHEN** a package with voice typing is compared with the same package without it
- **THEN** it grew by no more than the model size in the manifest plus 6 MB for each supported architecture it contains, the Cactus shared library included where one is used; a separate helper program is reported on its own

### Requirement: Memory budget

A running session SHALL add at most 100 MB of resident memory to the process that loaded
the model, measured on each platform's reference device for a 30 s utterance.

#### Scenario: Memory is measured

- **WHEN** the fixture runner transcribes a 30 s clip on a reference device
- **THEN** peak resident memory is at most 100 MB above the value before the model was loaded, and the measured value is recorded

### Requirement: Load-time budget

Loading the model, including its hash check, SHALL take at most 4 s on each platform's
reference device and SHALL happen only when voice typing is first needed, never when the
keyboard or app starts.

#### Scenario: Load time is measured

- **WHEN** the model is loaded for the first time after a restart on a reference device
- **THEN** load returns within 4 s

#### Scenario: Typing does not load the model

- **WHEN** the keyboard or app starts and the person only types
- **THEN** the model is never loaded

### Requirement: Speed budget

After `neptype_voice_session_finish` is called for 15 s of speech, the final text SHALL be
returned within 1.5 s on each platform's reference device. While voice
typing is turned on for Intel Macs, missing this budget there SHALL be stated in the release
notes, and over 3 s voice typing SHALL be turned off there. `mac-voice-typing` says when it
is turned on.

#### Scenario: Final text arrives in time

- **WHEN** a 15 s fixture clip is fed in real-time-sized chunks and finished on a reference device
- **THEN** finish returns within 1.5 s

### Requirement: Voice accuracy check

The repository SHALL have a voice accuracy check, run by
`scripts/verify-voice-accuracy.sh`, that transcribes fixed test sets through the voice
library and the engine's transcript processing and compares the scores with a committed
baseline, which SHALL hold the model's identifier and the scores of each platform it was
measured on. It SHALL report word error rate after a fixed normalisation, with and without
clips whose reference contains numerals, and for code-switched clips the count of
reference English words written in Latin letters, in Devanagari, and wrongly. The engine
step SHALL run with the default flags. The code-switched clips are two sets, scored
separately: the read set and the held-out set. Until a set has recordings, or where its
audio cannot be fetched, the check SHALL say so and SHALL NOT apply the Latin-letter rule
to that set.

#### Scenario: Regression fails the check

- **WHEN** word error rate on the Nepali set is more than 1.0 point above the baseline, or fewer English words of the read set or of the held-out set come out in Latin letters than in the baseline
- **THEN** the check fails and lists the clips that changed, for the held-out set only how many

#### Scenario: Improvement passes

- **WHEN** scores are equal to or better than the baseline
- **THEN** the check passes and lists the clips that improved

#### Scenario: Code-switched set not recorded yet

- **WHEN** the check runs before a code-switched set is in the baseline
- **THEN** it prints that the set is pending and passes or fails on the other sets and the silence fixtures

#### Scenario: Pull request from a fork

- **WHEN** the check runs in CI without access to the private recordings
- **THEN** it prints that the code-switched sets were not run, and does not report them as passed

#### Scenario: Baseline of another model

- **WHEN** the baseline's model identifier differs from the library's
- **THEN** the check fails and says that a new baseline is needed

#### Scenario: Baseline is updated on purpose

- **WHEN** the check is run with `--update`
- **THEN** the baseline file is rewritten with the current scores

#### Scenario: Baseline is updated without the private recordings

- **WHEN** the check is run with `--update` and cannot fetch the recordings of a code-switched set that has clips in the manifest
- **THEN** that set keeps its earlier score in the baseline and the output says so

### Requirement: Mixed Nepali-English recordings

The read set SHALL be the 35 sentences listed in the manifest, each read by at least 5 adult
speakers who differ in accent and phone, some with background noise. A clip SHALL be left out
only when it does not hold its sentence once and in full, never because it is recognised
badly. The
held-out set SHALL be 5 more sentences from each of the same speakers, made up by the
speaker, mixing Nepali and English and holding no personal details. The held-out set SHALL
NOT be used to choose loanwords, number spellings, gate constants, the streaming path or
any other setting; the check SHALL print only totals for it unless asked for more.

#### Scenario: Scores are kept apart

- **WHEN** the check runs with both sets
- **THEN** it prints one English-word score for the read set and one for the held-out set, and no combined score

#### Scenario: Held-out sentence is recognised badly

- **WHEN** an English word of a held-out sentence comes out in Devanagari
- **THEN** the default output shows it only in the totals, and the word is not taken from there into the loanword list

### Requirement: How an English word is counted

A reference English word SHALL count as correct when the final text has that word at the
same place in Latin letters. Upper and lower case, a hyphen, an apostrophe, and a space
inside the word SHALL make no difference, and a Nepali ending joined to the word SHALL be
ignored. Any other spelling SHALL count as correct only if the reference lists it as an
accepted spelling, committed before the final text for that word was looked at. The word in
Devanagari, another word and a missing word SHALL count as not correct. Words counted SHALL
be every reference English word of every clip in the set, repeated ones included.

#### Scenario: Small differences in writing

- **WHEN** the reference is `email` and the final text has `e mail`, `e-mail` or `Email`
- **THEN** the word is correct

#### Scenario: Joined ending

- **WHEN** the reference is `phone को` and the final text has `phoneको`
- **THEN** `phone` is correct

#### Scenario: Wrong or in Devanagari

- **WHEN** the reference is `meeting` and the final text has `meting` or `मिटिङ`
- **THEN** the word is not correct

#### Scenario: Nepali word written as English

- **WHEN** a clip of a sentence with no English word gives a word in Latin letters
- **THEN** the check lists it as a false English word, and the English-word score is unchanged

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

### Requirement: Silence and noise fixtures

The accuracy check SHALL include generated fixtures of digital silence, low-level noise, a
0.8 s near-silent clip, a click and digital silence followed by room noise, and SHALL fail
when any of them produces text.

#### Scenario: A silence fixture produces text

- **WHEN** any silence or noise fixture finishes with non-empty text
- **THEN** the check fails

### Requirement: Test audio has documented terms and stays out of Git

Every test recording SHALL have a documented source and reuse terms kept with the test
set. Third-party audio SHALL be fetched by pinned hash into an ignored directory; only
its manifest, reference text and attribution SHALL be committed. Test text SHALL be
Nepali and English only and SHALL contain no personal data.

Each person recorded for the project SHALL be an adult and SHALL have agreed beforehand, in
writing, to what the recording is used for, where it is kept, who can fetch it, and that
the written text of their own sentences is public. Their
audio SHALL NOT be committed or published without that person's agreement to exactly that,
SHALL be kept in private storage, and SHALL NOT reach a CI cache, artifact or log. Only
clip ids, hashes, reference text, accepted spellings and terms SHALL be committed; a
speaker appears as a number only. When a speaker withdraws, their audio SHALL be deleted
and their clips removed from the set.

#### Scenario: Third-party clips are pinned

- **WHEN** the accuracy check fetches the FLEURS Nepali clips
- **THEN** each clip is verified against a committed SHA-256 and a mismatch stops the check

#### Scenario: Manifest names nobody

- **WHEN** the committed files of the recording sets are read
- **THEN** they hold no name, place, accent, contact or phone model of a speaker

#### Scenario: Speaker withdraws

- **WHEN** a speaker asks for their recordings to be removed
- **THEN** the audio is deleted from the storage, their clips leave the manifest, and the baseline is measured again

#### Scenario: Clips are not committed

- **WHEN** the check has run in a clean checkout
- **THEN** `git status` shows no untracked audio file

### Requirement: Streaming is used only if it is not worse

The library SHALL use the speech runtime's streaming calls only if, on the accuracy sets,
streaming word error rate is within 2.0 points of whole-clip transcription and the count
of English words in Latin letters is not lower. The read set is used for that count, never
the held-out set. Otherwise, and for as long as the read set does not exist, it SHALL transcribe the
whole gated utterance once at finish.

#### Scenario: The decision is recorded

- **WHEN** the accuracy baseline is created
- **THEN** it records the model's identifier, both paths' word error rates and that the library uses whole-clip transcription

#### Scenario: The decision is made when the set exists

- **WHEN** the read set is added to the baseline
- **THEN** both paths are scored on it, the rule is applied, and the baseline records which path the library uses

#### Scenario: Either path satisfies the same contract

- **WHEN** the library uses whole-clip transcription
- **THEN** every voice-library scenario still passes, with partial text empty

