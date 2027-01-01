# Design

## Context

The rules for files, signatures, revisions, timing and requests are in `word-updates-core` (called
"core" here). "Today" means `origin/main` on 2026-12-30 (5e508c3d). The code facts below hold there.
"iPhone" includes iPad.

- **Two programs.** The keyboard is an extension with its own process. The app and the keyboard each
  hold their own copy of the engine library and its words. They share an App Group, a keychain group and
  the dictionary pack in the app bundle.
- **First engine call.** `RustEngine.ready` (`GeneratedAliasIndex.swift`) loads the pack once, on first use.
  In the keyboard, that first use is the initial value of `convertedSession`, a stored property of
  `KeyboardViewController`. It runs before `init` finishes and before `viewDidLoad`. In the app it is
  `composer = Composer()` in `WelcomeViewController`, also a stored property.
- **Shared storage.** Without Full Access the keyboard may read the App Group and not write to it.
  Apple says so ([open access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard)),
  and `UpdateNotice` and My words are built on it. This session did not try it on a phone.
- **The app's background use** is `audio`, for a voice session. The app has no background task that iOS
  schedules, so today it is started mostly by the person.
- **The typing pad** saves its draft 0.4 s after an edit and when the app goes to the background: Roman
  text, mode and chosen spellings. The draft file has complete protection, so it cannot be read while the
  phone is locked. My words, by contrast, can be read after the first unlock.
- **`UpdateCheck`** asks Apple for the newest app version when the app opens or comes back. After a failure it tries
  again on the next return, without a waiting time.
- **Keyboard guards.** `scripts/check-ios-voice.py` fails on network code in the keyboard's sources and on
  network symbols in its program. It also requires `UIBackgroundModes` to be exactly `["audio"]`.

### What Apple says, and does not

| Question | Answer |
| --- | --- |
| How long may a background refresh run? | [Up to 30 seconds](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app) |
| When does it run? | "The system decides the best time." The date we give is only the earliest. No interval is promised |
| When does it not run? | When [Background App Refresh is off, and in Low Power Mode](https://developer.apple.com/documentation/uikit/uiapplication/backgroundrefreshstatus) |
| After the person swipes the app away, or for an app that is rarely opened? | Not found in the pages read. Widely reported: not until it is opened again, and seldom. This design assumes the worse case |
| Is the keyboard's process ended when the keyboard closes? | ["Won't necessarily"](https://developer.apple.com/documentation/uikit/creating-a-custom-keyboard). No timing is given |
| How much memory may the keyboard use? | There is a limit, it differs by model, and Apple gives no number |

## Goals / Non-Goals

**Goals:** a published fix reaches people who open NepType now and then, and often others too; the
keyboard needs neither Full Access nor a network; no text is lost; every claim about speed is measured or
marked as unknown.

**Non-Goals:** a promise about when a fix arrives for someone who never opens the app; changing words in
a running engine; a switch or a "new words" message; push notifications; analytics about word updates.

## Decisions

### 1. Check when opened, and in a background refresh

`NepTypeMobile/WordUpdates.swift` decides whether a check is due under core's timing rules, fetches, and
calls the engine. It has two callers:

- **Opened:** `sceneDidBecomeActive`. This also runs after a short interruption such as a phone call. Then
  no check is due and nothing happens. The call returns at once. A check that starts here takes a background
  task assertion (`beginBackgroundTask`), so it can finish when the person leaves at once, and ends it when
  the check ends. When that time is up, the request is cancelled, the check counts as failed and the
  assertion ends.
- **Background:** a `BGAppRefreshTask` named `$(NEPTYPE_APP_BUNDLE_IDENTIFIER).words`, registered before
  `didFinishLaunching` returns. When its time is up, the request is cancelled and the check counts as failed.

One request to iOS waits at a time, because a new one with the same name replaces the last. Its earliest
date is when the next check is due: 24 hours after a success, one hour after a failure. It is made when any
check ends or is found not to be due. One is also made at the start of a background run, for one hour from
then, as after a failure. If iOS ends the run before its result is saved, the request it leaves still
keeps core's one-hour wait. If iOS refuses it, nothing is shown, and the next opening tries again.

iOS may take long to accept a request, and Apple says not to make one from the main thread. So requests are made one after
another on a background queue, and the app's screens never wait for them. A check reports its end, and a background run is
marked as completed, only once iOS has answered the last request, because it may suspend the app right after.

- **Times** of the last success and failure are in the app's own `UserDefaults`. Both follow core's rule
  for a time later than now.
- **One check at a time.** The state is on the main actor. A second caller waits for the running check
  and gets its result. Fetching and saving happen off the main thread.
- **Not the engine's words.** `wanted` and `save` do not need the pack or the words in use, so a background
  run does not load the pack. Their Swift wrappers must not touch `RustEngine.ready`.
- **Any connection.** The usual answer is one tiny file and a word update is about 27 KB, as on Android.

**Sharing with `UpdateCheck`.** They share the moment, not the code. `UpdateCheck` asks Apple, has no waiting time after a
failure by its own spec, and belongs to the home screen. Merging them would change one of
the two rules.

*Alternatives:*

| Option | Verdict |
| --- | --- |
| Only when the app is opened | Simplest, but most people type in other apps and rarely open NepType |
| `BGProcessingTask` | Runs mostly while charging and idle, for minutes. More than two small requests need. If task 6.3 shows that refresh hardly ever runs, this is the next thing to try, as it is a small change |
| Silent push notifications | Needs a push server and a device token, which identifies the phone. Rejected |
| The keyboard fetches when Full Access is on | Ruled out by the maintainer and by core |

### 2. One file in the App Group, readable at any time

The folder is `Words` in the App Group container. Only the app creates it and writes to it. It is
marked as excluded from backup, as My words is: a restored phone gets the app's built-in words
and then the newest file.

The keyboard finds the file by itself, so it does not matter whether the app was opened after the download.

**Protection.** The folder and the file get `FileProtectionType.none`, which Apple describes as always
accessible. iOS's default would make the file unreadable until the first unlock. A keyboard process started
before that would settle on the built-in words. Whether NepType's keyboard can start then is not
known. With no protection it does not matter. The content is a public word list and its signature is checked
at each load. Apple does not say whether a new file takes its folder's protection, so the app sets it on
the folder before a save and on the file after it, and sets both again at each check. The atomic
rename in core replaces the file, so the old file's setting cannot be relied on.

**App updates.** The file stays. If the new app has an equal or newer revision built in, the engine uses
that. Deleting the app removes the file with the group.

### 3. Load inside `ready`, from a folder it finds itself

Core lets Swift's `ready` load the words right after the pack, from a folder set before the first engine
call. In the keyboard there is no good place to set it: `viewDidLoad` is too late, as Context
shows, and relying on the order of stored properties would break at the next edit. So on iOS the folder has
a default, worked out on first use: the App Group from `NepTypeAppGroup` in `Info.plist`, which both
programs have, plus `Words`. This is how `ready` already finds the pack. Tests set another folder first.

- `ready` runs once in a process, however many keyboards that process shows.
- Without a group or a file, the built-in words are used.
- Every Swift call goes through `ready`: queries, the composer, learned words, My words and voice text. The
  wrapper for `neptype_words_revision` must too, or asking for the revision first would settle the
  built-in words.

### 4. New words wait for the next start

Nothing is ended to apply new words. The keyboard uses them when iOS next starts its process, and the app
when its own process next starts.

**How soon, honestly.** Two waits add up:

1. **Until the file is on the phone.** If the person opens NepType: a few seconds after opening it, if
   a check is due. If not: when iOS runs a background refresh. That may be the next day, much later or never.
2. **Until the keyboard's process starts again.** iOS decides. It ends processes for memory, on a restart
   of the phone and on an app update. Comments in the code say that iOS reloads the keyboard often, but a
   new keyboard screen is not a new process, and nobody has measured the process.

So there is no estimate and no upper limit until tasks 6.2 and 6.3 have been done. The website and release notes must not
promise a time.

**Someone who never opens the app** may get no word update at all. They still get every fix with the next
app version, as today, and most phones install those by themselves. If NepType has never been opened since it was installed,
iOS has not been asked for a background run either.

*Alternatives:*

| Option | Verdict |
| --- | --- |
| The keyboard ends its own process after it closes, when a newer file is saved | Would apply words sooner. But people close and reopen the keyboard within seconds, and the next opening would load the engine again. How iOS treats a keyboard that keeps exiting is unknown, and it could look like a crash. The keyboard gets no "phone is idle" signal as on Android. Not now, see Open Questions |
| Replace the words in the running engine | Ruled out by core decision 4 |
| End the app in the background | Helps only the typing pad, and could end a voice session. Rejected |

Because nothing is ended, nothing is lost: undo in the pad, the cursor, an unsaved My words form and a
voice session behave as today. When iOS ends the app by itself, undo steps and an unsaved My words form are
already lost today. This change does not make that more frequent.

### 5. A background start builds no screen

Until now a person started the app. With a background refresh, iOS can start it while the phone is
locked. It is not documented whether iOS then also connects the app's scene. If it does, today's code would lose the draft:

1. `scene(_:willConnectTo:)` creates the pad, which reads the draft. The file is locked, so `loadDraft` returns
   nothing and the pad is empty.
2. The person opens NepType later and sees an empty pad.
3. When they leave, `flushDraft` saves an empty text, which deletes the draft.

It would also start analytics, ask Apple for the app version and load the pack inside the 30 seconds.

So `scene(_:willConnectTo:)` only keeps the scene and any link it was opened with. The window, the pad and
`AppAnalytics.start()` are made in `sceneWillEnterForeground`, once, followed by the kept link.

After a background start the scene is already connected, so a link from the keyboard comes through
`scene(_:openURLContexts:)` instead. No Apple page was found that says whether that is before or after
`sceneWillEnterForeground`, and today's code drops a link when there is no pad. So this method also keeps its
link while there is no pad, and opens it at once when there is one. A kept link is opened once.

An ordinary start goes through `sceneWillEnterForeground` too, so there is one path. `sceneDidEnterBackground` does nothing
while there is no pad: `AppAnalytics.backgrounded()` would otherwise clear the count of finished words without sending
it. `AppVoice.appStarted()` stays where it is.

A second effect is useful. When the app was only started in the background and is then opened, its engine
loads at that moment, with the words just saved.

*Alternative.* Keep the pad and make `loadDraft` tell "locked" from "missing". That protects the draft only.
Analytics and the pack would still start.

**Testing it.** The simulator hosts compile the app with `NEPTYPE_CONTAINER_TEST`, which leaves out `AppDelegate`
and `SceneDelegate`, gives the pad a draft store that saves nothing and turns off the requests to Apple and
PostHog. So:

- `SceneDelegate` moves out of that condition, and a host uses the real one. What makes the pad, what starts
  analytics and the `WordUpdates` it calls can be replaced by a test. Its link handling takes plain URLs,
  because a test cannot create a `UIOpenURLContext`.
- `WelcomeViewController` accepts a `LocalExperience`, so a test can give it one that saves to a folder. Without
  one it behaves as today.
- `AppDelegate` stays out. Its only new work is registering the background task; what the task runs is in `WordUpdates.swift`.

### 6. Requests

`URLSession` with an ephemeral configuration, no cookies, no cache and no stored logins, like `UpdateCheck`.

- `User-Agent` is `NepType`.
- `Accept-Language`: Apple's client adds the person's languages to every request by itself. Seen on
  2026-12-30 on a Mac against a local server: `en-US,en;q=0.9`. This says something about the person, which
  core does not allow. Setting it to `*` replaces it, and nobody can be told apart by it. An empty value was sent as an empty header, so it
  cannot be left out this way.
- Redirects are refused, and only status 200 counts. The same trial showed that a refused redirect gives the
  302 answer itself.
- The body is read in pieces and stopped one byte past core's limits, counted after unpacking.
- Each request has a 10-second limit, for both a pause and the whole request, so two fit into 30 seconds.
- The address is a constant with the engine's compatibility number and the revision it asked for.
- "Refused", "not newer" and "could not be written" count as failed checks.

`WordUpdates` receives the fetch function, the engine calls, the clock, the scheduler and the background task
assertion, so its rules are tested without a network or iOS's scheduler.

### 7. The keyboard stays offline

`WordUpdates.swift` is compiled into the app only. `check-ios-voice.py` keeps scanning the keyboard's
sources and program, and also forbids `WordUpdates`, `BGTaskScheduler` and the BackgroundTasks framework there. Its rule on
background modes becomes exactly `audio` and `fetch` for the app, and still none for the keyboard.

### 8. Memory and start time

Core parses one copy of the lists, either the built-in or the saved one. What a saved file adds is reading about 146 KB, one
signature check, and the parsed copy's temporary memory. It should be small, but it is not measured. It
matters more here than elsewhere: the keyboard peaked at 51 MB in a simulator test, and people have reported limits as low as
48 MB. The load runs on the main thread while the first keyboard screen is created, because everything
there waits for the engine anyway.

Tasks 5.3 and 6.1 measure start time and peak memory with and without a file. If the start grows by more than 50 ms on the oldest
phone available, or the peak by more than 2 MB, the work stops and the numbers go to the maintainer.

### 9. Reports

- **Pad and Help:** `WordReportModel` adds the revision in use in the app.
- **Keyboard:** the saved report gets `words`, the revision in the keyboard's process. The form uses this number and not
  the app's. It also uses the version saved with the report, which it ignores today. Otherwise a report saved before an app update would pair an old word list with a new app version.
- **A report saved by an older keyboard** has no `words`, so none is sent or shown.
- `words` is sent as a JSON number, because core drops text. The other fields stay text. `body` is a
  dictionary of strings today and changes for this.

The form says "Only what you see here is sent, with your app version (iPhone, 0.1.9, Nepali + EN)." It becomes "…with your app
version and word list number (iPhone, 0.1.9, word list 42, Nepali + EN)." Without a number it stays as today. The line in the keyboard, "Nothing is sent from here", stays true.

### 10. My words, learned words and drafts

Core decision 12 covers these and its engine changes serve iPhone as they are. On iPhone:

- **My words** is `my-words.json` in its own folder, `MyWords`. Nothing here touches it. The keyboard reads
  it each time it appears.
- **The unsaved My words form** is in the app's memory. A saved word update does not close or reload it.
- **Learned words** are kept separately by the keyboard and the pad, each in its own `UserDefaults`.
- **Drafts** go through `LocalExperience.restore`, which uses `restoreChoices`. Words nobody chose may change when the
  app next starts, which the maintainer accepted.

### 11. Text that becomes untrue

The policy text stays hidden until the release: `iosWordUpdatesPublished` in `landing-page/legal-pages.mjs`, as for Android. It
joins the section "Checking for word fixes" when another platform's text is there, and otherwise makes it, so the platforms can
be released in any order.

| Where | Before | Proposed |
| --- | --- | --- |
| Help, new line below the analytics note and apart from it | (none) | "NepType looks for word fixes on neptype.com about once a day. This sends nothing you type." |
| Report form in the app | See decision 9 | See decision 9 |
| Privacy policy, "Checking for word fixes" | Nothing, or another platform's text | The text below, added to it |
| Privacy policy, "Service providers and storage" | "…this website and its fonts", or with the Android app's word fixes | "Netlify serves this website, its fonts and word fixes for the NepType apps." Nepali: "यो वेबसाइट, फन्ट र NepType एपका शब्द सुधार Netlify बाट उपलब्ध हुन्छन्।" |
| Policy date | | The date it is published, in both languages |

> **Checking for word fixes**
> The iPhone and iPad app checks neptype.com about once a day for corrected words and downloads them when
> there are new ones. This happens in the background or when you open the app, and does not depend on the
> analytics setting. iOS decides when the background check runs, and you can turn that part off under Background
> App Refresh in Settings. The request contains no typed text, no app version and nothing that identifies you or
> your device. As with any web request, the server receives your IP address. The keyboard never makes this
> request. It only reads the words the app saved on your device.

> **शब्द सुधार आएको छ कि भनेर हेर्ने**
> iPhone र iPad को एपले दिनको करिब एक पटक neptype.com मा सच्याइएका शब्द आएका छन् कि छैनन् भनेर हेर्छ र नयाँ
> भए डाउनलोड गर्छ। यो पृष्ठभूमिमा वा एप खोल्दा हुन्छ र एनालिटिक्सको सेटिङमा भर पर्दैन। पृष्ठभूमिमा कहिले हेर्ने
> भन्ने iOS ले तय गर्छ, र Settings को Background App Refresh बाट त्यो भाग बन्द गर्न सकिन्छ। यो अनुरोधमा लेखेको पाठ,
> एपको संस्करण वा तपाईं र तपाईंको उपकरण चिनाउने कुनै कुरा हुँदैन। अन्य वेब अनुरोधमा जस्तै सर्भरले तपाईंको IP
> ठेगाना पाउँछ। किबोर्डले यो अनुरोध कहिल्यै गर्दैन। एपले उपकरणमा राखेका शब्द मात्र पढ्छ।

"Reports you send" names the word list number once any platform's text is shown. The website's report form already does.

**Still true, no change:** "Words you type never leave your device" and "Works offline. Typing never uses
the internet" in the setup guide; "What you type never leaves your phone, even with this on" in Help; the
policy's "The keyboard extension works offline" and "Your typing"; its text on checking for a new app version. The iOS README makes
no claim that this breaks.

**Background App Refresh.** Adding the background mode makes iOS list NepType under this setting, where people can switch it off. That is iOS's own
switch. NepType adds none, does not ask for it to be turned on, and still checks when opened.

**App Store, for the maintainer to submit:**

| Question | Proposed answer |
| --- | --- |
| New data collected? | No, if the web host does not keep IP addresses. [Apple](https://developer.apple.com/app-store/app-privacy-details/) says an IP address sent with a request and not kept need not be declared. What Netlify keeps in its logs was not checked, so the maintainer confirms it first |
| `PrivacyInfo.xcprivacy` | No new data type. File dates and `UserDefaults` are already declared for both programs. The check of the built app confirms that the engine needs no other reason |
| Encryption | Checking a signature is authentication. `ITSAppUsesNonExemptEncryption` is expected to stay false; the maintainer confirms it when submitting |
| Review notes | Say that `fetch` is for a small signed word list, and that no code is downloaded |
| Store description | Not in the repository. Look for "no internet" and similar, and correct it |

### 12. Trying it before a real file exists

The engine that apps ship refuses the test key. `build-apple-engine.sh --test-key` builds one with
`checkout-pack` as well, into a separate folder that no Xcode target uses. A small simulator host,
`Tests/WordsHost`, links it and starts itself several times, because words are chosen once in a process. It
compiles the app and the keyboard into one program with `NEPTYPE_CONTAINER_TEST`, as `Tests/VoiceHost` does, and uses
the replaceable parts in decision 5. It also needs the real voice library and model, because `neptype://voice` opens
nothing without them. The host's own `Info.plist` allows a local server. The app has no setting for another address.

The simulator cannot answer three things: whether iOS runs the background refresh, whether the real extension reads the file without Full Access,
and how long its process lives. Those need a phone and the maintainer's signed trial file (core task 7.3).

## Risks / Trade-offs

- [Background refresh may hardly run for people who only use the keyboard] → Opening NepType checks, and app
  updates bring the fixes. Task 6.3 measures it. Accepted for the first release, see Maintainer Decisions.
- [The keyboard's process may live for days] → Words wait. Task 6.2 measures it. See Open Questions.
- [Building the screen later changes every start of the app] → One path for all starts. Task 3.2 covers
  links, the setup guide, voice typing and My words.
- [After a background start the app switcher may show an empty card] → Task 6.3 looks at it. Nothing is lost.
- [The app and the keyboard can use different revisions for a while] → Each is complete. Reports name the one that was used.
- [A background run during a voice session] → It only fetches and saves. The session and the words in use stay as they are.
- [An App Group that cannot be read] → Built-in words, as before this change.
- [Words change without notice] → Intended, as on Android.

## Migration Plan

1. `word-updates-core` is merged, the public keys are committed, and Android has shown a real fix arrive.
2. Merge this change. Before a release, prove on a real iPhone that the keyboard reads the file with Full Access off (task 6.1).
   If it cannot, stop and ask the maintainer. The folder is worked out in one place, `EngineWords.shared()`.
3. Publish the privacy policy (`iosWordUpdatesPublished`) and update the App Store answers. Both come before the release.
4. Release, and add the release to `engine/data/word-update-releases.json`.
5. Publish a real fix and see it arrive on a phone.

To undo, release a version without the background task and the check. To stop the effect of a bad word
update without a release, publish a higher revision, as core describes.

## Maintainer Decisions

Decided on 2026-12-30.

- **People who never open NepType are not asked to open it in the first release.** They may never get a word
  update between app versions, and get fixes with app updates, as today. The other choice was a quiet line in the
  keyboard's settings when the last check is more than 30 days old: "Open NepType to get word fixes." It would need
  the app to share the time of its last check. Look at it again after task 6.3 shows how often iOS runs the check.

## Open Questions

- **What if the keyboard's process turns out to live for days?** This matters only after task 6.2.
  - Accept it.
  - Let the keyboard end its own process some time after it closes, when newer words are saved. It would
    apply fixes sooner, but the next opening is slower, and Apple's view of it is unknown.

  Recommendation: accept it if most processes end within about two days. Otherwise bring the numbers
  and a separate proposal.
