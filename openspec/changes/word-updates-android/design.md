# Design

## Context

The rules for files, signatures, revisions, timing and requests are in `word-updates-core`
(called "core" here). "Today" means `origin/main` on 2026-12-30 (5e508c3d), where Android voice
typing and My words have already landed. All code facts and quotes below hold there:

- **One process, plus voice.** The app's screens, `KeyboardDaysJob` and `NepTypeInputMethodService`
  share a process, and Android keeps it alive while NepType is the chosen keyboard. Voice typing
  runs its model in a separate isolated `:voice` process, which has no network and none of the
  app's files.
- **Start.** `NepTypeApplication.onCreate` returns at once in the voice process. Otherwise it loads
  the pack and schedules `KeyboardDaysJob`. The service's `onCreate` then runs a first lookup on a
  background thread.
- **Before the first unlock.** The service is `directBootAware`. The keyboard's settings,
  `KeyboardDays` and `UpdateNotice` are in device-protected storage for that reason.
- **Leaving a field.** `onFinishInputView` settles any half-typed word, so a hidden keyboard
  holds no text of its own. It also closes the "Add word" panel. Learned words and settings are
  written when they change.
- **My words** is in its own device-protected preferences file, `neptype.mywords`. Each change is
  written with `commit()` before the screen says it is saved. `MyWordsActivity` keeps the unsaved
  text of its form in `onSaveInstanceState`.
- **The typing pad** saves its draft 400 ms after an edit and in `onPause`: the Roman text, the mode
  and the spellings the person chose. Every other word is converted again on opening. A failed save shows
  "Draft could not be saved". Undo steps are only in memory. The cursor is not saved: a rebuilt
  pad puts it at the end.
- **`KeyboardDaysJob`** sends keyboard days and dictation notes on the `Analytics` worker thread.
  `onStopJob` does not stop that thread.
- **`AnalyticsTest`** reads the sources in `ime/`, `core/` and `voice/` and fails on network words.

### What happens when the process ends

Checked on 2026-12-30 on an Android 15 emulator, awake or just asleep, with a debug build of
0.1.5. The process was ended from a shell with `kill -9` through `run-as`:

| Case | Result |
| --- | --- |
| Keyboard hidden | Android logged a restart "in 1000ms" and started the process again about 1 s later, without anyone tapping a field |
| Ended again 8 s and 4 s later | Restarts after 4 s and then 16 s: Android waits longer when it happens in quick succession |
| Chosen keyboard | Still NepType |
| Recorded reason | `SIGNALED`, which `Analytics.reportExits` does not count as a crash |
| Memory of the process | about 81 MB in all, 53 MB of it not shared with other processes |

Not tested then: `Process.killProcess` called by the app itself, an end just after a job, and a phone
that is idle or in Doze. "Checked on an emulator" below has those. Still not tested: a release build
restarting, and real phones, above all brands that limit background work (tasks 5.1 and 6.2).

The same emulator calls the phone idle after 31 minutes with the screen off, plus up to 5
minutes. Tapping a field inside that one second was tried, but the test was not valid, so
task 5.4 covers it.

### Checked on an emulator

On 2026-12-30, Android 15, with a debug build that has the test-key engine and a local server:

| Case | Result |
| --- | --- |
| One update | Two requests, `latest.json` and `words-N.txt`, with only `User-Agent: NepType` and Android's own headers |
| Restart by the job | The keyboard's process was back after about 1 s, still the chosen keyboard, reason `SIGNALED`. The job was gone and did not run again |
| Field tapped just after the end | The keyboard opened within about 2 s |
| Before the first unlock | The keyboard opened on the lock screen, and the same process had the saved words after the unlock. Both periodic jobs were scheduled after the reboot, before the unlock |
| Altered, too large, missing or older file, unreadable `latest.json`, no network | The saved words stay in use, no restart is planned |
| Standby bucket rare and restricted, on battery | With Android's own idle signal (`am idle-maintenance`) the restart ran |
| Doze | The restart waited, and ran in the next maintenance window |
| Restart conditions, with a screen lock | Pad, Help, My words form and setup guide open: no restart. Each left with Home: restart. Keyboard open in another app: restart |
| Pad draft, with an update that hides the chosen spelling | Roman text and chosen spelling kept. The word nobody chose got its new spelling. All other saved files were identical |
| Cursor in the middle of the pad | After a restart by the job, the pad offered the suggestions of the same middle word. The exact position inside the word was not read |
| Half-typed word in another app (`Yar` in a contact's Company field) | Same text after the restart |
| My words, saved entry | `jhapu` as खर still came first, while the update put झापु first for that spelling |
| My words, unsaved form opened from Help, both fields filled, left with Home | Same text in both fields when reopened from recent apps after the restart |
| Start of the app, 7 runs each | Median 418 ms with saved words, 422 ms without |
| Memory | About 17 MB more is resident with saved words. All of it is unmodified pages of the dictionary file, which Android can drop. The app's own memory is the same |

The word check itself was started by hand in these runs, so how often Android runs it in each bucket
is still an estimate.

## Goals / Non-Goals

**Goals:** a published fix reaches typing within days, not weeks (see the estimate in decision 3);
typing is never interrupted; no text is lost; the keyboard gains no network code.

**Non-Goals:** changing words in a running engine; a switch, notice or "new words" message; a
separate keyboard process; analytics about word updates.

## Decisions

### 1. A job of its own, on any connection

`app/WordUpdateJob` is a periodic `JobScheduler` job (ID 2, every 6 hours, any network), scheduled
from `NepTypeApplication` in the same way as `KeyboardDaysJob`. `app/WordUpdates` decides whether a
check is due under core's timing rules. When it is not due, the job ends without a request.
`MainActivity.onResume` calls the same check.

- **Every 6 hours, not 24.** A daily job can run just before the 24 hours are over and would then
  lose a day. With 6 hours a check follows within about 30 hours of the last one, if the phone has
  a connection and Android runs the job on time. Most runs only compare two times.
- **After a failure** the job asks to run again, with a backoff that starts at 1 hour.
- **Any network.** Most days the check is one tiny file, and a word update is about 27 KB. Many
  people in Nepal only have mobile data, and "Wi-Fi only" would leave them with known mistakes.
  With Android's Data Saver on, the background job waits for
  Wi-Fi, but opening NepType still checks.
- **Times** of the last success and last failure are in device-protected preferences,
  `neptype.words`, written with `commit()`. A time later than now is ignored, for a failure as
  well as a success. Otherwise a failure noted while the clock was wrong would block checks.
- All checks run on one background thread, so a job and an opened app cannot check at once.

*Alternatives.* Sharing `KeyboardDaysJob`: it belongs to usage counts, runs every 12 hours and has
no retry. Mixing the two would tie word fixes to the analytics switch in code and in people's
minds. `WorkManager`: a new library for what `JobScheduler` does. Only when the app opens: most
people type in other apps and rarely open NepType.

### 2. Files in device-protected storage

The folder is `words` inside `noBackupFilesDir` of `createDeviceProtectedStorageContext()`. The
code confirms core's conclusion: the first lookup in the service's `onCreate` can run before the
first unlock, and normal app storage cannot be read then. The engine would settle on built-in
words and keep them for days. The file holds public word lists, so weaker protection at rest
does not matter, and its signature is checked at each load.

`NepTypeApplication.onCreate` loads the words right after the pack and before anything else. That
is before any service, job or screen starts, so also before the calls that settle the words without an
engine handle, such as the pad's composer, the learned words and My words, which the service loads in its
`onCreate`. A missing folder gives the built-in words.
The words and both jobs come after the line that returns early in the voice process.

### 3. Restart the process once, while the phone is idle

This is how new words get used:

1. `WordUpdates` saves a file and the engine answers "saved". It sets `restartWaiting`, a value
   held only in memory. When the check has ended and no longer counts as running work, it
   schedules `app/WordRestartJob` (ID 3, `setRequiresDeviceIdle`), replacing one that already waits.
2. Android runs that job at an idle time, on the main thread. If `restartWaiting` is not set, it
   ends. Otherwise `RestartGate` checks the conditions in the spec.
3. If any condition fails, the job calls `jobFinished(params, true)`, so Android runs it again
   later while the phone is idle. It needs no network and no other job for that. If Android stops
   the job early, `onStopJob` returns true for the same reason.
4. If all hold, the job reports that it is done. In its `onDestroy`, which follows on the main
   thread, `RestartGate` checks again and `Process.killProcess(Process.myPid())` ends the process. If a
   condition no longer holds there, the job is scheduled again. Android starts the keyboard again, and
   `onCreate` loads the new words.

Ending the process in `onStartJob` was tried first. Android then counted the unfinished job as a
second crashed service, waited 11 s instead of 1 s to bring the keyboard back, and ran the job again.

Why it should be safe:

- **It cannot hit typing.** The last check and the end of the process are one step on the main thread,
  where the keyboard's own callbacks also run. No key press can fall between them.
- **It cannot loop.** `restartWaiting` is set only by a successful save and disappears with the
  process. However the process ended, a restart job in the new one finds it unset and does nothing.
- **It cannot cut off work.** `app/RunningWork` counts work, not jobs. The count goes up just before
  a word check or `Analytics.sendKeyboardNotes` is handed to its worker thread, and goes down once,
  in that worker's `finally`. `onStopJob` does not touch it, because the worker goes on. Ending the
  process while days are being sent could send them twice. For the same reason `KeyboardDays.remove`
  and `VoiceDictationNotes.remove` change from `apply()` to `commit()`: the removal is on disk before
  the count goes down. Both run only on the worker thread.
- **Ending it by signal** is closest to what was tested above, and it skips exit handlers that could crash.
  `exitProcess` was the other way. It would also raise the `normal_exits` count.

The conditions come from:

| Condition | Source |
| --- | --- |
| Screen off | `PowerManager.isInteractive` |
| Keyboard not showing | `core/KeyboardUse`, set in `onStartInputView`, cleared in `onFinishInputView` and `onDestroy` |
| No NepType screen in front | activity callbacks registered in `NepTypeApplication`, see below |
| No unsaved pad text | the result of the last `saveDraft` in `MainActivity`, reset when the pad is destroyed, because its text is gone then |
| No other NepType work | `app/RunningWork` |

The keyboard only writes `KeyboardUse`. It knows nothing about words or restarts.

**"In front" with the screen off.** Turning the screen off also pauses the open screen, so "resumed"
alone would say that nothing is in front. The flag is therefore set in `onActivityResumed` and
cleared in `onActivityPaused` only while `isInteractive` is true, or when that screen is destroyed.
Pressing Home clears it. Locking the phone with NepType open keeps it.
`ActivityManager.getMyMemoryState` was the other way, but the keyboard service and the restart job
itself can raise the process's level and hide the answer.

**The setup guide** follows the same rule as other screens. In the background it does not block a
restart; otherwise someone who pressed Home in the guide and then only used the keyboard would never
get new words. After a restart the guide opens at its starting page again, and the practice text is
gone. Setup progress is saved in preferences and stays. The same happens today when Android ends the
process for memory.

**The cursor in the pad.** `MainActivity` puts the selection in `onSaveInstanceState` and sets it
again after `restoreDraft`, limited to the length of the text. This also keeps it when the phone is
turned.

**How soon new words apply.** The estimate is the second morning after publication: up to about 30
hours until a check, then the next night the phone lies unused. It assumes that Android runs both
jobs on time, which depends on two limits:

- **Doze.** Jobs and network wait for maintenance windows, which come less often the longer the
  phone lies still.
- **Standby buckets.** Android limits jobs and network for apps that are rarely opened, mostly while
  on battery. In the lowest bucket jobs run once a day. Android 13 and later can put an app there after 8
  days without interaction. Nobody has checked which bucket a phone gets where people only type
  with NepType. The emulator showed "active", but only shortly after use.

Tasks 5.6 and 6.2 check both. Publishing needs a website deploy first. There is no upper limit. A
phone that is never idle or never connected keeps its words until its process ends for another
reason, such as a reboot or an app update.

**Cost.** There is still one main process, and its own memory does not grow. The start is the same one
that follows a reboot. In the test it came about a second after the end. In deep sleep it may wait
until the phone wakes, which is not confirmed. Then the first use in the morning opens the keyboard
a moment later than usual.

*Alternatives:*

| Option | Typing | Drafts | Start time and memory | How soon | Verdict |
| --- | --- | --- | --- | --- | --- |
| Do nothing | Safe | Safe | None | Days or weeks | Too slow: the reason for word updates is lost |
| End the process as soon as the keyboard hides | People hide and reopen it within seconds, so they would wait 1 s, or 4 to 16 s if it repeats | Safe | A cold start in daily use | Within a day | Rejected: visible delay |
| End it some minutes after the screen turns off | Mostly safe | Safe | Same | Within a day | Needs our own timer, which stops while the phone sleeps. Android's idle signal does this properly |
| Keyboard in its own process | Safe | Safe from a keyboard restart | About 50 MB more, and a second engine | No sooner: that process also lives for days and still needs the idle restart | Rejected: does not solve the problem. The keyboard and app also share preferences (`KeyboardDays`, `UpdateNotice`), which Android does not support across processes |
| Replace the words in the running engine | Risk of a mix of old and new words | Safe | None | Within a day | Ruled out by core decision 4 |
| End it while idle | Safe | Roman text, cursor and chosen spellings safe. Other words may convert differently, see below. Undo steps lost, which is accepted, see below | None | About two days, an estimate | **Chosen** |

**Converted words in a draft.** The pad's text box holds the Roman text, so that and the cursor do not
depend on the words in use. Core task 3.7 keeps chosen spellings even when the new words no longer
offer them. Joined words such as `chhaina/bhanchu` are the one accepted exception. A word nobody chose may be converted differently. That comes with any new words, after a
reboot or an app update too, so it does not separate the options above. The maintainer accepted it on
2026-12-30 (core decision 12).

**My words.** The list has its own preferences file and does not depend on the words in use, so a
restart keeps every saved entry. Its page counts as a NepType screen, so locking the phone with it open
holds the restart back. In the background it does not, and Android should give the form its unsaved text
back when the person returns, as it does after ending a process for memory. An open "Replace" or "Delete"
question is gone then, and nothing has been changed. Task 5.4 checks the list and the form.

**Undo steps in the pad.** Decided by the maintainer on 2026-12-30: a restart may clear them. It only
matters for someone who left text in the pad, on a night when new words arrived. What is lost is the
text box's own undo history. The engine's undo is not reachable: nothing in the app calls
`Composer.undo()` or `redo()`. The text box's undo seems to need Ctrl+Z on a connected keyboard, which
was not tried. From the code, it is already lost when the phone is turned or Android ends the process
for memory. Waiting instead would hold new words back for weeks for people who keep a draft.

**Undo in the keyboard** is not affected. The keyboard forgets its typing history each time it hides
(`onFinishInputView`), and a restart only happens while it is hidden.

### 4. Fetching stays in `app/`

`WordUpdates` uses `HttpURLConnection`, like `Analytics`, so there is no new library.

- `User-Agent` is set to `NepType`. No other header is set. Android adds gzip and unpacks it.
- `instanceFollowRedirects` is false and only status 200 counts, so every redirect fails. This is
  stricter than core needs and simpler to check.
- No cookie handler is installed anywhere in the app, so none are sent or kept.
- Connecting and reading each time out after 10 s. Reading stops one byte past core's limits,
  counted after unpacking.
- The address is a constant with the engine's compatibility number and the revision it asked for.
- "Refused", "not newer" and "could not be written" all count as failed checks.

`WordUpdates` receives the fetch function, the engine calls and the clock, so unit tests need no
network and no native library.

`AnalyticsTest` gets new forbidden words for `ime/`, `core/` and `voice/`: `openConnection`,
`WordUpdate`, `WordRestart`, `RestartGate` and `JobScheduler`. `killProcess` and `exitProcess` are
forbidden in `ime/` and `core/` only, because `VoiceService` ends its own process. The existing
ones stay. `core/SharedEngine.java` holds the engine calls for words and must avoid
these names. A second test checks that only `Analytics` and `WordUpdates` open a connection
anywhere in the Android sources.

*Alternatives.* `OkHttp` or Cronet: more code to ship for two small requests. Android's
`DownloadManager`: it adds its own headers and leaves the file in shared storage.

### 5. Trying it before a real file exists

The engine that apps ship refuses files signed with the test key, so a full test needs one of:

- A debug app with an engine built with `external-pack` and `checkout-pack`. The pack still comes
  from the asset pack, and by core's rule the test key is accepted. This combination has not been
  built yet. `build-android-engine.py --test-key` writes it
  to a folder that only the debug build reads, so it cannot end up in a release.
- The maintainer's signed trial file (core task 7.3), for the last check on a phone.

One Gradle property, `-Pneptype.wordsServer=<address>`, gives a debug build both the test-key engine
and another address, such as a plain HTTP server on the same computer, which only such a build allows.
Release tasks refuse the property. The release build has `https://neptype.com`
fixed in `build.gradle`, and a check on the release build confirms it.

### 6. Text that becomes untrue

| Where | Today | Proposed |
| --- | --- | --- |
| Comment in `AndroidManifest.xml` | "Only the app uses the network, for anonymous usage counts (Help can turn them off). The keyboard never does: it only notes which days it was used and, for voice typing, ranges such as "4-10 words", and KeyboardDaysJob sends those." | First sentence: "Only the app uses the network: for anonymous usage counts (Help can turn them off) and for a daily check for word fixes on neptype.com." The rest stays, including what it says about the keyboard and voice typing. |
| `platforms/android/README.md`, introduction | "only the app screens send anonymous usage counts to PostHog, and Help has a switch to turn that off" | "Only the app does: it sends anonymous usage counts to PostHog, which Help can turn off, and checks neptype.com about once a day for word fixes." |
| Privacy policy, "Checking for a new version" | "On Android, Google Play does the check and NepType makes no version request of its own." | Still true, but easy to misread next to the new section. "On Android, Google Play checks for new app versions, and NepType does not ask for them itself." The Nepali sentence changes in the same way. |
| Privacy policy, "Service providers and storage" | "Netlify serves this website and its fonts." | "Netlify serves this website, its fonts and the word fixes for the Android app." Nepali: "यो वेबसाइट, फन्ट र Android एपका शब्द सुधार Netlify बाट उपलब्ध हुन्छन्।" |
| Privacy policy, "Reports you send" | "It also includes the platform, typing mode, app version when known, and the time." | "…app version and word list number when known, and the time." Nepali: "…थाहा भएमा एपको संस्करण र शब्द सूचीको नम्बर, र समय पनि राखिन्छ।" |
| Report form (`report-form.mjs`) | Already changed with core | It names the "app and word list versions". No further change. |
| Policy date | December 29, 2026 | The date it is published, in both languages |

The website goes live on its own schedule, so the policy changes are in `legal-pages.mjs` behind
`androidWordUpdatesPublished`, which is false. The commit that prepares the release sets it to true and
sets the policy date.

New privacy policy section, after "Checking for a new version":

> **Checking for word fixes**
> The Android app checks neptype.com about once a day for corrected words and downloads them when
> there are new ones. This happens in the background or when you open the app, and does not depend
> on the analytics setting. The request contains no typed text, no app version and nothing that
> identifies you or your phone. As with any web request, the server receives your IP address. The
> keyboard never makes this request. It only reads the words the app saved on your device.

> **शब्द सुधार आएको छ कि भनेर हेर्ने**
> Android एपले दिनको करिब एक पटक neptype.com मा सच्याइएका शब्द आएका छन् कि छैनन् भनेर हेर्छ र नयाँ भए
> डाउनलोड गर्छ। यो पृष्ठभूमिमा वा एप खोल्दा हुन्छ र एनालिटिक्सको सेटिङमा भर पर्दैन। यो अनुरोधमा लेखेको
> पाठ, एपको संस्करण वा तपाईं र तपाईंको फोन चिनाउने कुनै कुरा हुँदैन। अन्य वेब अनुरोधमा जस्तै सर्भरले
> तपाईंको IP ठेगाना पाउँछ। किबोर्डले यो अनुरोध कहिल्यै गर्दैन। एपले फोनमा राखेका शब्द मात्र पढ्छ।

New line at the end of Help, below the analytics note and apart from it: "NepType checks
neptype.com about once a day for word fixes. What you type is never sent."

**Still true, no change:** "Words you type or say never leave your device" and "Works offline.
Typing and voice typing (Beta) never use the internet" in the setup guide, "What you type or say
never leaves your phone, even with this on" in Help, their versions without voice typing, and the
policy's "Your typing". The root README describes the Mac app and is left to `word-updates-macos`.

**Google Play answers, for the maintainer to submit:**

| Question | Proposed answer |
| --- | --- |
| Data collected or shared | No new data type. The request carries no user data. |
| IP address | Google's help page says an IP address used to work out a location must be declared as location. NepType does not do that. The page does not say how to treat an address that a server merely receives, so the maintainer decides from the live form. |
| Encrypted in transit | Yes, still true: HTTPS only. |
| Store listing | It is not in the repository. Look for "no internet", "no network" or "only for usage counts" and correct it. |

## Risks / Trade-offs

- [Some phone brands block background jobs] → Opening NepType also checks. Task 6.2 tries a phone
  that people in Nepal commonly use.
- [Some brands may not restart the keyboard by themselves] → Android should start it when a field is
  tapped. Task 6.2 checks this before release.
- [Undo steps in the pad are lost] → Accepted by the maintainer, see decision 3.
- [Someone locks the phone with NepType open, then unlocks straight into another app from a
  notification, or the screen goes off just after Home is pressed, before the pause arrives] → NepType still counts as in front, so restarts wait until NepType is next opened or
  its process ends. Nothing is lost.
- [A phone in a dock with a screen saver counts as "screen on"] → The restart waits for another
  idle time.
- [The keyboard could count as showing after the screen turns off] → Then no restart would ever
  happen for that person. Task 5.3 tests turning the screen off with the keyboard open.
- [Loading words adds time to every process start] → Core task 3.6 measures the engine part. Task
  5.5 measures it on Android.
- [Words change overnight without notice] → Intended. A learned word still comes first while the
  engine offers it, and spellings chosen in a saved draft are kept (core decision 12).

## Migration Plan

1. Merge `word-updates-core`. The maintainer commits the public keys and publishes trial revision 1.
2. Merge this change, publish the privacy policy and update the Play answers. All three come before
   the release reaches people.
3. Release Android, and add the release to `engine/data/word-update-releases.json`.
4. Publish a real fix and see it arrive on a phone. Then start the other platforms.

To undo, release an Android version without the two new jobs. To stop the effect of a bad word
update without a release, publish a higher revision, as core describes.
