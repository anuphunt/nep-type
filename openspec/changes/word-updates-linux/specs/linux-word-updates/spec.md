# Spec Delta

## Purpose

Brings word updates to NepType on Linux: installed copies fetch them quietly for each user, the
keyboard and the typing pad pick them up without interrupting typing or closing anything, and a
source checkout is left alone.

## ADDED Requirements

### Requirement: Checks happen without opening the typing pad

On systems with a systemd user manager, an installed NepType SHALL look for word updates in the
background for each logged-in user, including people who only use the IBus keyboard. The typing pad
SHALL also start a check when it is opened or becomes the active window, if one is due. The check SHALL
run in a program of its own that ends when it is done. It SHALL NOT delay the pad or the keyboard, and
SHALL show nothing.

When the system reports no network connection, the program SHALL wait a few minutes for one and then
end without making a request. That SHALL NOT count as a failed check.

#### Scenario: Only the keyboard is used

- **WHEN** a check is due, the computer is online and the person has never opened the typing pad
- **THEN** the check is made in the background

#### Scenario: Computer was off or asleep

- **WHEN** a check became due while the computer was off or asleep
- **THEN** it is made within 5 minutes of the connection being back, if the person is logged in and the timer's run is still waiting for a connection, and otherwise at the timer's next run

#### Scenario: Not due

- **WHEN** the last successful check was 3 hours ago and the timer runs or the pad is opened
- **THEN** no request is made

#### Scenario: Timer and pad at the same time

- **WHEN** the pad is opened while the timer's check is running
- **THEN** only one check is made

#### Scenario: Check that hangs

- **WHEN** the server accepts the connection but never finishes its answer
- **THEN** the program ends within two minutes of its first request, the saved words are unchanged, and the next check is at least an hour after it ended

#### Scenario: System without systemd

- **WHEN** NepType is installed where no systemd user manager runs
- **THEN** checks are made when the typing pad is used, and the keyboard types with the saved or built-in words

#### Scenario: Login screen

- **WHEN** the account that shows the login screen has a user manager of its own, also when the system gives that account a new user ID each time
- **THEN** no check is made for that account

### Requirement: A source checkout is left alone

NepType run from a source checkout or from the source preview SHALL make no word update request and
SHALL use the words built into its engine. A developer MAY name a words folder to try word updates.
An installed package SHALL ignore the developer settings and use only `https://neptype.com`.

#### Scenario: Trying a word fix

- **WHEN** a developer changes a word list, builds the engine and opens the pad from the checkout, on a computer where a newer word update is saved
- **THEN** the pad uses the developer's words

#### Scenario: Package with developer settings

- **WHEN** an installed NepType is started with the developer settings for the folder and server set
- **THEN** it uses the normal folder and `https://neptype.com`

### Requirement: The keyboard program has no network code

The IBus program and the typing pad SHALL NOT contain code that uses the network for words. The IBus
program and its engine process SHALL only read the saved words, and SHALL NOT start the checking
program.

#### Scenario: Keyboard without the timer

- **WHEN** the timer is not running and a check is overdue
- **THEN** using the keyboard makes no request

### Requirement: Words are kept for each user

Saved words SHALL be in `neptype/words` below the user's XDG data folder, and the times of checks in the
user's XDG state folder. An XDG variable with a relative path SHALL be ignored. A new folder SHALL be
readable only by that user. NepType SHALL NOT need administrator rights to save words, and one user's
words SHALL NOT affect another's.

#### Scenario: Default folders

- **WHEN** no XDG variable is set
- **THEN** words are saved in `~/.local/share/neptype/words` and times in `~/.local/state/neptype`

#### Scenario: Two users

- **WHEN** one user has a newer word update saved and another has none
- **THEN** the second user's keyboard uses the built-in words

#### Scenario: Times cannot be saved

- **WHEN** the state folder cannot be written
- **THEN** no request is made, so that a full disk does not cause one every hour

### Requirement: The keyboard uses new words from the next text field

The keyboard's engine process SHALL load the saved words before it answers anything. After a word
update is saved, the keyboard SHALL use it at the latest from the next text field the person goes to,
without restarting IBus or the IBus program. The words SHALL NOT change while a word is being typed, unless
the engine process fails and has to be started again.

#### Scenario: Saved while someone is typing

- **WHEN** a word update is saved while a word is being typed
- **THEN** the suggestions for that word come from the words the keyboard already has

#### Scenario: Next field

- **WHEN** the person then goes to another text field and types a word the update corrects
- **THEN** the corrected word is offered, and the IBus program is still the same process

#### Scenario: Stays in one field

- **WHEN** the person types more words in the same field after a word update is saved, and nothing ended the engine process
- **THEN** the keyboard keeps working with the words it has

#### Scenario: Reset in the same field

- **WHEN** a word update is saved, IBus resets the keyboard in the same field, and the person types a new word
- **THEN** the new words may be used for it

#### Scenario: Unusable saved file

- **WHEN** the saved file is damaged
- **THEN** the engine process starts in time and offers the built-in words

### Requirement: The typing pad is never closed for new words

The pad SHALL load the saved words before it first uses the engine, and SHALL keep them until it is
closed. NepType SHALL NOT close or restart the pad, or change its text, cursor or undo steps, because
of a word update.

#### Scenario: Pad left open with text

- **WHEN** the pad holds text and a word update is saved
- **THEN** the pad, its text and its undo steps stay as they were, with the words it had

#### Scenario: Opened again

- **WHEN** the person closes the pad and opens it again
- **THEN** it uses the saved words

### Requirement: The revision in use can be found out

The engine process and the Python engine client SHALL each report the revision in use. The checking
program SHALL be able to print, without a request, the revision a newly started keyboard would use and
the time of the last successful check.

#### Scenario: Saved but not yet in use

- **WHEN** an engine process uses revision 42 and revision 43 is saved
- **THEN** that process still reports 42, and one started afterwards reports 43

#### Scenario: Pad and keyboard from one package

- **WHEN** the pad and the keyboard's engine process from one package are started with the same saved words
- **THEN** both report the same revision

### Requirement: People are told about the daily check

Where word updates are on, the pad's About text SHALL say that NepType checks neptype.com about once a day for
word fixes and that typed text is not sent. Before a Linux package that checks reaches people, the
privacy policy SHALL say, in English and Nepali, that NepType on Linux makes this check, what the server
receives, including the IP address, and that the keyboard itself never makes the request. No text for
Linux SHALL say that NepType never uses the internet.

#### Scenario: Reading About

- **WHEN** someone opens About in the installed typing pad
- **THEN** the daily check is described there

#### Scenario: About in a checkout

- **WHEN** a developer opens About in a pad that makes no checks
- **THEN** the text does not say that it checks

#### Scenario: Reading the policy

- **WHEN** a Linux package that checks is available and someone reads the policy in either language
- **THEN** it describes the check on Linux and says the server receives the IP address
