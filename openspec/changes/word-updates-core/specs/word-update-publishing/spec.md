# Spec Delta

## Purpose

Defines how a word fix becomes a published word update, so that a file every installed
keyboard will trust is tested, signed on the maintainer's Mac and easy to withdraw.

## ADDED Requirements

### Requirement: One command prepares a word update

A repository command SHALL build the word update from the committed word lists, give it the
next revision, sign it, test it and write the files to publish, together with the new
built-in revision. It SHALL refuse to run when the word lists have uncommitted changes or
are the same as in the newest published word update, except that unchanged lists SHALL be
allowed when that word update was signed with a different key from the one now in use. It
SHALL warn when everyday English words or engine data outside the word lists changed since
then, because those effects need a release. A fix that changes only spellings SHALL NOT cause
the warning. It SHALL NOT commit, push or deploy.

#### Scenario: Publishing a fix

- **WHEN** a word fix is merged and the maintainer runs the command
- **THEN** the working tree holds the signed file, the new published revision and the new built-in revision, ready for a pull request

#### Scenario: Nothing changed

- **WHEN** the word lists are the same as in the newest published word update, and it was signed with the key now in use
- **THEN** the command stops and changes nothing

#### Scenario: The backup key takes over

- **WHEN** the word lists are unchanged, the newest published word update was signed with the main key and the command is run with the backup key
- **THEN** the same lists are prepared under the next revision, signed with the backup key, after passing every other check

#### Scenario: A change that also needs a release

- **WHEN** an everyday English word was added since the newest published word update
- **THEN** the command says that English mode will suggest it only after a release, and continues

### Requirement: Private keys stay out of the repository

The word update keys SHALL be separate from the key that signs app updates. The main
private key SHALL be used from the maintainer's Keychain, and the backup private key SHALL
be kept offline except while it is needed for signing. Only the public keys SHALL be
committed. Neither CI nor the website host SHALL hold a private key.

#### Scenario: Wrong key in the Keychain

- **WHEN** the Keychain key matches neither public key built into the engine
- **THEN** the command stops before writing any file

#### Scenario: Someone else runs it

- **WHEN** the command is run on a computer without the key
- **THEN** it stops and says the signing key is missing

### Requirement: Every supported release is tested before publishing

The repository SHALL list the app releases that read word updates, by commit and
compatibility number. Before a word update is published, the current engine and the engine of
every listed release with the same compatibility number SHALL load the signed file and run
the accuracy check and the English autocorrect check, and no part of either SHALL be skipped.
For every entry added, changed or removed in any of the lists, each listed release SHALL be
compared with the current engine on what that list decides. For the same entries, the command
SHALL list the spellings that a listed release offered with the newest published word update and
no longer offers with the new one. That list SHALL NOT fail the command. If any release fails, no
file SHALL be left ready to publish.

#### Scenario: An older release gets worse

- **WHEN** a case gets worse in a listed release with the word update, and the committed accuracy baseline has a better result for the current engine
- **THEN** the command fails and names the release, the typed word, and the old and new results

#### Scenario: A change made on purpose

- **WHEN** a case gets worse in a listed release, and the committed accuracy baseline accepts an equal or worse result for the current engine
- **THEN** that case does not fail the check

#### Scenario: A fix does not work in an older release

- **WHEN** a corrected word's first suggestion in a listed release differs from the current engine's
- **THEN** the command fails unless that word and release are in the committed list of reviewed differences

#### Scenario: A spelling is no longer offered

- **WHEN** a word update removes a spelling that a listed release offered as a later suggestion
- **THEN** the command names the release, the typed word and the spelling, and continues

#### Scenario: A keep word is removed by mistake

- **WHEN** a word update makes English autocorrect change a word in a listed release that it left alone correctly without the update
- **THEN** the command fails and names the release and the word

#### Scenario: Part of a check cannot run

- **WHEN** a set of test words cannot run for a listed release, for example because the private dictionary files are missing
- **THEN** the command fails and lists the skipped sets

#### Scenario: A release tested with the wrong words

- **WHEN** any process of a check uses a revision other than the one being published
- **THEN** the command fails

#### Scenario: A release cannot load the file

- **WHEN** a listed release refuses the word update
- **THEN** the command fails

### Requirement: Published files

For each compatibility number `N`, the website SHALL serve
`/updates/words/vN/latest.json`, which holds the newest revision, and
`/updates/words/vN/words-<revision>.txt`, which holds that word update. A published word
file SHALL never change. The newest ten word files SHALL stay available, so that a deploy with
several new revisions keeps the one that was live before it. Files signed with a withdrawn key
SHALL be the only exception. The build SHALL fail if `latest.json` names a file that is missing.
Before the first word update, `latest.json` SHALL hold revision 0, which tells apps that there is
nothing new.

#### Scenario: Before the first word update

- **WHEN** an app checks and no word update was ever published
- **THEN** the check succeeds, nothing is downloaded, and the next check is 24 hours later

#### Scenario: Published during a check

- **WHEN** an app read revision 42 just before one deploy added revisions 43 and 44
- **THEN** it can still download revision 42

#### Scenario: Caching

- **WHEN** the files are served
- **THEN** `latest.json` may be cached for at most five minutes and word files may be cached permanently

### Requirement: A release waits for what word updates need

The release preflight SHALL block an app that downloads word updates until both public keys are
committed, and the app's privacy text and `latest.json` are online.

#### Scenario: The keys are missing

- **WHEN** the preflight runs for an app that downloads word updates and no public key is committed
- **THEN** it reports that platform as blocked

#### Scenario: An app without word updates

- **WHEN** the preflight runs for an app that does not download word updates
- **THEN** it says nothing about them

### Requirement: Published files are checked in CI

CI SHALL check, without a private key and with only the published public keys accepted, that
every committed word file for the engine's compatibility number passes the engine's own
signature, compatibility and content checks, that `latest.json` names the newest one, and that
the built-in revision equals the newest published revision, or 0 when nothing has been
published.

#### Scenario: Edited by hand

- **WHEN** a pull request changes a word in a signed file
- **THEN** CI fails

#### Scenario: Signed with the test key

- **WHEN** a pull request adds a word file signed with the key used in tests
- **THEN** CI fails

#### Scenario: Before the first publication

- **WHEN** no word file is committed and the built-in revision is 0
- **THEN** the check passes

#### Scenario: Revision forgotten

- **WHEN** a pull request adds a word file without raising the built-in revision
- **THEN** CI fails

### Requirement: A bad word update can be withdrawn

A word update SHALL be withdrawn by publishing earlier or corrected word lists under a
higher revision. A revision number SHALL never be used again.

#### Scenario: Undoing a fix

- **WHEN** revision 43 turns out to be wrong and the lists from revision 42 are published as revision 44
- **THEN** apps with revision 43 replace it with revision 44 at their next check

### Requirement: Older formats stay available

A change to the file format or word rules that a listed release cannot use SHALL get a new
compatibility number and its own folder. Files for an earlier number SHALL stay online.
Revisions SHALL count up in one sequence across all compatibility numbers. The publishing
command defined here covers only the current engine's number; whether an earlier number still
gets new revisions is not decided here.

#### Scenario: A new compatibility number

- **WHEN** new apps move to compatibility 2
- **THEN** apps with compatibility 1 keep reading their own folder and never receive a file made for 2

#### Scenario: Support for a number ends

- **WHEN** compatibility 1 gets no more word updates, for whatever reason
- **THEN** its newest file stays online and those apps keep the words they have
