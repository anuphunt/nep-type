# Design

## Context

The rules for files, signatures, revisions, timing and requests are in `word-updates-core` (called
"core" here). "Today" means `origin/main` on 2026-12-30 (5e508c3d). From the code:

- **No package.** `platforms/linux` is a research prototype. `prepare_preview.py` makes a zip with sources
  only, and the README does not allow giving anything out. There is no deb, rpm, Flatpak, Snap, systemd
  unit or sandbox. The unfinished `voice-typing-linux` change plans a `.deb` for Ubuntu 22.04 and newer.
  It waits for a NepType `.deb` that no change describes yet.
- **The typing pad** (`app.py`, GTK 4) loads `libNepTypeEngine.so` in its own process, on its worker
  thread, at the first lookup. One pad runs per user: opening it again shows the same window. It saves no
  text, so its text and undo steps exist only in memory.
- **The IBus program** (`neptype_ibus`) runs from login to logout. It never loads the engine library. It
  asks `neptype-conformance`, a Rust program with the engine inside, over JSON lines.
- **That engine process is short-lived.** `CandidateWorker` starts it for the first lookup. Focus-in,
  focus-out, reset, disable and a switch to a protected field all call `_forget_policy`. This closes the
  worker and ends its engine process. The next lookup starts a new one, in the next field or, after a reset,
  in the same one.
- **Time limits.** The bridge waits 0.25 s for each answer. After a failure it waits a second before it
  starts the engine again.
- Settings are in `$XDG_CONFIG_HOME/neptype/settings.json`, written by a temporary file and a rename.
- Linux has no learned words, My words, "Wrong word?" link, analytics or version number.

Nobody has run the IBus program in a real IBus session. What this design says about IBus comes from the
code and its tests with a mock host.

## Goals / Non-Goals

**Goals:** a published fix reaches an installed keyboard within about a day; nothing is restarted or
closed; the keyboard gains no network code; developers' own words are never replaced.

**Non-Goals:** the package; an IBus keyboard ready for daily use; changing words in a running engine; a
switch or notice; Flatpak or Snap; a check for people without systemd who never open the pad.

## Decisions

### 1. A separate program makes the check

`platforms/linux/neptype_words/` is a Python program that makes at most one check and ends. Only it has
network code. The systemd timer and the pad both start it.

A run does this:

1. If word updates are off (decision 5), or an installed copy runs for a system account (decision 2),
   end. Then read the two saved times. If no check is due, end. This comes before the engine library is
   loaded, so most runs do very little.
2. Take a lock (`flock` on a file in the state folder). If another run has it, end. Read the times again.
3. If `Gio.NetworkMonitor` says there is no connection, wait up to 5 minutes for one, then end. No request
   was made, so nothing is noted as failed.
4. Note a failure at the current time. If that cannot be written, end without a request.
5. Set a 2 minute limit for the rest: `signal.alarm`, with a handler that raises an error in Python. Fetch `latest.json`, ask `neptype_words_wanted`,
   fetch the word file if needed and give it to `neptype_words_save`.
6. On success, replace the note with the time of the success. On any failure, the limit included, write the
   failure again with the time it ended, so the hour counts from there.

The note in step 4 is for a run that is stopped or crashes: the next one then waits an hour from that note.
Step 3 matters for laptops: after sleep the timer runs before Wi-Fi is back.

*Alternatives.* **In the IBus program**, or started by it: breaks the promise that the keyboard has no part
in the request. **Only in the pad:** people who only use the keyboard would never get new words. **A system
service or package hook:** needs administrator rights and one folder for all users, and a check during
installation says nothing about later days. **The desktop's own update tools:** they update packages,
which is the wait this change avoids.

### 2. A systemd user timer, every hour

`platforms/linux/systemd/neptype-words.timer`: `OnCalendar=hourly`, `Persistent=true`,
`RandomizedDelaySec=30min`. It starts `neptype-words.service`, `Type=oneshot`, with low priority.

- **Hourly, not daily.** The program itself decides whether 24 hours have passed. A computer that is only on
  for an hour or two a day still gets its check. An hourly run normally reads one small file and ends.
- **Calendar times, not "6 hours after the last run"**, which counts only time awake. systemd's manual says
  that a calendar timer that passed during sleep runs once after waking. `Persistent=true` does the same
  after the computer was off.
- **Not for system accounts.** The login screen's account can have a user manager too. The program ends
  there: user ID below 1000, or 60578 to 60705, which systemd reserves for login screens. GDM 49 and
  newer use such changing accounts, and `ConditionUser=@system` in the unit would not cover them. The rule applies only to an
  installed copy, because Mac developers have user IDs below 1000.
- **No sandbox options** in the service. In user units they need kernel features that some distributions
  restrict, and a refused option would stop every check without notice.
- The package enables the timer for all users. `dh_installsystemduser` is the likely tool. Its manual does not say
  whether sessions that are already open get the timer, so it may start only at the next login. Opening
  the pad covers the time until then.

**Without systemd** the pad is the only trigger. The one planned package is for Ubuntu, which has systemd.
The same `.deb` might install on a relative without it. Someone there who never opens the pad keeps the
words of the installed version, as today. A later package for such a system can start the same program from
its own scheduler.

### 3. The pad starts the same program

When the window opens or becomes active, the pad reads the saved times. If a check is due, it starts the
program with `Gio.Subprocess`, without waiting for it, and never more than one at a time. The program
goes on if the pad is closed. The rule for "due" is in `neptype_words/schedule.py`, which has no network code,
so the pad and the program share it.

New words saved by that check are used the next time the pad is opened.

### 4. Folders and permissions

| What | Where |
| --- | --- |
| Words | `$XDG_DATA_HOME/neptype/words/words.txt`, by default `~/.local/share/neptype/words/words.txt` |
| Times and lock | `$XDG_STATE_HOME/neptype/words-check.json` and `words-check.lock`, by default in `~/.local/state/neptype` |

The program creates missing folders with permission 0700 and leaves existing ones as they are, as the XDG
specification asks. The words are public and their signature is checked at each load, so the folder protects
nothing secret. The cache folder was rejected: cleaning tools empty it, and the keyboard would silently go
back to older words.

The home folder is readable whenever a user's keyboard runs, so there is no "before the first unlock" case
as on Android. At the login screen the built-in words are used.

`settings.words_folder()` gives the folder to the pad, the bridge and the program. An XDG variable set only in a terminal's
start-up file is not seen by the timer. Then the timer saves in one folder and a pad started from
that terminal reads another. The pad has the built-in words or makes its own check. `settings.json` has the same
limit today.

**Packages that do not exist.** In a Flatpak or Snap the data folder belongs to the sandbox and a user
timer cannot be installed. IBus also runs outside it. A change that adds such a package must decide this
again.

### 5. On only in an installed package

A package build puts an empty file named `packaged` beside `settings.py`.

- **With it:** `words_folder()` is the folder above and the server is `https://neptype.com`. Environment
  variables cannot change the server.
- **Without it:** `words_folder()` is `None`, so nothing is loaded, checked or said in About. With
  `NEPTYPE_WORDS_DIR` set to an absolute path, word updates are on in that folder, times and lock are kept there too, and
  `NEPTYPE_WORDS_SERVER` may name another server, such as one on the same computer.

Without this rule, a developer who fixes a word and opens the pad would see the words of a newer saved
update in place of their own list. Checkouts would also start making requests, which nobody expects from
them. The preview zip uses a fixed list of files, so it never contains `packaged`.

### 6. The keyboard's engine process loads the words

The bridge starts `neptype-conformance --words <folder>` when `words_folder()` gives one. The program calls the engine's load
function, the one behind `neptype_words_load`, before it reads its first request. So the load comes before
every operation, including `create`, whose answer already contains suggestions. The words cannot be loaded
too late.

- **An argument, not an environment variable.** The bridge passes on only five named variables, and a test
  checks that. The present program ignores arguments, so a newer bridge also works with an older engine
  program, which then uses its built-in words.
- `words_revision` is a new operation that returns the revision in use. It changes no existing answer.
- The dictation worker planned in `voice-typing-linux` starts its engine process through the same bridge,
  so it gets the words too.

**When new words apply.** The IBus program stays open until logout, but it holds no words. The next field starts
a new engine process, which loads what is saved. An IBus reset drops the word being typed and ends the engine process
too, so the next word can have the new words even in the same field. No restart, idle rule or timer is needed, and a
word being typed keeps its engine process. The exception is an engine process that fails in the middle of a word, which is
started again as today and may then have the new words. The typed Roman word is kept in the IBus program.

This depends on ending the engine process with each field. The README calls that a cautious choice of the
prototype. A later change that keeps the process open for longer must end it between two fields when newer
words are saved. The "next text field" requirement and its test hold it to that.

**Start time.** The load happens inside the 0.25 s limit of `create`. The engine program built from an older checkout
was timed on 2026-12-30 on the maintainer's Mac, which was busy: `create` took 3 ms (median of 11 starts,
14 ms at most) and 101 ms on the very first start. The first suggestions took another 43 ms, 89 ms on the very
first start. Checking and reading a 146 KB file should add little, but this was not measured, and there are no
Linux figures. Task 2.4 measures it.

### 7. The pad loads the words once

The pad passes `words_folder()` to the Python `Engine`, whose constructor loads the words before it creates
the engine (core task 3.2). Nothing in the pad uses the engine before that. The library stays loaded until the
pad ends, so a pad left open for a week keeps its words for a week. Closing it would lose the
person's text, and offering a restart would be a notice that nobody asked for.

### 8. Python calls and versions

The program needs `neptype_words_compatibility`, `neptype_words_wanted`, `neptype_words_save`,
`neptype_words_load` and `neptype_words_revision` without creating an `Engine`, which would build the
dictionaries for nothing. Core task 3.2 adds Python wrappers for them. Task 1.2 adds what is missing if they
only work through `Engine`.

| Case | Result |
| --- | --- |
| Installed engine older than the saved file, same compatibility | The saved words are used |
| Installed engine has the same or a newer revision built in | Built-in words. The old file stays until a newer one replaces it |
| Different compatibility number | Built-in words. The next check looks in the folder for the engine's own number |
| Library without the word functions | The program ends without a request |
| Package upgraded while the keyboard runs | The next field starts the new engine program, which chooses again |
| Package removed | The files in the home folder stay. A later installation checks them like any other saved file |

The pad's library and the keyboard's engine program must come from the same build. The package check
compares their revision and compatibility number.

### 9. Requests

`neptype_words/fetch.py` uses Python's `urllib.request` with an opener of its own.

- Headers: `User-Agent: NepType` and `Accept-Encoding: gzip`, plus what HTTP needs. `urllib` does not unpack
  gzip, so the program does, with `zlib` and a limit. Without gzip each update would be about 146 KB, not 27 KB.
- Reading stops one byte past core's limits, both for what arrives and for what is unpacked.
- Every redirect is refused and only status 200 counts. This is stricter than core needs.
- No cookie handler is added. Each network step times out after 10 s, within the 2 minute limit.
- Certificates are checked with the system's list.
- Proxy variables such as `https_proxy` are used if set. A proxy set only in the desktop's settings
  is probably not seen. On a network that needs it the check fails quietly.

*Alternative.* libsoup would unpack gzip and read the desktop's proxy, but adds a dependency for two
small requests.

### 10. How soon a fix arrives

For someone who is logged in and online: up to 24 hours until a check is due, then up to about an hour and a half until the
timer runs. The keyboard uses the words from the next text field, the pad from its next start. This is an
estimate from the timer's settings, not a measurement. There is no upper limit for a computer that is off or offline.

### 11. Text

| Where | Today | Proposed |
| --- | --- | --- |
| Pad, About, only where word updates are on | "This typing pad uses the shared offline Swift engine and canonical dictionaries. No IBus input source is installed or enabled." | Add: "NepType checks neptype.com about once a day for word fixes. What you type is never sent." If `voice-typing-linux` has replaced this dialog with `Settings and help`, the line goes there. |
| Privacy policy, "Checking for word fixes" | Written by the first platform that ships | Add the Linux sentences below |
| Privacy policy, "Service providers and storage" | Android adds "and the word fixes for the Android app" | Add Linux to the apps it names, in both languages |
| Policy date | | The date it is published |

> On Linux, a small NepType program makes this check in the background or when you use the typing pad. The
> request contains no typed text, no app version and nothing that identifies you or your computer. As with any web request, the
> server receives your IP address. The keyboard never makes this request. It only reads the words saved on
> your computer.

> Linux मा NepType को एउटा सानो प्रोग्रामले पृष्ठभूमिमा वा टाइपिङ प्याड चलाउँदा यो जाँच गर्छ। यो अनुरोधमा
> लेखेको पाठ, एपको संस्करण वा तपाईं र तपाईंको कम्प्युटर चिनाउने कुनै कुरा हुँदैन। अन्य वेब अनुरोधमा जस्तै
> सर्भरले तपाईंको IP ठेगाना पाउँछ। किबोर्डले यो अनुरोध कहिल्यै गर्दैन। कम्प्युटरमा राखिएका शब्द मात्र पढ्छ।

**Still true, no change:** the pad's "Local · Shared offline engine", which is about typing; "optional offline
candidates" in the IBus descriptor; and the website's Linux texts, which say only that no package is available. The
Linux README does not mention network use, so nothing there becomes untrue. A short section on the check needs
the maintainer's approval by name. "There are no … network requests" in the root README is about the Mac app and
belongs to `word-updates-macos`. The package's description and store text do not exist yet and must follow
the last requirement in the spec.

### 12. Trying it before a package exists

`cargo build --release --features checkout-pack` gives an engine library and program that accept core's test
key. It is built in its own folder, `engine/target/test-key`, so it never replaces the normal build, which
must refuse that key. The tests find it through `NEPTYPE_TEST_KEY_CORE` and `NEPTYPE_TEST_KEY_LIBRARY`. CI and
`verify-local.sh` build it and set `NEPTYPE_REQUIRE_TEST_KEY=1`, which makes a missing one a failure, not a skipped
test. With `NEPTYPE_WORDS_DIR` and a local `NEPTYPE_WORDS_SERVER` the whole path runs from a checkout. A package is
built without that feature, and the package check confirms that it refuses a file signed with the test key.

## Risks / Trade-offs

- [Nothing here reaches anyone until a package exists] → It is built with the first package, see Maintainer Decisions.
- [Without systemd, people who only use the keyboard get no updates] → Accepted, see decision 2.
- [The timer is not enabled, or a distribution turns user timers off] → The pad still checks. `--status` prints
  the last check, so a tester can see it.
- [Loading makes the engine program miss the 0.25 s limit on a slow computer] → Suggestions would be missing for a
  second and might fail again. Task 2.4 measures it, and the README's list of Linux checks already
  includes engine start-up.
- [A later change keeps the engine process open] → The "next text field" test fails, see decision 6.
- [Words change without notice] → Intended, as on every platform.

## Migration Plan

1. `word-updates-core` is merged and the public keys are committed.
2. Work starts together with the change that creates the first Linux package. Merge the code (task groups 1 to 3)
   first. Without `packaged` nothing changes for anyone.
3. The package change adds task group 4 and the privacy text, and adds the release to
   `engine/data/word-update-releases.json`.

To undo, release a package without the timer and the `packaged` file. The keyboard and pad then use their built-in
words. To stop a bad word update without a release, publish a higher revision, as core describes.

## Maintainer Decisions

Decided on 2026-12-30.

1. **This is built with the first Linux package.** Nobody can receive it earlier, nothing sits unused, and it can be
   tested on a real system. Not chosen: building task groups 1 to 3 now, switched off.
2. **The "Wrong word?" link for Linux is a change of its own,** which also adds the revision to reports. Until then a
   tester can read the revision with `--status`. The keyboard needs its own design for it, because IBus menus cannot
   tell which word is meant.
