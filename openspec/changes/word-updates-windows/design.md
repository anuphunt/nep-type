# Design

## Context

The rules for files, signatures, revisions, timing and requests are in `word-updates-core` (called
"core" here). "Today" means `origin/main` on 2026-12-30 (5e508c3d). These facts come from reading the
code there; nothing was run on Windows for this design.

- **Two programs use the engine.** The typing pad `NepType.exe`, and the keyboard DLL, which Windows
  loads into every app where the person types with it (`NepTypeTsf.dll` in 64-bit apps,
  `NepTypeTsf32.dll` in 32-bit ones). Each loads the engine DLL beside it.
- **The keyboard frees the engine.** `Deactivate` in `tsf/live_service.cpp` releases `learned_`,
  `engine_` and `digit_defaults_`, which are all its references to the DLL. There is one text service
  for each UI thread, so the DLL leaves an app only when every such thread has let go.
- **There is a second loader.** `NepaliDigitsDefaults` loads the DLL and sends a query of its own. The
  keyboard and the pad's worker create one after their `Engine`. The pad's `nepaliDigits()` creates one
  on a separate thread when a menu opens before the worker is ready, so it can come first.
- **Start with Windows.** The first time a release pad is opened, it adds itself to the account's
  sign-in programs with `--background`. That copy has no window and does not load the engine until the
  pad is opened. It exists so that the daily app update check runs for people who only use the
  keyboard.
- **App updates.** WinSparkle, loaded at run time by the pad, checks a feed once a day. Its settings
  are in `HKCU\Software\NepType\Updates`, and "Check for updates automatically" turns it off.
- **The pad saves only text and mode.** Spellings chosen in it live in the engine's document, in
  memory. A background pad that is closed only hides, so they are still there when it is shown again.
- **No network in the keyboard.** `installer/verify.ps1` fails if the pad, the engine, the setup helper
  or a keyboard DLL is linked to a network library, and `windows-appcast.test.mjs` fails if keyboard
  sources mention one.

## Goals / Non-Goals

**Goals:** a published fix reaches apps opened about a day later; typing is never interrupted or
delayed by a check; nothing a person can see is lost; no other account and no sandboxed app can change the
words; the keyboard gains no network code.

**Non-Goals:** changing words in a running engine; restarting other people's apps; a setting, notice
or "new words" message; My words on Windows; changing how app updates work.

## Decisions

### 1. The pad checks, never the keyboard

`NepType.exe` makes every request. It is the program that already stays running for updates, and it
runs as the signed-in person without administrator rights.

- **When.** Once when the pad is opened with a window. In a background start, 2 minutes after it
  starts, so the network has time to come up. In both, a timer then looks every 30 minutes whether a
  check is due under core's rules. Most of these only compare two times. While the pad runs, a check
  therefore follows within about 24.5 hours of the last successful one, and within 60 to 90 minutes
  of a failed one. After sleep, the timer catches up. CMake options can shorten the 2 and 30 minutes in a
  test build; packaging fails if they were changed.
- **How.** On a background thread, one check at a time. The window thread never waits for it, and it
  is not waited for when the pad quits, because the installer gives a hidden pad only 5 seconds to
  leave. Ending it is safe at any point: core's save is all or nothing.
- **Times** are `LastSuccess` and `LastFailure` in `HKCU\Software\NepType\Words`, read again at each look.

This reaches people who only use the keyboard if the pad was opened once and "Start with Windows" was
left on. It is the same reach as app updates today. The maintainer accepted that others get no checks, see Maintainer Decisions.

*Alternatives.* The keyboard checks: forbidden by core, and it would make requests from inside other
people's apps. The setup helper or voice helper: they run rarely, or only for voice typing.

### 2. Beside the app updater, not inside it

| | App updates | Word updates |
| --- | --- | --- |
| Code | WinSparkle | `include/word_updates.h` and the engine |
| Key | `installer/update-public-key.txt`, built into the pad | `engine/data/word-update-keys.txt`, built into the engine |
| Saved state | `HKCU\Software\NepType\Updates` | `HKCU\Software\NepType\Words` |
| Can be turned off | Yes | No |
| Needs WinSparkle.dll | Yes | No |

Both are compiled in only with `NEPTYPE_ENABLE_UPDATES`, so developer builds make no request. If
WinSparkle is missing or turned off, word checks go on.

*Alternative.* Fetching words through WinSparkle: it handles installers, sends its own headers and
follows its own switch.

### 3. WinHTTP, loaded when it is needed

`word_updates.h` loads `winhttp.dll` from the Windows system folder with `LoadLibraryExW` and
`LOAD_LIBRARY_SEARCH_SYSTEM32`. The pad then still has no network library among its static imports, and
`verify.ps1` keeps its check unchanged.

- The agent is `NepType`. Cookies, redirects and automatic sign-in are turned off with
  `WINHTTP_OPTION_DISABLE_FEATURE`, so every redirect fails. This is stricter than core needs.
- The Windows proxy settings are used. A proxy that asks for a password makes the check fail.
- Certificate checks are never relaxed.
- WinHTTP asks for compression and unpacks it. If a Windows version refuses that option, the request
  goes out without compression.
- Only status 200 counts. Each step times out after 10 seconds and a whole check after 2 minutes. Reading stops
  one byte past core's limits, counted after unpacking.
- The address is built from a constant, the engine's compatibility number and the revision it asked
  for. A CMake option can point a test build at a local server; packaging fails if it was changed.

A small class loads the engine DLL only for `neptype_words_compatibility`, `neptype_words_wanted` and
`neptype_words_save`, and frees it after the check. It needs no pack and creates no engine, so the
background pad stays light. None of the three settles the words in use.

"Refused", "not newer" and "could not be written" all count as failed checks.

*Alternatives.* A separate download program: another process to sign, update and explain. Linking
WinHTTP, also as a delay-load: `dumpbin` lists both, so the installer's check would have to be
weakened. WinINet: it shares the browser's cookies and cache.

### 4. One folder for each Windows account

The file is `%LOCALAPPDATA%\NepType\words\words.txt` of the signed-in account. The pad and the keyboard
find it through one shared header, `include/words_folder.h`, which asks
`SHGetKnownFolderPath(FOLDERID_LocalAppData)` with flags `KF_FLAG_DONT_VERIFY` and `0x00010000`. In a
sandboxed app that second flag asks for the real folder instead of the app's private one. The
environment variable is not used, because sandboxed apps get a different value. The path is the same in 32-bit and 64-bit apps.
If Windows gives no path, the built-in words are used.

Who can read it:

| App | Result |
| --- | --- |
| Normal app, 32-bit or 64-bit | Reads it |
| Elevated app of the same account | Reads it |
| App run with another account, such as a separate administrator | Looks in that account's folder, which normally has no words, so it uses the built-in ones |
| Low-integrity process, such as some browser parts | Should read it: Windows blocks only writing upwards by default |
| Sandboxed app (AppContainer), such as Store apps | Reads it only because of the permission below |
| Windows sign-in screen | The keyboard already refuses to run there |

Before each save, the pad creates `words` if needed and makes sure that "ALL APPLICATION PACKAGES"
(S-1-15-2-1) and "ALL RESTRICTED APPLICATION PACKAGES" (S-1-15-2-2) may read it, with permission that files inside inherit.
It is given on `words` only, never on `NepType`, which holds drafts and learned words. The lists are
public, so reading them reveals nothing. If the permission cannot be set, the file is still saved and sandboxed apps use the built-in words.

**Can another program use the file to break typing?**

- Another account or a sandboxed app cannot change it. A low-integrity process cannot either.
- A normal program run by the same person can delete it, damage it, or put back an older file that
  NepType signed. The engine then uses the built-in words or those older ones. It never uses words
  NepType did not sign. Such a program can already change that person's other files and settings.
- That program could also hold the file open so that reading it waits or fails. A failure gives the
  built-in words. A wait would delay the keyboard's start in an app, as described in the risks.

*Alternatives.* `ProgramData`: one copy for everyone, but other accounts could write there, or the pad
would need administrator rights. The keyboard's folder in Program Files: needs administrator rights
for every fix. The registry: the engine takes a folder, and the file is 146 KB.

### 5. Every loader gets the folder

A late load changes nothing, so each place that loads the engine passes the folder:

| Place | Loader |
| --- | --- |
| Keyboard, `ActivateEx` | `Engine`, then `NepaliDigitsDefaults` |
| Pad worker | `Engine`, then `NepaliDigitsDefaults` |
| Pad `nepaliDigits()` thread | `NepaliDigitsDefaults`, possibly first |

Core gives both classes the folder and the right order. Only the three functions in decision 3 are
called without it.

### 6. When saved words start to apply

Words are fixed while the engine DLL stays loaded in a process (core decision 4). So:

| Situation | New words |
| --- | --- |
| An app opened after the save | At once |
| An app that was open, keyboard switched away and back | At once, if no other thread in that app still holds the engine |
| An app that was open and simply stays open | Not until it is reopened. There is no upper limit |
| The pad, opened after the save | At once |
| The background pad, hidden with no text | The next time it is shown |
| The background pad, hidden with text | When it quits, normally at sign-out |

**How soon.** For a newly opened app, about a day after publication, if the PC is on, online, and the pad is running.
This is an estimate. Many people leave a browser or Word open for days, and Explorer runs until
sign-out, so for them it can be days longer.

**Two apps can differ.** An app opened before the save and one opened after it can suggest different
first spellings for the same word until the older one is reopened. The same happens today after an
app update, because open apps keep the old keyboard DLL. Learned words are shared and still come first in both, as
long as each engine offers them.

**Switching away and back.** The code frees the engine in `Deactivate`. Microsoft's documentation does
not say that Win+Space always calls it on every thread, so the native test proves only the DLL's own
part, and a manual row checks real apps. People are not told to do this.

**The pad.** When a check has saved words, or the background pad is hidden, the pad drops its worker if all of these hold: the
revision the worker reports is lower than the last one this pad saved, the window is hidden, the editor is empty and the
practice screen is closed. A worker that has not yet reported its revision and its digits default stays. The next opening starts it again, as after sign-in. An empty document has no chosen
spellings, and learned words are already on disk, so nothing is lost. With text in the editor the
worker stays, because dropping it would lose the spellings chosen in that text. The window's own undo steps are not touched.
If another part of the pad still holds the DLL when the engine starts again, the new worker reports the older
revision, so the next time the pad is hidden and empty it is dropped again.

Before it drops the worker, the pad copies the worker's All Nepali digits default into `allNepaliDigitsDefault`.
Otherwise the notification-area menu would show "Nepali digits" as off until a thread had asked the
engine again, and clicking it could save the opposite of what the person meant.

*Alternatives.* Replacing words in a running engine: ruled out by core. Reloading the keyboard's
engine when the person moves to another text field: see Maintainer Decisions. Asking people to restart
apps: a notice, which this feature does not have.

### 7. The revision in word reports

Only the pad and its notification-area menu open the report form. The keyboard has no report link. `link()`
in `report_link.hpp` gets the revision as `words`:

- A word is filled in: the revision the pad's engine uses, asked on the worker's thread after its
  engine has loaded. A saved but unused revision is never sent.
- The empty form: no revision. The word may have gone wrong in any app, and that app may use another
  revision, so a number would mislead.

### 8. Text that becomes untrue

| Where | Today | Proposed |
| --- | --- | --- |
| More menu, below the update items | Nothing about words | A greyed line: "Word fixes are checked at neptype.com about once a day". Shown in release builds, also when automatic app updates are off |
| `installer/preview.txt`, also installed as the README | "…so it can check for updates to the pad and keyboard once a day." | "…so it can check neptype.com about once a day for updates to the pad and keyboard, and for word fixes. The word check runs whenever NepType is running, and "Check for updates automatically" does not turn it off. What you type is never sent." The next sentence begins "Turn Start with Windows off from…", so that it does not seem to turn off the word check |
| `installer/preview.txt`, files that stay | "Drafts, spelling preferences and pad mode stay in the user's LocalAppData/NepType folder" | "Drafts, spelling preferences, pad mode and downloaded word fixes stay…" |
| Comments in `start_with_windows.hpp`, `verify.ps1` and `CMakeLists.txt` | Only app updates and WinSparkle | Word checks and WinHTTP as well |
| Privacy policy, "Service providers and storage" | "Netlify serves this website and its fonts." | "Netlify serves this website, its fonts and word fixes for the NepType apps." Nepali: "यो वेबसाइट, फन्ट र NepType एपका शब्द सुधार Netlify बाट उपलब्ध हुन्छन्।" |
| Privacy policy, "Reports you send" | "app version when known" | "app version and word list number when known". Nepali: "थाहा भएमा एपको संस्करण र शब्द सूचीको नम्बर" |
| Report form | "with the app version, platform and typing mode" | "with the app version, word list number, platform and typing mode". Nepali: "एपको संस्करण, शब्द सूचीको नम्बर, प्लेटफर्म र लेखाइको मोड" |
| Policy date | December 29, 2026 | The date it is published, in both languages |

`word-updates-android` proposes the same report text and a section "Checking for word fixes". If it
landed first, only the Windows paragraph is added and the Netlify sentence is widened. If not, this
change adds the section with the Windows paragraph.

> **Checking for word fixes**
> On Windows, NepType checks neptype.com about once a day for corrected words and downloads them when
> there are new ones. This happens while NepType is open or waiting in the notification area. Turning off
> "Check for updates automatically" does not stop it. The request contains no typed text, no app version
> and nothing that identifies you or your PC. As with any web request, the server receives your IP
> address. The keyboard never makes this request. It only reads the words NepType saved on your PC.

> **शब्द सुधार आएको छ कि भनेर हेर्ने**
> Windows मा NepType ले दिनको करिब एक पटक neptype.com मा सच्याइएका शब्द आएका छन् कि छैनन् भनेर हेर्छ र
> नयाँ भए डाउनलोड गर्छ। NepType खुला हुँदा वा टास्कबारको नोटिफिकेसन एरियामा चलिरहेको बेला यो हुन्छ।
> “Check for updates automatically” बन्द गरे पनि यो रोकिँदैन। यो अनुरोधमा लेखेको पाठ, एपको संस्करण वा
> तपाईं र तपाईंको कम्प्युटर चिनाउने कुनै कुरा हुँदैन। अन्य वेब अनुरोधमा जस्तै सर्भरले तपाईंको IP ठेगाना
> पाउँछ। किबोर्डले यो अनुरोध कहिल्यै गर्दैन। NepType ले कम्प्युटरमा राखेका शब्द मात्र पढ्छ।

**Still true, no change:** the policy's "The Mac and Windows apps" ("process text offline without
accounts or telemetry"), the website's "The Mac app and Windows preview work offline", the
notification "It stays here to keep the NepType keyboard up to date", and the Windows README's
"typing uses no … network service". Windows has no Help screen. A line about the daily word check in
`platforms/windows/README.md` is useful but optional, and needs the maintainer's approval by name.

### 9. Testing without a Windows PC

The project has no Windows PC, so CI does most of the checking. A new job, `words`, runs after
`package` and uses its build. It builds the 64-bit and 32-bit engines with `external-pack` and
`checkout-pack`, which accept the test key. Its output is never uploaded for release or packaged. An engine with both
features has not been built before. It also builds a pad that uses a local server and shorter waits, to prove that
the real program checks when it opens and goes on checking.

CI can prove: checking, saving, permissions, loading in 32-bit, elevated, low-integrity and sandboxed
processes, and the engine being freed and loaded again in a test host. It cannot prove how real apps
such as Word, a Store app or a browser behave, or when Windows calls `Deactivate`. Those stay
unverified until someone tries them (see Maintainer Decisions).

The keyboard uses the real account's folder, not a test setting, so these tests run only on CI's
throwaway accounts. `verify.ps1`, and `verify-voice.ps1` on the `voice` job's own machine, set `LastSuccess` before the shipped pad
first starts, so CI does not call neptype.com.

## Risks / Trade-offs

- [Apps left open keep old words for days] → Accepted, see Maintainer Decisions. No text
  promises when words change.
- [The pad never runs, so no checks] → Typing works with the built-in words, and an app update brings
  newer ones. Accepted, see Maintainer Decisions.
- [Loading the file adds time when an app starts the keyboard, on the app's own thread] → Core task 3.6 measures the engine part, and task
  5.6 measures it here in 32-bit and 64-bit.
- [A program holds the file so that opening it waits] → It must already run as the same person. The
  pack is read the same way today, from a folder such a program cannot write to, so this exposure is slightly larger. Not
  prevented.
- [Security software blocks the pad's request or the saved file] → The check fails quietly and the
  built-in words are used.
- [neptype.com sees the IP address] → As in core. The privacy policy says so.
- [A company PC blocks unknown requests or uses a proxy with a password] → Built-in words.
- [Roaming or redirected profiles] → `LocalAppData` does not roam, so each PC downloads its own copy.

## Migration Plan

1. `word-updates-core` is merged, the public keys are committed, and Android and iPhone have shown that
   the path works.
2. Merge this change. Publish the privacy policy before the release reaches people.
3. Release Windows and add the release to `engine/data/word-update-releases.json`.
4. Publish a real fix and ask someone with a Windows PC to confirm that it arrives.

To undo, release a pad without the checks; the saved file then stays in use until a release has a higher built-in
revision. To stop the effect of a bad word update without a release, publish a higher revision, as
core describes.

## Maintainer Decisions

Decided on 2026-12-30.

1. **People whose pad never runs get no word checks.** Someone who never opened the pad, turned off "Start with
   Windows" or quit NepType gets no app updates today either. Not chosen: a daily scheduled task, which works around
   their choice to turn "Start with Windows" off. Having the installer open the pad once would also help app
   updates, but it changes setup and is not part of this change.
2. **Apps left open keep their words** until they are reopened, or the engine unloads on a keyboard switch. Not
   chosen: loading the engine again when the person moves to another text field. It works only if every thread in
   the app does so together, adds a short pause while typing starts, and is hard to test without a Windows PC. Look at
   it again if reports show old revisions long after a fix.
3. **The release does not wait for a hands-on test.** It needs the automated checks to pass, and the manual rows are
   recorded as "NOT RUN" until someone has tried them. A failure ends in the built-in words, and the CI checks cover
   the parts that could stop typing.
