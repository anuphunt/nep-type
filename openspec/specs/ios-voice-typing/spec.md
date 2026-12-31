# ios-voice-typing Specification

## Purpose
Voice typing (Beta) on the iPhone and iPad: speaking Nepali into any text field from the NepType keyboard, with the microphone and the recognition in the NepType app and everything kept on the device.
## Requirements
### Requirement: Real iPhone test before a public release

The test on a real iPhone described in `design.md` under "The device experiment" SHALL be run on at least one iPhone of any model with iOS 17 or newer before voice typing is in a public iPhone release. It MAY be run with the finished app, in the shared test of all platforms, and SHALL NOT hold back the product code. Until it has been run, "Experiment results" in `design.md` SHALL say that it is postponed and not passed, and no step, limit or iOS behavior it covers SHALL be described as working on an iPhone. A dry run or any other check on a simulator SHALL NOT count as passing a step. The test passes only if every numbered step of part 2 passes, with the build running on its own and not attached to Xcode, except in a separate run that only reads memory and keyboard restarts. The results SHALL name the iPhone model and iOS version, give pass or fail for each step, and hold no sound or dictated text. The code of the trial apps SHALL NOT be merged. The product code that opens the app from the keyboard, keeps the microphone in the background and decides whether the field is the same after the trip SHALL each be in one place, so that a failed step can be answered by changing that place.

#### Scenario: Pull request before the test

- **WHEN** a pull request adds voice typing to the app or the keyboard and the test has not been run
- **THEN** the pull request says that it was not tested on a real iPhone, and lists what only a phone can show

#### Scenario: A step fails

- **WHEN** a step fails on the real iPhone
- **THEN** the result is recorded as failed, and voice typing is not in a public iPhone release until the maintainer has decided whether to change a limit that only iOS has, change the design or stop

#### Scenario: Only the simulator was used

- **WHEN** every check works on the simulator and no real iPhone has been used
- **THEN** the test has not passed, and the release does not go out with voice typing

#### Scenario: Test passes

- **WHEN** every step passes on the real iPhone and the maintainer has approved the recorded results
- **THEN** this condition for a public release is met

### Requirement: Microphone key

The keyboard SHALL show a microphone key at the right end of the bar above the keys, on the letters page and both symbol pages, in portrait and landscape, on iPhone and iPad. Its accessibility label SHALL be "Voice typing, Beta". It SHALL NOT be in the bottom row, where it would be hit by mistake beside Space. The bottom row SHALL be the same with and without the microphone key.

The key SHALL be 44 points wide and as high as the bar, and SHALL stay in the same place while suggestions come and go. The gear, the arrow for all suggestions and everything else in the bar SHALL be to its left and SHALL NOT overlap it. The typing mode's name SHALL be in the middle of the bar, moved to the left only as far as it takes not to reach the gear; while saved shortcuts are shown (`phone-text-shortcuts`) its short name SHALL be at the left, as beside suggestions. While the key is shown, the emoji beside three suggestions SHALL be left out if it would leave less than 56 points for each word. This SHALL be decided again when the width of the bar changes.

While the key is shown, the close button of a page over the keys (the keyboard's settings, "Wrong word?" and adding a word) SHALL be directly to the left of the key's place and not in it, so that a second tap on close does not start voice typing. While the key is absent, close SHALL be at the right end as it is today.

"Insert dictation" and its close button SHALL be shown whole before the gear on every iPhone. Undo SHALL be in the middle of the bar where there is room.

A press on the key SHALL first finish a letter that is still held, so that the letter is written and not lost. A press that begins while the cursor is being moved with Space SHALL do nothing.

On every screen Space SHALL be at least 64 points wide, and no key of the row SHALL be narrower than a letter key of the Roman layout on that screen.

The key SHALL be shown only in a field the keyboard can classify as ordinary text: the host reports a keyboard type; the field is not literal for typing (secure, password, one-time code, URL, email, number or phone fields and the NepType app's own Roman input box); it is not the typing practice field of the app's setup guide; its keyboard type is not numbers and punctuation; and its content type is not email address, URL, user name, telephone number, any credit card content type (number, security code or expiry), a postal code or a one-time code. The key SHALL also be absent, with the bar taking its width back, in English mode, when the keyboard is not built for arm64, when `voice-model.bin` is not in the app, when voice typing is switched off in the app, and, after the app failed to load the model, until the app has been started again. The rule for which fields are literal for typing SHALL NOT change. While the microphone key is shown, the keyboard SHALL tell iOS that it has its own dictation key (`hasDictationKey`), so that iOS's own microphone below the keyboard is not offered beside it; whenever the key is absent it SHALL NOT, so that iOS's own microphone is there as it is today.

#### Scenario: One microphone

- **WHEN** the keyboard is shown in a message field on an iPhone where iOS draws its own microphone below the keyboard, first in Nepali + EN and then in English mode
- **THEN** only NepType's microphone key can be used in Nepali + EN, and only iOS's own microphone in English mode

#### Scenario: Ordinary text field

- **WHEN** the keyboard opens in a message field in Nepali + EN or All Nepali mode with voice typing on
- **THEN** the microphone is at the right end of the bar with the gear to its left, and the bottom row reads 123, emoji, Space, Return, with the globe after 123 where iOS asks for one

#### Scenario: Same place while typing

- **WHEN** the person types a word and suggestions replace the typing mode's name and the gear
- **THEN** the microphone key has the same place and width as before, and no suggestion is under it

#### Scenario: Three suggestions and an emoji on a narrow phone

- **WHEN** three words and an emoji are suggested in Nepali + EN at 320 and 375 points wide with the microphone key shown
- **THEN** the three words, the arrow for all suggestions and the microphone are shown and the emoji is not, and a word that does not fit its place is shortened

#### Scenario: Three suggestions and an emoji on a wide phone

- **WHEN** three words and an emoji are suggested in Nepali + EN at 430 points wide with the microphone key shown
- **THEN** the three words, the emoji, the arrow for all suggestions and the microphone are all shown and none overlaps another

#### Scenario: Emoji in an empty place

- **WHEN** one or two words and an emoji are suggested at 320 points wide with the microphone key shown
- **THEN** the emoji is shown in the empty place beside them

#### Scenario: Turning the phone while typing

- **WHEN** three words and an emoji are suggested in Nepali + EN and the width of the keyboard changes from 430 to 320 points and back
- **THEN** the emoji goes away at 320 points and is back at 430 points without another key press

#### Scenario: Double tap on close

- **WHEN** the person taps close twice quickly on the keyboard's settings, "Wrong word?" or the page for adding a word, with the microphone key shown
- **THEN** the page closes and no dictation starts

#### Scenario: Insert dictation on a narrow phone

- **WHEN** "Insert dictation" is offered at 320 points wide with the microphone key shown
- **THEN** its whole text and its close button are shown and end before the gear

#### Scenario: Letter still held

- **WHEN** the person taps the microphone key while a finger is still on a letter
- **THEN** the letter is written first, and then the dictation starts

#### Scenario: Microphone while the cursor moves

- **WHEN** the person holds Space to move the cursor and taps the microphone key with another finger
- **THEN** no dictation starts and the cursor keeps moving

#### Scenario: Typing mode's name on a narrow phone

- **WHEN** the bar is idle at 320 points wide with the microphone key shown
- **THEN** the whole name of the typing mode is shown and ends before the gear

#### Scenario: Bottom row does not change

- **WHEN** the bottom row is shown with and without the microphone key, on any iPhone and with either layout
- **THEN** every key of the row has the same place and width

#### Scenario: Practice field in setup

- **WHEN** the person types in the typing practice field on page 2 of the setup guide with NepType's keyboard
- **THEN** there is no microphone key, and typing converts as it does today

#### Scenario: Password field

- **WHEN** the keyboard opens in a secure field
- **THEN** there is no microphone key

#### Scenario: Field that cannot be classified

- **WHEN** the host reports no keyboard type for the field
- **THEN** there is no microphone key, and typing works as it does today

#### Scenario: User name field

- **WHEN** the field's content type is user name or telephone number
- **THEN** there is no microphone key, and typing converts as it does today

#### Scenario: After a load failure

- **WHEN** the app could not load the model, and the keyboard is shown again before and after the app is started again
- **THEN** there is no microphone key the first time, and it is back the second time

#### Scenario: English mode

- **WHEN** the person switches the typing mode to English, and then back to Nepali + EN
- **THEN** the microphone key is gone in English mode and back afterwards, and nothing in its place starts a dictation

#### Scenario: Turned off

- **WHEN** the person switches voice typing off in the NepType app
- **THEN** the microphone key is gone the next time the keys are shown, and the keyboard looks and behaves as it did before this change

#### Scenario: Unsupported build

- **WHEN** the keyboard runs in the x86_64 simulator, or `voice-model.bin` is not in the app
- **THEN** there is no microphone key and no voice row in the keyboard's settings

#### Scenario: Narrow and wide screens

- **WHEN** the keyboard is shown at widths of 320, 393 and 430 points and on an iPad
- **THEN** with either layout Space is at least 64 points wide, no bottom-row key is narrower than a letter key of the Roman layout, no key overlaps another, and the microphone key is present in the bar

#### Scenario: Traditional layout on a narrow screen

- **WHEN** the keyboard is shown with the Traditional layout at 320 and 375 points wide, with and without the globe key
- **THEN** the microphone key and the "।" key are both present, Space is at least 64 points wide, no key is narrower than a letter key of the Roman layout and no key overlaps another

### Requirement: One build value decides whether a build has voice typing

One build value, `NEPTYPE_VOICE`, SHALL decide whether an iPhone build has voice typing: `1` for yes, `0` for no. When it is unset the build SHALL have voice typing. Any other value SHALL fail the build with a message that names the two values. With `1`, a build that contains arm64, for a device or the simulator, SHALL fail when the model has not been fetched, naming the command that fetches it. The build SHALL fetch and verify a missing speech runtime itself, and SHALL fail if that fails. It SHALL NOT silently leave voice typing out. A simulator build for x86_64 only SHALL contain no model. With `0`, for a device too, the app SHALL contain neither the model nor the speech runtime, and SHALL show no microphone key, no voice typing card and no voice page in setup, also right after a build with voice typing in the same folder.

#### Scenario: Release build

- **WHEN** a release is built with `NEPTYPE_VOICE` unset and the model is fetched
- **THEN** the app contains the voice library, the model and their notices

#### Scenario: Without voice typing

- **WHEN** a device build is made with `NEPTYPE_VOICE=0` right after one with voice typing
- **THEN** the app has no model and no speech runtime, and nothing about voice typing is shown

#### Scenario: Model not fetched

- **WHEN** a device build is made with `NEPTYPE_VOICE` unset and the model has not been fetched
- **THEN** the build fails and names the command that fetches it

#### Scenario: Runtime cannot be fetched

- **WHEN** a device build is made with `NEPTYPE_VOICE` unset, the speech runtime is missing, and it cannot be downloaded or is not the pinned file
- **THEN** the build fails

#### Scenario: Simulator architectures

- **WHEN** the app is built for the simulator with arm64 and x86_64, and then with x86_64 only
- **THEN** the first has the model and the second has none

#### Scenario: Wrong value

- **WHEN** a build is made with `NEPTYPE_VOICE=yes`
- **THEN** the build fails and names `1` and `0`

### Requirement: Typing is unchanged without voice

For a person who never taps the microphone key, the keyboard SHALL behave as it does today, with or without Full Access. The one exception is the room the microphone key takes in the bar above the keys while it is shown: suggestions are narrower and can be shortened, the emoji beside three suggestions can be left out, the typing mode's name can move to the left, and close on a page over the keys stands beside the microphone's place, as "Microphone key" says. What is suggested, what a tap on a suggestion writes and what undo does SHALL NOT change. The keyboard extension SHALL NOT contain the speech model or the voice library, SHALL NOT use the microphone and SHALL NOT gain any network code.

#### Scenario: Existing keyboard tests

- **WHEN** the existing simulator host checks run with the microphone key present
- **THEN** all of them pass without change to what they expect of typing, suggestions and undo

#### Scenario: Only the bar has less room

- **WHEN** a person who never taps the microphone types the same word with the microphone key shown and with voice typing off
- **THEN** the same words are suggested in the same order, and only their width, the emoji beside three of them and the place of the typing mode's name can differ

#### Scenario: Extension contents

- **WHEN** a release build is inspected
- **THEN** the voice library and `voice-model.bin` are inside the app and neither is inside the keyboard extension, and the extension's size has grown by less than 300 KB

### Requirement: Setup has one voice practice page

The app's setup guide SHALL have one page about voice typing, as page 6 of 7, after the page on reporting and before the privacy page. It SHALL be the only page of the guide about voice typing. It SHALL follow the states of `voice-typing-core`'s practice screen with the texts of its shared strings file: start, getting ready, listening, writing, success, nothing heard, microphone off, unavailable and failed. The page and the settings card SHALL be in English, like the rest of the app, except for the sentence to say, and SHALL fill in only the device word ("phone", or "iPad" on an iPad), "Tap", "Settings", "NepType" as the app's name in the microphone list, "Settings" as the place of that switch, and how voice typing is started. Full Access SHALL be mentioned only in the success state. The title SHALL start at the same height as on the guide's other pages and SHALL NOT move between states. "Not now", or after success "Next" in the guide and "Done" when the page was opened from the app's settings, and the arrows in the guide's header SHALL work in every state without a question. The page SHALL be left out, with the guide showing 6 pages, when the voice library is a stub, when `voice-model.bin` is missing and when voice typing is switched off.

#### Scenario: Skipped

- **WHEN** the person taps "Not now" on the voice page without tapping the microphone
- **THEN** the privacy page opens, no permission was asked and the model was not loaded

#### Scenario: Voice typing off in this build

- **WHEN** a build whose switch is off by default runs setup for the first time
- **THEN** the guide has 6 pages, the header shows 6 marks and no page is about voice typing

#### Scenario: Wording

- **WHEN** the page's texts are compared with the shared strings file after those parts are filled in, on an iPhone and on an iPad
- **THEN** they are the same as its English texts, and only the success state mentions Full Access

#### Scenario: Setup finished before the update

- **WHEN** a person who finished setup earlier updates to the first version with voice typing
- **THEN** the guide does not open by itself, and the page can be opened with "Practice voice typing"

#### Scenario: Small screen

- **WHEN** each state is shown on an iPhone SE (2nd generation) at the default text size
- **THEN** all of it is visible without scrolling, and at a large accessibility text size all of it can be reached by scrolling

### Requirement: Practice is recorded by the app itself

On the practice page the app SHALL record, recognise and show the text itself. It SHALL need the microphone permission and SHALL NOT need Full Access or the keyboard. It SHALL NOT start a voice session, open the channel to the keyboard, record in the background, show a Live Activity or send an analytics event. The app SHALL ask for the microphone and load the model only after a tap on the page's microphone button, and SHALL show listening only once sound is reaching the voice library. The text SHALL come from the engine's voice text call in Nepali + EN mode with empty surroundings and flags 3. If the load has failed, or has not finished after 20 seconds, the page SHALL show unavailable. If the voice library reports an error, or the text has not arrived 20 seconds after the sound ended, it SHALL show failed. When the cause is known, the failed state SHALL show the shared text for it: another app or a call holds the microphone (`mic_busy`), iOS's sound system cannot be used (`no_sound`), or iOS reports too little memory during the try (`low_memory`); otherwise it SHALL show only the shared title of the failed state.

#### Scenario: Microphone in use

- **WHEN** the person taps the microphone on the page while a call holds it
- **THEN** the page shows "Another app is using the microphone" and "Close that app, then try again.", and a tap after the call starts another try

#### Scenario: Too little memory

- **WHEN** iOS reports memory pressure while the page is listening
- **THEN** the try ends, the microphone closes, and the page shows "Not enough free memory" and "Close some apps, then try again."

#### Scenario: Practice without Full Access

- **WHEN** Full Access is off, the person taps the microphone on the page, allows the microphone and says "म आज office जान्छु"
- **THEN** the recognised text is shown on the success page and no other permission was asked

#### Scenario: Slow first load

- **WHEN** the model takes 3 seconds to load after the tap
- **THEN** the page shows "Getting ready…" for that time with the microphone closed, and then "Listening. Tap to stop."

#### Scenario: Load failure

- **WHEN** the model cannot be loaded
- **THEN** the page says "Voice typing isn’t available right now", going on works, and the keyboard shows no microphone key until the app has been started again

#### Scenario: Different words

- **WHEN** the engine returns "म आज अफिस जान्छु" or another sentence
- **THEN** the success page shows exactly that and does not call it wrong

#### Scenario: Try again

- **WHEN** the person taps "Try again" and then the microphone
- **THEN** the old text is gone and listening starts without another load

#### Scenario: Nothing kept

- **WHEN** the person practised and went on
- **THEN** no file, defaults or typing pad draft holds the text, and no `voice_dictation` event was sent

### Requirement: Leaving a practice stops it

When the person goes on, goes back, closes the page, leaves the app or locks the phone during a try, or a call, Siri or an audio device change interrupts it, the app SHALL close the microphone at once, cancel the try and drop its text. When the page is left, the app SHALL unload the model unless a voice session is on. When the app comes back with the page still open, an interrupted try SHALL show the start state and a result already shown SHALL still be there. While a voice session is on, a practice SHALL leave it on, and a request from the keyboard to start a dictation during a try SHALL be answered "busy". A practice SHALL NOT start while a dictation from the keyboard is running.

#### Scenario: Next while listening

- **WHEN** the person taps the forward arrow while the page is listening
- **THEN** the next page opens, the iOS microphone indicator goes off within 5 seconds and no text appears later

#### Scenario: Home Screen while listening

- **WHEN** the person goes to the Home Screen while the page is listening and comes back
- **THEN** the microphone was closed when they left, and the page is in the start state

#### Scenario: Result after a trip to Settings

- **WHEN** the person taps Open Settings on the success page and comes back with the app still running
- **THEN** the success page is still shown with its text

### Requirement: Microphone off on the practice page

If the microphone is refused, on the page or earlier, the page SHALL show "Microphone is off", "To use voice typing, turn on Microphone for NepType in Settings.", Open Settings and "Not now". It SHALL show this when it opens, without a tap, if the refusal is already known. When the person returns with the microphone allowed, the page SHALL be in the start state.

#### Scenario: Refused on the page

- **WHEN** the person taps the microphone button and refuses in the iOS prompt
- **THEN** the page shows that the microphone is off, and "Not now" opens the privacy page

#### Scenario: Allowed in Settings

- **WHEN** the person turns the microphone on in Settings and returns, whether or not iOS ended the app in between
- **THEN** the practice page is shown in the start state

### Requirement: Success page points to the keyboard

The success page SHALL show "It works", the recognised text, "Try again", "Next" ("Done" when opened from the app's settings) and a card "Use it in any app" with a picture of the top of the keyboard (the bar with the typing mode's name, the gear and the microphone, above the first row of letters) and the microphone marked. When the keyboard has not been seen with Full Access since the last trip to Settings, the card SHALL read "Tap the microphone on the NepType keyboard. It needs Allow Full Access, which you turn on in Settings." and the page SHALL have Open Settings. When it has been seen with Full Access, the card SHALL read only "Tap the microphone on the NepType keyboard." and there SHALL be no Open Settings. A trip to Settings from here SHALL count as having been asked for Full Access, so that the haptic feedback page is not shown afterwards.

#### Scenario: Full Access already on

- **WHEN** the person typed Nepali on page 2 of the guide with Full Access on and then practises voice typing
- **THEN** the success page does not mention Full Access and has no Open Settings

#### Scenario: Asked only once

- **WHEN** the person opens Settings from the success page and then finishes the guide
- **THEN** the haptic feedback page is not shown

### Requirement: Voice typing card in the app's settings

The app's "Settings and help" SHALL have one card "Voice typing" with the Beta label, an on/off switch, "Tap the microphone on the NepType keyboard and speak.", "Practice voice typing" and "Start voice typing". The switch SHALL be the only one for voice typing and SHALL be kept in App Group storage, where the keyboard reads it each time it is shown, with or without Full Access. Until the person has chosen, a build setting shared by the app and the keyboard SHALL decide: off in the first TestFlight build, and on in every version released to the public, which SHALL contain voice typing. Off SHALL hide both rows, the microphone key and the voice group in the keyboard's settings, and SHALL end a voice session, and with it a dictation, whose current phrase is treated as when the person ends the session. "Practice voice typing" SHALL open the practice page on its own, and leaving it SHALL return to the settings without changing setup. The card SHALL be absent when the voice library is a stub or `voice-model.bin` is missing.

#### Scenario: First TestFlight build

- **WHEN** a tester opens "Settings and help" in the first TestFlight build and turns voice typing on
- **THEN** "Practice voice typing" and "Start voice typing" appear, and the microphone key is there the next time the keyboard is shown

#### Scenario: Public release

- **WHEN** someone installs a public release on an iPhone and has never touched the switch
- **THEN** voice typing is on: the card shows the switch on, setup has its voice page and the microphone key is on the keyboard

#### Scenario: Choice kept

- **WHEN** the person switches voice typing off and later installs a version where it is on by default
- **THEN** it stays off

#### Scenario: Switched off during a voice session

- **WHEN** the person switches voice typing off while a voice session is on
- **THEN** the session ends, the iOS microphone indicator goes off within 5 seconds, and the microphone key is gone the next time the keyboard is shown

#### Scenario: Switched off during a dictation

- **WHEN** on an iPad with NepType beside another app, the person switches voice typing off while dictating in that app
- **THEN** the phrase being spoken is recognised and inserted if the keyboard is still shown there, nothing more is heard, the session ends, and the event has `ended_by` `person`

#### Scenario: Practise again

- **WHEN** the person taps "Practice voice typing", practises and taps Done
- **THEN** "Settings and help" is shown again and setup has not started or changed

#### Scenario: Link while switched off

- **WHEN** `neptype://voice` is opened while voice typing is switched off
- **THEN** NepType opens as usual, no voice screen is shown, a hand-off stamp is deleted unused and the microphone stays off

### Requirement: Voice typing needs Full Access

Voice typing SHALL work only when the keyboard has Full Access. Without it, a tap on the microphone key SHALL show a panel over the keys that reads "Turn on Full Access to use voice typing (Beta)" and "In Settings, tap Keyboards, then Allow Full Access. Your voice stays on this device.", with Open Settings and Not now. The keyboard SHALL NOT open the NepType app and SHALL NOT signal it without Full Access. Typing SHALL keep working without Full Access exactly as before.

#### Scenario: Tap without Full Access

- **WHEN** Full Access is off and the person taps the microphone key
- **THEN** the panel appears, nothing is recorded, and the NepType app is not opened

#### Scenario: Open Settings

- **WHEN** the person taps Open Settings on the panel
- **THEN** iOS Settings opens, or, if iOS refuses, the panel shows the steps the keyboard already uses when Settings cannot be opened: "Open the Settings app → Apps → NepType → Keyboards → Allow Full Access."

#### Scenario: Not now

- **WHEN** the person taps Not now
- **THEN** the panel closes and the keys return with nothing inserted

### Requirement: Voice session in the app

The NepType app SHALL keep a voice session: a period in which it holds the microphone and the loaded model so the keyboard can dictate without opening the app. A session SHALL start only while the app is in front, after a tap in the keyboard that opened the app or a tap on a Start button in the app, and only when microphone permission is granted. The app SHALL treat an opening as coming from the keyboard only if the keyboard left a hand-off stamp, holding a time and no text, less than 30 seconds earlier, and SHALL delete the stamp when it reads it; the keyboard SHALL delete it when the app cannot be opened and on Cancel. During a session the app SHALL discard every audio buffer that arrives outside a dictation at once. The app SHALL load the model when a session starts, off the main thread, and SHALL call the voice library's unload when the session ends.

#### Scenario: Session starts from the keyboard

- **WHEN** the person taps the microphone key with Full Access on and no session on, and microphone permission is already granted
- **THEN** the NepType app opens on its voice screen, the session starts without another tap, and the screen shows that the microphone is on

#### Scenario: Sound outside a dictation

- **WHEN** a session is on and no dictation is in progress while someone speaks
- **THEN** no text is produced, nothing is written to storage, and no audio is held in memory after its buffer has been dropped

#### Scenario: App opened by another app's link

- **WHEN** another app or a web link opens `neptype://voice`, with or without anything added to the address, and the keyboard left no stamp in the last 30 seconds
- **THEN** NepType shows its voice screen with a Start button, ignores what was added, and the microphone stays off until Start is tapped

#### Scenario: Stamp used once

- **WHEN** the keyboard opened the app, a session started and ended, and the address is opened again 10 seconds later by another app
- **THEN** no session starts by itself

### Requirement: Hand-off and return

When the microphone key is tapped with Full Access on and no session answering, the keyboard SHALL show "Opening NepType to turn on the microphone…" and open the app, and SHALL note the time of the tap and the document in its own settings storage, with no text. The app's voice screen SHALL show, once the session is on, "Microphone is on" and "Go back to your keyboard and speak". When the keyboard opened it, that screen SHALL offer nothing else but "Turn off microphone", which ends the session, and Close; the choice of the time without use, or the note about a missing passcode in its place, SHALL be shown when the voice screen is opened from "Start voice typing" and when no session is on. The app SHALL NOT try to return to the other app by itself. When the keyboard is shown again within 3 minutes of the tap, in the same field, one where the microphone key is shown, and a session is on, it SHALL begin listening without another tap. The field SHALL count as the same when the host reports the document identifier it had at the tap, or, when iOS kept the keyboard running, when its input traits and the text before and after the cursor are those of the tap; that text SHALL be kept in the keyboard's memory only. If the host reports no document identifier yet, or the field does not count as the same, the keyboard SHALL go on showing the waiting state and look again for up to 1.5 seconds before it shows the keys and deletes its note. Listening SHALL NOT start, by itself or after a tap, while the host reports no document identifier; a tap SHALL wait for it for up to 1.5 seconds, and then the keys SHALL return. The keyboard that opened the app SHALL NOT begin listening before it has been hidden or the host app has left the front, however early the session is on. It SHALL do so at most once for a tap: the note SHALL be deleted when listening starts by itself, when the field turns out to be another one, on Cancel, on any key press and after 3 minutes. Otherwise it SHALL show the keys. While the keyboard stays visible and waits, it SHALL show "Swipe back here when the microphone is on." and Cancel; on an iPhone with a home button, "Come back here when the microphone is on." and Cancel.

#### Scenario: First dictation

- **WHEN** the person taps the microphone key in a chat app, NepType opens and starts listening, and the person swipes back
- **THEN** the keyboard shows the listening state without another tap

#### Scenario: iPhone with a home button

- **WHEN** the microphone key opened NepType on an iPhone with a home button and the session is on
- **THEN** the voice screen says "Go back to your keyboard and speak" and mentions no swipe

#### Scenario: Keyboard restarted during the trip

- **WHEN** iOS stops the keyboard extension while NepType is in front, and the person swipes back to the same field within 3 minutes
- **THEN** the new keyboard instance shows the listening state without another tap if the host reports the same document identifier, and otherwise shows the keys, and one tap on the microphone key starts listening without opening the app

#### Scenario: New document identifier after the trip

- **WHEN** the host reports another document identifier after the trip, the same keyboard is still running, and the field has the same traits and the same text around the cursor
- **THEN** listening starts without another tap

#### Scenario: Session ready before the app is seen

- **WHEN** the app is already in memory and its session is on before the keyboard that opened it has gone from the screen
- **THEN** that keyboard does not start listening, and listening starts once when the person comes back

#### Scenario: No second start by itself

- **WHEN** listening started by itself after a hand-off, the person tapped Done, hid the keyboard and showed it again in the same field one minute after the first tap
- **THEN** the keys are shown and listening does not start

#### Scenario: The app cannot be opened

- **WHEN** iOS refuses to open the app from the keyboard
- **THEN** the keyboard shows "Open the NepType app and tap Start voice typing" and Cancel, and records nothing

#### Scenario: First use took long

- **WHEN** the person returns 4 minutes after the tap, having allowed the microphone, with a session on
- **THEN** the keys are shown with the microphone key in its active color, and a tap on it starts listening without opening the app

#### Scenario: Returning to a different field

- **WHEN** the person comes back to a secure field, or to a field that does not count as the same as the one where the key was tapped
- **THEN** listening does not start by itself, and the keys are shown after at most 1.5 seconds

#### Scenario: Returning to another empty box

- **WHEN** the key was tapped in an empty box, the same keyboard is still running, and the person comes back to another empty box with the same input traits
- **THEN** listening may start there, because iOS reports nothing that tells the two apart; the listening state is visible, and Cancel ends it with nothing inserted

#### Scenario: Document identifier comes late

- **WHEN** the person comes back to the same field and the host reports the document identifier only 0.8 seconds after the keyboard appears
- **THEN** the waiting state stays until then, and listening starts without another tap

#### Scenario: Document identifier does not come

- **WHEN** the person comes back and the host reports no document identifier for 1.5 seconds
- **THEN** the keys are shown, the note is deleted, listening does not start and the keyboard does not crash

### Requirement: First-use screens in the app

The app's voice screen SHALL open when the microphone key needs the app and from "Start voice typing", and SHALL NOT be part of setup. It SHALL show, in this order, only the steps still missing: if the microphone was never asked for, an explanation that includes "Your voice is turned into text on this device. No sound is saved or sent."; the iOS microphone permission prompt, shown only after the person taps Continue; and, if the keyboard has never been seen with Full Access, the Full Access steps. If microphone permission was refused, the screen SHALL say "Allow the microphone in Settings" with Open Settings, and no session SHALL start. The microphone usage text SHALL be "NepType listens only while voice typing is on and turns your speech into text on this device. No sound is saved or sent."

#### Scenario: Permission not yet asked

- **WHEN** the voice screen opens for the first time
- **THEN** the explanation and Continue are shown, and the iOS prompt appears only after Continue is tapped

#### Scenario: Permission refused

- **WHEN** the person refuses the microphone, or opens the voice screen after refusing it
- **THEN** the screen shows "Allow the microphone in Settings" and Open Settings, no session starts, and the keyboard behaves on return as under "When voice typing cannot work"

#### Scenario: Practised before

- **WHEN** the person allowed the microphone on the practice page and later taps the microphone key for the first time with Full Access on
- **THEN** the voice screen goes straight to listening, with no explanation and no prompt

#### Scenario: Everything already allowed

- **WHEN** the voice screen opens with microphone permission granted and Full Access seen
- **THEN** the listening screen is shown at once with no other step

#### Scenario: Screen sizes

- **WHEN** the voice screens open on an iPhone SE (2nd generation), an iPhone 18 Pro Max and an iPad, at the default and a large accessibility text size
- **THEN** all text and buttons can be reached, nothing is cut off at the sides, and VoiceOver reads each step

### Requirement: Starting a dictation in the keyboard during a session

With a session on, a tap on the microphone key SHALL start a dictation without opening the app. The keyboard SHALL show the listening state only after the app has confirmed that listening began for that dictation; if no confirmation arrives within 1 second, the keyboard SHALL take the hand-off path instead. The listening state SHALL cover the letter keys and show a level indicator, the words of the phrase being spoken when the voice library gives any, Cancel and Done, each with a VoiceOver label, SHALL keep the microphone key in its place at the right end of the bar in its active color, with Cancel at the left and Done at the right in place of the keys of the bottom row except the globe, which SHALL stay in its place where the row has one, with Cancel in the place of 123, and SHALL give one haptic tap on start where haptics are on. The words of the phrase being spoken SHALL be drawn only in the keyboard and never in the host's text. No letter, suggestion or emoji key SHALL act while the listening state is shown.

#### Scenario: Start with a session on

- **WHEN** a session is on and the person taps the microphone key
- **THEN** the app is not opened and the listening state shows within 1 second

#### Scenario: Nothing in the document while speaking

- **WHEN** the person is in the middle of a phrase and its words are shown in the panel
- **THEN** the host's text, selection and cursor are exactly as they were when the phrase began

#### Scenario: The app was stopped by iOS

- **WHEN** the app is no longer running and the person taps the microphone key
- **THEN** no listening state is shown, and within 1 second the keyboard takes the hand-off path

#### Scenario: Keys under the panel

- **WHEN** the listening state is shown
- **THEN** a touch where a letter key was inserts nothing, and the globe key still switches keyboards

### Requirement: Continuous dictation, phrase by phrase

Dictation SHALL be continuous. When the voice library reports end of speech (a pause of 2.0 seconds after speech), the app SHALL finish that phrase and then start listening for the next with the microphone still open, one voice library session after another, and SHALL feed the sound captured in between to the next phrase. The keyboard SHALL insert each finished phrase as its own edit while the listening state stays up. Listening SHALL stop when:

- the person taps Done or the microphone key, which inserts every phrase of the dictation not yet inserted, including the one being spoken or recognised;
- the person taps Cancel, which discards everything of the dictation that is not yet in the document (the phrase being spoken or recognised, and one whose text was ready but not yet inserted) and leaves every inserted phrase in place, so that nothing is inserted after the tap;
- 8 seconds of sound have been heard in a phrase with no speech;
- a phrase ends as no speech;
- a phrase reaches the voice library's length limit (120 seconds), whose text is inserted first;
- the voice library reports an error;
- 5 minutes have passed since the dictation started, when the phrase being spoken is finished and inserted;
- the field or the app changes.

When listening stops, the listening indicator SHALL go away, and the keys SHALL return. The voice session SHALL end after an error and after the 5 minutes, and SHALL stay on after every other ending in this list. After the length limit or the 5 minutes the keyboard SHALL show "Voice typing stopped. Tap the microphone to start again".

#### Scenario: Three phrases

- **WHEN** the person speaks a sentence, pauses 2 seconds, speaks a second, pauses, and speaks a third and taps Done
- **THEN** each sentence appears in the field after its pause without a tap, the third after Done, in order, and the app was never opened

#### Scenario: Speech straight after a pause

- **WHEN** the person starts the next sentence at the moment the previous phrase is being finished
- **THEN** the first word of the next sentence is not lost

#### Scenario: Second tap on the key

- **WHEN** the person taps the microphone key while speaking
- **THEN** the phrase being spoken is inserted, listening stops and the keys return

#### Scenario: Cancel

- **WHEN** two phrases have been inserted and the person taps Cancel while speaking a third
- **THEN** the third is not inserted or held, the first two stay in the field, listening stops, and the next tap on the microphone key starts a new dictation without opening the app

#### Scenario: Done while a phrase is being recognised

- **WHEN** the person taps Done while "Writing…" shows for one phrase
- **THEN** that phrase is inserted when its text arrives, and then the keys return

#### Scenario: Cancel while a phrase is being recognised

- **WHEN** the person taps Cancel while "Writing…" shows for one phrase
- **THEN** that phrase is never inserted or held

#### Scenario: Cancel then a quick new dictation

- **WHEN** the person taps Cancel, while speaking or while "Writing…" shows, and at once taps the microphone key and speaks
- **THEN** listening is confirmed, the new dictation is inserted from its first word, and nothing of the cancelled phrase appears

#### Scenario: Eight seconds of silence

- **WHEN** the person stops speaking after one inserted phrase and says nothing for 8 seconds
- **THEN** listening stops and the keys return with no message

#### Scenario: Long phrase

- **WHEN** the person speaks for 120 seconds without a pause
- **THEN** that phrase is inserted, listening stops, the stopped message is shown, the keys return, and the next tap on the microphone key starts a dictation without opening the app

#### Scenario: Noisy room

- **WHEN** steady noise that the voice library takes for speech goes on after the tap
- **THEN** listening stops no later than 5 minutes after the tap, what was recognised is inserted, and the stopped message is shown

#### Scenario: Five-minute cap

- **WHEN** the person dictates with short pauses for 5 minutes
- **THEN** the phrase being spoken is inserted, the stopped message is shown, the voice session ends, the iOS microphone indicator goes off within 5 seconds, and the next tap on the microphone key opens the app

### Requirement: When nothing is heard or recognition fails

When listening stops after 8 seconds without speech, or because a phrase ended as no speech, and no phrase was inserted in that dictation, the keyboard SHALL show "Didn’t hear anything". When the voice library reports no speech for a phrase, nothing SHALL be inserted for it and listening SHALL stop. When it reports an error, or a phrase's text has not arrived 20 seconds after its sound ended, the keyboard SHALL stop listening, cancel that phrase so that its text is discarded and not held, show "Voice typing isn’t available right now", return the keys and insert nothing for it, and the voice session SHALL end. Phrases of the same dictation that were ready before the failure SHALL still be inserted. While the app can still answer and is busy with that phrase, a tap on the microphone key SHALL show the same message and SHALL NOT open the app; once it can no longer answer, the tap SHALL take the hand-off path, and the app SHALL start no session until that recognition has returned. While a phrase is being recognised the panel SHALL show "Writing…".

#### Scenario: Silence from the start

- **WHEN** the person taps the microphone key and says nothing for 8 seconds
- **THEN** "Didn’t hear anything" is shown, the keys return and no character is inserted

#### Scenario: Noise that is not speech

- **WHEN** the person coughs once after one inserted phrase and the voice library ends that phrase as no speech
- **THEN** nothing is inserted for it, listening stops and the keys return with no message

#### Scenario: Error

- **WHEN** the voice library reports an error during the second phrase
- **THEN** the first phrase stays in the field, the message is shown, the keys return, the voice session ends and the iOS microphone indicator goes off within 5 seconds

#### Scenario: No result

- **WHEN** a phrase's text does not arrive within 20 seconds
- **THEN** the message is shown, the keys return, and text that completes later is neither inserted nor offered as "Insert dictation"

#### Scenario: Tap straight after a failure

- **WHEN** the person taps the microphone key while the app still answers and is finishing the phrase that timed out
- **THEN** the message is shown again and the app is not opened

### Requirement: When the session ends

A session SHALL end when: the chosen time has passed with no dictation, whether the app is in front or not (1 hour by default; the app SHALL offer 5 minutes, 15 minutes and 1 hour, and no longer or unlimited choice), or 5 minutes whatever was chosen while the device has no passcode; the voice library reports an error, or a phrase's text has not arrived in 20 seconds; a dictation reaches 5 minutes; the person taps End in the app, in the keyboard's settings or in the Live Activity; the device locks, where it has a passcode; a call, Siri, an alarm or another app interrupts or takes the microphone; an audio device is connected or disconnected; or iOS stops the app, as it does when microphone permission is withdrawn. iOS does not tell an app of a lock on a device without a passcode, so there the session ends by the 5 minutes. The app's voice screen SHALL then show "This device has no passcode, so the microphone turns off after 5 minutes without use." in place of the choice, which SHALL be kept for when a passcode is set. Memory pressure SHALL end a session only when no dictation is in progress. When a session ends the app SHALL stop the microphone, so that the iOS microphone indicator goes off within 5 seconds, and SHALL call the voice library's unload once any dictation in progress has been finished. After a session ends, the next tap on the microphone key SHALL take the hand-off path.

#### Scenario: Timeout

- **WHEN** a session with the default length has had no dictation for 1 hour
- **THEN** the session ends and the microphone indicator goes off

#### Scenario: Shorter choice

- **WHEN** the person has chosen 5 minutes in the app and a session has had no dictation for 5 minutes
- **THEN** the session ends and the microphone indicator goes off

#### Scenario: Dictation restarts the clock

- **WHEN** a session has the default length and a dictation finishes 50 minutes after the previous one
- **THEN** the session stays on for 1 more hour

#### Scenario: Lock

- **WHEN** a device with a passcode locks during a session, by the side button or by itself
- **THEN** the session ends, and after unlocking a tap on the microphone key opens the app

#### Scenario: No passcode

- **WHEN** the device has no passcode, 1 hour is chosen, and a session has had no dictation for 5 minutes, with the screen locked or not
- **THEN** the session ends and the microphone indicator goes off

#### Scenario: End from the keyboard

- **WHEN** the person opens the keyboard's settings during a session and taps End voice typing
- **THEN** the session ends without opening the app and the row no longer offers End

### Requirement: Interruptions during a dictation

When the session ends during a dictation for any reason other than the app being stopped by iOS, or the keyboard is hidden, or the person leaves the host app or moves to another document or another field of the same document, or the app has had no request from the keyboard for 3 seconds, listening SHALL stop and the phrase being spoken SHALL be recognised and treated as a finished phrase. The app SHALL keep itself running until that recognition is complete. While the voice session goes on, the text SHALL be delivered or held as described under "Text that could not be inserted". When the voice session itself has ended, the app SHALL keep the text available to the keyboard only for as long as iOS lets it run, SHALL NOT store it, and the text SHALL be lost after that; the keyboard SHALL then show "Voice typing stopped. Tap the microphone to start again" and SHALL NOT offer "Insert dictation". When the app is stopped by iOS during a dictation, the keyboard SHALL show "Voice typing stopped. Tap the microphone to start again" within 3 seconds and return the keys. When the field stops being one where the microphone key is shown, or the typing mode becomes English, during a dictation, listening SHALL stop and the phrase being spoken SHALL be discarded. Phrases already inserted SHALL NOT be changed by any of these.

#### Scenario: Phone call

- **WHEN** a call arrives while the person is dictating
- **THEN** listening stops, the words said before the call are recognised, and they are inserted if the keyboard is still shown in the same document

#### Scenario: Lock

- **WHEN** a device with a passcode locks while the person is dictating, and they unlock and open the keyboard 60 seconds later, after iOS has suspended the app
- **THEN** the session has ended, the words said just before the lock are not offered, no trace of them is stored, and the keyboard shows the stopped message

#### Scenario: Keyboard hidden

- **WHEN** the person hides the keyboard or switches to another app while dictating
- **THEN** listening stops within 3 seconds, the session stays on, and the text is held and not written anywhere

#### Scenario: Another field in the same document

- **WHEN** the person taps a second input on the same web page during a dictation, at least half a second before a phrase is ready, the host reports the same document for both, no text is selected, and the text around the cursor is not the same in both
- **THEN** listening stops before the next phrase is inserted, no phrase is inserted into the second input, and the phrase being spoken is held

#### Scenario: The host tells the keyboard nothing

- **WHEN** in Safari the first phrase was inserted into one box and the person taps an empty box of the same page, and iOS goes on reporting the first box
- **THEN** the keyboard makes iOS read the field again before it takes the next phrase, sees another text, stops listening and inserts nothing into the second box

#### Scenario: A busy web page answers late

- **WHEN** a phrase was inserted in a web page, the person changed nothing, and iOS reports the text from before the insertion for less than 1.5 seconds more
- **THEN** listening goes on and the next phrase is inserted after it

#### Scenario: Two empty boxes

- **WHEN** the person starts to dictate in an empty box and taps another empty box of the same page before the first phrase is inserted
- **THEN** the keyboard may insert the phrase into the box that has the cursor, because iOS reports nothing that tells the two apart, and the pull request says so

#### Scenario: App stopped

- **WHEN** iOS stops the NepType app during a dictation
- **THEN** the keyboard shows the stopped message, inserts nothing more, and the keys work again

#### Scenario: Field turns secure

- **WHEN** the host reports a secure field while the person is dictating
- **THEN** listening stops, the phrase being spoken is not inserted or held, and the microphone key is gone

### Requirement: Text returns in memory and each phrase is one edit

Each phrase's transcript SHALL pass from the app to the keyboard in memory only, over a channel that only NepType's app and keyboard can reach; it SHALL NOT be written to App Group storage, any other file, the keychain or the clipboard. Before listening starts, a word being composed SHALL be left in the field as typed. For each finished phrase, the keyboard SHALL read the text around the cursor again, obtain the text to insert from the typing engine's voice text call as `voice-typing-core` specifies, with the current typing mode and the flags from the two voice settings and the keyboard's existing Nepali digits and "Space before ।" settings, and insert it with a single edit at the cursor, replacing a selection if there is one. It SHALL insert only if its voice panel is still shown, the document is the one where the dictation started, the field is still one where the microphone key is shown and has the input traits the dictation started with, the text around the cursor, which the keyboard SHALL make iOS read again before each phrase without moving the cursor or changing the text, except while text is selected, is the text it last knew there, and, for each phrase after the first, the text the host reports before the cursor still agrees with the phrase inserted last; when the host reports no text before the cursor, that last condition SHALL NOT apply. While text is selected the keyboard SHALL NOT make the cursor move that lets iOS read the field again, so that the selection stays as it is; the other conditions SHALL still apply. While the host reports no document identifier during a dictation, that alone SHALL NOT count as a change of document, and the keyboard SHALL take no phrase until the identifier is back. The app SHALL forget a phrase only after the keyboard has confirmed that it was inserted or discarded, so that a phrase is never lost between the two while the app runs, and never inserted a second time without a tap by the person. It SHALL NOT change any other text in the field.

#### Scenario: Insert in the middle of text

- **WHEN** the cursor is between two words and a phrase finishes
- **THEN** the engine's output appears at the cursor, the text before and after is otherwise unchanged, and the cursor is at the end of the inserted text

#### Scenario: Word being composed

- **WHEN** the person has typed "namas" without finishing the word and taps the microphone key
- **THEN** "namas" stays in the field as typed, and the dictated text is inserted after it

#### Scenario: Mixed Nepali and English

- **WHEN** the engine's output is Nepali text with an English word in Latin letters
- **THEN** exactly that output is inserted

#### Scenario: Selection

- **WHEN** a word is selected when the first phrase finishes
- **THEN** the inserted text replaces the selection in one edit

#### Scenario: Selection kept until the phrase

- **WHEN** a word is selected when listening starts, and the person is still speaking the first phrase
- **THEN** the same word stays selected, and nothing in the field changes

#### Scenario: Document identifier missing during a dictation

- **WHEN** the host reports no document identifier for a moment while a phrase is ready, and then the same one as before
- **THEN** listening goes on, and the phrase is inserted once the identifier is back

#### Scenario: Host reports no text

- **WHEN** the host reports no text before the cursor and the person dictates three phrases
- **THEN** all three are inserted in order and listening does not stop because of the missing text

#### Scenario: Reply lost

- **WHEN** the keyboard asks for a phrase and stops before inserting it
- **THEN** the app still holds the phrase, and it is offered as "Insert dictation"

#### Scenario: Not twice

- **WHEN** the keyboard has inserted a phrase and asks again
- **THEN** it gets the next phrase or none, never the same one

#### Scenario: Nothing stored

- **WHEN** ten dictations have been inserted and the app's, the keyboard's and the App Group's folders and defaults are inspected
- **THEN** none of them holds any dictated text

### Requirement: Undo after dictation

Each inserted phrase SHALL be one undo step. When listening stops after at least one phrase was inserted, the suggestion bar SHALL show an Undo control until the next key press, cursor move, field change or dictation. Each tap on Undo SHALL remove the latest phrase of that dictation still in place and put back a selection it replaced, and only if, in the same document, the text the host reports before the cursor agrees with that phrase over the shorter of the two and that agreeing part is the whole phrase or at least 8 characters; otherwise Undo SHALL change nothing and disappear. When the engine's result for the latest phrase has an unchanged-transcript candidate, the bar SHALL also offer it, in the place where the keyboard offers the typed Roman word back, and a tap SHALL replace that phrase with it under the same check.

#### Scenario: Undo at once

- **WHEN** one phrase was inserted and the person taps Undo
- **THEN** the field is exactly as it was before the dictation

#### Scenario: Undo phrase by phrase

- **WHEN** three phrases were inserted and the person taps Undo twice
- **THEN** the third and then the second phrase are removed and the first remains

#### Scenario: Long phrase

- **WHEN** a three-sentence phrase is inserted in a host that reports only the last sentence before the cursor, and the person taps Undo
- **THEN** all three sentences are removed and nothing else

#### Scenario: Undo after replacing a selection

- **WHEN** the first phrase replaced a selected word and the person taps Undo
- **THEN** the dictated text is removed and the word is back

#### Scenario: Unchanged transcript

- **WHEN** the engine's result has an unchanged-transcript candidate and the person taps it in the bar
- **THEN** the inserted phrase is replaced by the unchanged transcript

#### Scenario: No candidate

- **WHEN** the engine's result has no candidate
- **THEN** only Undo is offered

#### Scenario: Host reports no text

- **WHEN** the host reports no text before the cursor and the person taps Undo
- **THEN** nothing is deleted and the control disappears

#### Scenario: Text changed first

- **WHEN** the person moves the cursor after the insertion
- **THEN** the controls are gone and no text can be removed by them

### Requirement: Text that could not be inserted

When a finished phrase cannot be inserted under the rules above, the keyboard SHALL write nothing and the app SHALL hold it, with any later phrases of the same dictation, in memory for at most 5 minutes. While text is held, the idle suggestion bar in a field where the microphone key is shown SHALL offer "Insert dictation" in the place of the paste chip, with a control to dismiss it. A tap SHALL take the held phrases from the app in order, which SHALL work for a keyboard instance that iOS started after the dictation, prepare them with the engine for that field in order, each with the output so far as the text before it so that the engine makes the spacing between them, and insert the joined output at the cursor as one edit and one Undo step (a departure from core's one edit for each phrase, listed in `design.md`); dismissing it, 5 minutes passing, or the app stopping SHALL discard them. Text SHALL be held for no more than one dictation; a newer one replaces it. Holding SHALL apply only while the voice session goes on. The held text SHALL NOT be shown in the bar.

#### Scenario: Offered after returning

- **WHEN** the person left the host app while dictating and opens the keyboard again in a text field 2 minutes later
- **THEN** "Insert dictation" is offered, and a tap inserts the text

#### Scenario: Keyboard was restarted

- **WHEN** iOS stopped the keyboard extension after the dictation and starts a new one while the app still holds the text
- **THEN** the new instance offers "Insert dictation" and a tap inserts the text

#### Scenario: Different document

- **WHEN** a phrase finishes after the person moved to another document with the keyboard open
- **THEN** nothing is inserted there by itself and "Insert dictation" is offered

#### Scenario: Too old

- **WHEN** the keyboard opens 6 minutes after the dictation
- **THEN** nothing is offered and the app no longer holds the text

#### Scenario: App stopped

- **WHEN** iOS stops the app while text is held
- **THEN** nothing is offered and no trace of the text remains

#### Scenario: Secure field

- **WHEN** the keyboard opens in a secure field while text is held
- **THEN** nothing is offered there

### Requirement: The session is visible and can be ended anywhere

While a session is on, the app SHALL show a Live Activity that reads "NepType voice typing (Beta) is on" with an End button, the microphone key SHALL be drawn in its active color, and the keyboard's settings SHALL show an "End voice typing" row. The device's microphone SHALL stay open, with the iOS indicator, for the whole session, also between dictations and after listening has stopped by itself; `voice-typing-core`'s rule for a platform that cannot reopen the microphone by itself allows this. If Live Activities are turned off for NepType, the session SHALL still work. The Live Activity SHALL be removed within 5 seconds of the session ending.

#### Scenario: End from the Live Activity

- **WHEN** the person taps End in the Live Activity while using another app
- **THEN** the session ends, the microphone indicator goes off and the Live Activity disappears

#### Scenario: Live Activities off

- **WHEN** Live Activities are off for NepType and a session starts
- **THEN** dictation works and no Live Activity is shown

#### Scenario: Key shows the session

- **WHEN** the keyboard appears while a session is on, and appears again after the session has ended
- **THEN** the microphone key is in its active color the first time and its normal color the second

### Requirement: When voice typing cannot work

If the model or the voice library cannot be loaded, or the session cannot start, the app's voice screen SHALL say "Voice typing isn’t available right now" and no session SHALL start; and typing SHALL be unaffected. When the app was opened by a hand-off, it SHALL open the channel to the keyboard before it tries to start the session, and after a failed start SHALL keep the channel open, with the microphone closed, for as long as iOS lets it run and no longer than 30 seconds, and answer with the reason (microphone refused, first-use steps not finished, model could not load, not supported or busy). When the keyboard is shown again while its note of the hand-off is still valid, it SHALL show "Voice typing isn’t available right now" and then the keys if the app gives a reason other than unfinished steps, or if nothing answers within 1 second; it SHALL show the keys with no message if the first-use steps are not finished. In each case it SHALL delete its note. The reason SHALL NOT be stored, except for the load-failure mark below. After a load failure the app SHALL set a mark that holds no text, which it clears each time it starts, and the keyboard SHALL show no microphone key while the mark is set. The keyboard and the app SHALL NOT crash or hang in any of these cases.

#### Scenario: Model damaged

- **WHEN** the model file is present but cannot be loaded, and the person taps the microphone key
- **THEN** the app shows the message, the keyboard shows it on return and goes back to the keys without a microphone key, and typing works

#### Scenario: Microphone refused, back at once

- **WHEN** the microphone key opened the app, the person refuses the microphone and swipes back within a few seconds
- **THEN** the app answers that the microphone was refused, the keyboard shows "Voice typing isn’t available right now" and then the keys, and the next tap opens the app again

#### Scenario: No session and no answer

- **WHEN** the start failed and the person comes back after iOS has suspended or ended the app, within 3 minutes of the tap
- **THEN** the keyboard shows the same message after at most 1 second, does not wait further, and nothing about the reason is found in storage

#### Scenario: Not enough memory

- **WHEN** iOS reports memory pressure to the app during a session with no dictation in progress
- **THEN** the session ends and the model is unloaded

### Requirement: Other sound and the microphone used

Starting a session or a dictation SHALL NOT stop or pause sound that another app is playing. The app SHALL record from the device's built-in microphone even when a Bluetooth audio device is connected. It SHALL give the voice library only sound at 16000, 44100 or 48000 Hz; at any other input rate the app SHALL convert the sound to 16000 Hz in memory first.

#### Scenario: Another input rate

- **WHEN** iOS delivers the microphone's sound at 24000 Hz
- **THEN** the app converts it to 16000 Hz, the voice library accepts the session, and the dictation gives text

#### Scenario: Music playing

- **WHEN** music is playing from another app and the person dictates
- **THEN** the music keeps playing throughout

#### Scenario: Bluetooth headphones

- **WHEN** Bluetooth headphones are connected before a session starts and the person dictates
- **THEN** sound is taken from the built-in microphone and the headphones stay in their music mode

### Requirement: Memory, speed and battery limits

The reference device SHALL be the real iPhone used for the device experiment, named with its iOS version in the results, and every limit here is unverified until measured on it. A simulator run SHALL NOT count as a measurement of any of these limits, and a measured value SHALL be reported for that iPhone model only, with slower iPhones named as unmeasured. On the reference device: the app's memory during a session SHALL be no more than 100 MB above the app without a session, measured during a phrase of 30 seconds as `voice-typing-core` measures it; the model SHALL load within 4 seconds; the text of a phrase with 15 seconds of speech SHALL be inserted within 1.5 seconds of the end of the phrase; the listening screen SHALL be ready within 6 seconds of the app opening from the keyboard; the keyboard extension's memory while listening SHALL be no more than 3 MB above the same build with voice typing switched off; and a session with no dictation SHALL use no more than 2% of the battery in 15 minutes and no more than 8% in 1 hour, the default session length, with the screen on in another app. With no session on, voice typing SHALL add no background activity to the app, and the model SHALL NOT be loaded before the first session or practice starts.

#### Scenario: Measured on the reference device

- **WHEN** the measurements are taken on the reference device with a release build
- **THEN** each value is within its limit, and the values are written in the pull request

#### Scenario: Not yet measured

- **WHEN** a limit has not been measured on the reference device
- **THEN** the pull request says so and the limit is not described as met

#### Scenario: Test build without measurements

- **WHEN** a test build with voice typing goes to testers through TestFlight, and speed or memory has not been measured on a real iPhone with a release build
- **THEN** voice typing is labelled Beta and the build's test notes say that speed and memory were not measured on real hardware

#### Scenario: Public release

- **WHEN** a version with voice typing is released to the public
- **THEN** speed, memory and battery have been measured on the reference device, and the release notes name that iPhone model

#### Scenario: No session

- **WHEN** the app is in the background with no session on, also after a practice
- **THEN** it holds no audio session, the microphone indicator is off and the model is not loaded

### Requirement: Privacy of sound and text

Sound SHALL be processed only in the NepType app on the device, SHALL NOT be written to storage and SHALL NOT be sent anywhere. The only things voice typing writes to shared storage SHALL be the hand-off stamp, the voice typing switch and the load-failure mark, none of which holds text or sound. Transcripts and dictated text SHALL exist only in the memory of the app and the keyboard, and SHALL NOT appear in any file, defaults, keychain, log, analytics, crash report or the clipboard. Requests from any process other than NepType's keyboard SHALL NOT be able to start, stop, cancel or read a dictation. The keyboard extension SHALL have no network code and no code that sends analytics, and an automated check SHALL fail the build if it gains any. The voice library that is linked into the app SHALL pass `voice-typing-core`'s check of imported network symbols, for the device and the simulator, and a load, a phrase and an unload with the real library and model inside the app SHALL create, change and delete no file.

#### Scenario: No audio or text files

- **WHEN** ten dictations have been made and the app's and the App Group's folders are listed
- **THEN** no file in them holds sound or dictated text

#### Scenario: Real library in the app

- **WHEN** the app's simulator test recognises a recorded phrase with the staged library and model, and the app's and the App Group's folders are compared before and after
- **THEN** no file was created, changed or deleted

#### Scenario: First use offline

- **WHEN** the app is installed, the phone is put in airplane mode, and the person then practises and dictates for the first time
- **THEN** both give text

#### Scenario: Another app tries to interfere

- **WHEN** an app outside NepType's App Group posts the session hint notification or tries to reach the voice channel during a dictation
- **THEN** the dictation continues, nothing is cancelled or started, and no text is given to it

#### Scenario: Keyboard stays offline

- **WHEN** the check for network code and analytics senders runs over the keyboard extension's sources and linked frameworks
- **THEN** it passes, and it fails when a network call is added to a keyboard file

### Requirement: Privacy text and store declarations

The version that ships voice typing SHALL change the privacy policy in English and Nepali to say: typing does not require Full Access; voice typing requires the microphone and Full Access; speech is turned into text on the device by the NepType app; no sound is saved or sent; voice typing can be practised in the app, where the microphone is open for one phrase and the text is not kept or counted; the microphone stays on during a voice session, for up to 1 hour without dictation unless a shorter time is chosen, always for at most 5 minutes without dictation on a device without a passcode, where locking may not end the session, and how else a session ends; dictated text that could not be inserted is held in the app's memory for at most 5 minutes and never saved; and, when analytics is on, the app sends one event per dictation that holds no sound, text or words, some of whose values the keyboard works out on the device and hands to the app. The section SHALL be headed with "Beta" ("बिटा" in the Nepali text). This version ships together with the other platforms' versions. The Mac and Android changes carry `voice-typing-core`'s voice typing section and analytics sentences. This version SHALL add the iOS statements and reword the sentences of those changes that iOS makes untrue, in both languages and in the wording `design.md` gives under "Privacy policy edit" or the text the maintainer approves in its place, so that the policy says: that the keyboard extension sends nothing itself; that on iPhone and iPad the keyboard and the app work out the event's ranges on the device and the keyboard hands its part over without saving it; what the event contains, and that it shows about when the person dictated; and that on iPhone and iPad the microphone is open during a voice session. The app's `Info.plist` SHALL declare the microphone usage text and the `audio` background mode. `PrivacyInfo.xcprivacy` in each target SHALL declare every required-reason API the voice code uses and SHALL add no collected data type. No network entitlement, permission or capability SHALL be added. The App Store privacy answers SHALL keep audio data as not collected, and the review notes SHALL explain the hand-off, the background audio mode and on-device recognition.

#### Scenario: Policy text

- **WHEN** the privacy pages are built
- **THEN** both languages contain the statements above and no longer say only that the keyboard "does not require Full Access" or that it has no analytics code

#### Scenario: Published sentences that iOS makes untrue

- **WHEN** the published pages say, without an exception for iPhone and iPad, that the keyboard extension does not require Full Access, that the microphone is used only while voice typing is active, or that the keyboard notes the ranges for voice typing
- **THEN** this version rewords them in both languages so that they are true for iPhone and iPad and still true for the other platforms

#### Scenario: Time of the event

- **WHEN** the privacy pages are built for this version
- **THEN** both languages say that a voice typing event shows about when the person dictated

#### Scenario: Declarations

- **WHEN** a release build is inspected
- **THEN** the app's `Info.plist` has the microphone usage text and the `audio` background mode, the keyboard's has neither, and the privacy manifests list no audio data type

### Requirement: Screenshots in the pull request

Each pull request that adds or changes a voice typing screen SHALL show in its description, on an iPhone SE (2nd generation) and an iPhone 18 Pro Max, in light and dark appearance where the screen follows it (setup and the app's own screens are always dark): the keyboard with the microphone key, each keyboard voice state, the voice group in the keyboard's settings, the "Insert dictation" chip, the Undo control, each state of the practice page, the voice typing card in the app's settings, each app voice screen and the Live Activity (in Notification Center on the iPhone SE, which has no Dynamic Island). The pictures MAY be taken on the simulator. They SHALL be committed to the `pr-screenshots` branch under `pr<number>/`, SHALL use sample Nepali text and SHALL show no personal data.

#### Scenario: Pull request with the keyboard states

- **WHEN** the pull request that adds the keyboard's voice states is opened
- **THEN** its description links pictures of every state on both phone sizes from the `pr-screenshots` branch

### Requirement: Beta label

Every place that introduces, describes or switches on voice typing SHALL call it "Beta", and "बिटा" in Nepali text: the microphone key's accessibility label, the Full Access panel, the voice group in the keyboard's settings, the practice page in every state but success, the voice typing card in the app's settings, the title of the app's voice screen, the Live Activity, the privacy policy section, the App Store description and "What's New" text, and the release notes. The wording SHALL be taken from `voice-typing-core`'s shared strings file.

#### Scenario: In the keyboard

- **WHEN** VoiceOver reads the microphone key, and the person opens the keyboard's settings
- **THEN** the key is read as "Voice typing, Beta" and the group is headed "Voice typing (Beta)"

#### Scenario: In the app

- **WHEN** the voice screen, the practice page in its start state or the voice typing card is shown
- **THEN** "Beta" stands in or beside its title

#### Scenario: Nepali text

- **WHEN** the Nepali privacy page is built
- **THEN** its voice typing section contains "बिटा"

#### Scenario: Store and release text

- **WHEN** the version that ships voice typing is submitted
- **THEN** the App Store description, "What's New" and the release notes call voice typing Beta

### Requirement: Voice settings in the keyboard

The keyboard's settings SHALL have a group "Voice typing (Beta)" with two switches, "English words in English" and "Numbers as digits", and a line that says voice typing is turned on and off in the NepType app. The group SHALL have no switch for voice typing itself. Both SHALL be on by default and SHALL be passed to the engine's voice text call as flags with the values 1 and 2. The keyboard SHALL also pass the value 4 when its existing Nepali digits choice is in effect, which is in All Nepali mode with "Nepali digits" on, and in Traditional mode whatever that switch was saved as, and SHALL add no new switch for it. It SHALL pass the value 8 when its existing "Space before ।" setting is on. The settings SHALL be kept in the keyboard's own storage and SHALL work without Full Access. The group SHALL be absent when voice typing is switched off in the app, when the keyboard is not built for arm64 and when `voice-model.bin` is not in the app.

#### Scenario: Defaults

- **WHEN** a phrase is inserted for the first time, in Nepali + EN mode
- **THEN** the engine was called with flags 3

#### Scenario: One switch off

- **WHEN** the person turns "Numbers as digits" off and dictates in Nepali + EN mode
- **THEN** the engine is called with flags 1, and the choice is still off after the keyboard is closed and opened again

#### Scenario: Both off

- **WHEN** both switches are off in Nepali + EN mode
- **THEN** the engine is called with flags 0

#### Scenario: Nepali digits in All Nepali

- **WHEN** a phrase is inserted in All Nepali mode with both switches on, once with "Nepali digits" on and once with it off
- **THEN** the engine is called with flags 7 and then with flags 3

#### Scenario: Traditional mode

- **WHEN** the mode is Traditional and "Nepali digits" was saved off
- **THEN** the flags passed include the value 4

#### Scenario: Nepali digits do not apply in Nepali + EN

- **WHEN** "Nepali digits" is on and a phrase is inserted in Nepali + EN mode
- **THEN** the flags passed do not include the value 4

#### Scenario: Space before ।

- **WHEN** a phrase is inserted once with "Space before ।" on and once with it off
- **THEN** the flags include the value 8 the first time and not the second

### Requirement: English mode has no NepType dictation

In English mode the keyboard SHALL show no microphone key and SHALL NOT offer "Insert dictation". The keyboard SHALL NOT claim to start the system's dictation: iOS gives a keyboard extension no way to start it (unverified on a device). The engine's voice text call SHALL never be made with the English mode value. Once per install, the first time English mode is in use in a field where the microphone key would be shown in another mode, and only after the person has inserted dictated text with NepType at least once and voice typing is switched on, the idle suggestion bar SHALL show a hint with a control to dismiss it: "For English dictation, use the microphone below the keyboard" where iOS draws the row with the globe and its own microphone below the keyboard, and "For English dictation, use the microphone on Apple's keyboard" elsewhere. The hint SHALL wait while the paste chip is shown, SHALL start nothing, SHALL go away when dismissed, on any key press and when the keyboard is hidden, and SHALL NOT appear again.

#### Scenario: Mode changed while listening

- **WHEN** the typing mode becomes English during a dictation
- **THEN** listening stops, the phrase being spoken is discarded and the microphone key is gone

#### Scenario: Hint shown once

- **WHEN** a person who has dictated with NepType switches to English mode in a message field, dismisses the hint, and later switches to English mode again, also after iOS restarted the keyboard
- **THEN** the hint is shown the first time only

#### Scenario: No hint without voice typing

- **WHEN** a person who has never dictated with NepType, or who switched voice typing off in the app, uses English mode
- **THEN** no hint is shown and the keyboard is as it is today

#### Scenario: No hint in a literal field

- **WHEN** English mode is in use in a URL or password field
- **THEN** no hint is shown and it is still shown later in the first ordinary field

#### Scenario: Held text in English mode

- **WHEN** text is held and the keyboard is in English mode
- **THEN** "Insert dictation" is not offered until the mode is Nepali + EN or All Nepali, within the 5 minutes

### Requirement: The model is not named

No source file, string, test or spec of the iOS app or keyboard SHALL contain the model's name, size or hash. The app SHALL package the model file staged by `voice-typing-core` as `voice-model.bin` and load it by that name. The app SHALL show the value of `neptype_voice_model_id()` where it shows its version for bug reports, and SHALL use it as the model identifier in analytics.

#### Scenario: Swapping the model

- **WHEN** `voice-typing-core` stages a different model and the app is rebuilt with no change under `platforms/ios/`
- **THEN** voice typing works and the app shows the new model identifier

#### Scenario: Search for the name

- **WHEN** the files under `platforms/ios/` are searched for the model's name, size and hash
- **THEN** nothing is found

### Requirement: One content-free analytics event per dictation

The app SHALL send at most one `voice_dictation` event for each dictation (one listening period, from the tap on the microphone key until listening stops, however many phrases it inserted), only while its existing analytics switch is on, with only the fields and values of `voice-typing-core`'s shared analytics schema. The keyboard SHALL send nothing to any server; it SHALL pass what only it can know (the typing mode, which of the two word rules were switched on, which phrases it inserted, why it stopped listening, whether the transcript was restored, the outcome and the edited share) to the app in memory as list values, never as text. `outcome` and `edited_share` SHALL be measured over everything the dictation inserted, from listening stopping until the field changes, the next dictation starts or 60 seconds pass, plus changes to inserted phrases that the keyboard saw while the dictation was still running. Both SHALL be `unknown` whenever the keyboard cannot tell from its own key presses and the text the host reports, cannot reach the app within 70 seconds, or the voice session is ending, and both SHALL be `none` when nothing was inserted. `ended_by` SHALL be `person` for a dictation ended with Done, the microphone key, Cancel, End, or by switching voice typing off in the app, `interrupted` for a dictation ended by a call, Siri, an alarm, another app taking the microphone, an audio device change or a lock, and `error` for one ended because a phrase's text did not arrive in 20 seconds. Sending the event SHALL NOT make the app send its app-opened event. The event SHALL NOT contain sound, any transcript or word, an exact length or count, or the app or field typed into.

#### Scenario: One event for three phrases

- **WHEN** a dictation of three phrases is ended with Done, with analytics on and the app still running
- **THEN** one `voice_dictation` event is sent, with `phrases` in the 2–5 range and `ended_by` `person`

#### Scenario: Two dictations in one voice session

- **WHEN** the person dictates, stops, and dictates again without the app being opened
- **THEN** two events are sent

#### Scenario: Undone

- **WHEN** listening has stopped and the person taps Undo until every phrase of the dictation is removed, within 60 seconds
- **THEN** the event has outcome `undone`

#### Scenario: Changed while dictating

- **WHEN** the host lets the person delete part of the first inserted phrase while the second is being spoken, and the keyboard sees it in the text the host reports
- **THEN** that change counts in the outcome and the edited share

#### Scenario: Cannot tell

- **WHEN** the host reports no text before the cursor, or the keyboard is hidden within 60 seconds of listening stopping
- **THEN** the event has outcome `unknown` and edited share `unknown`

#### Scenario: Nothing inserted

- **WHEN** the person taps the microphone key and says nothing for 8 seconds
- **THEN** the event has `ended_by` `silence`, `phrases` 0, and outcome and edited share `none`

#### Scenario: Session ending

- **WHEN** a device with a passcode locks during a dictation, right after a phrase was inserted
- **THEN** the event is sent before the app stops running, with `ended_by` `interrupted` and outcome `unknown`

#### Scenario: Time cap

- **WHEN** a dictation is stopped 5 minutes after it started
- **THEN** the event has `ended_by` `time_cap`, and outcome `unknown` if text was inserted, because the voice session ended with it

#### Scenario: Word rules switched on

- **WHEN** "Numbers as digits" is off, "English words in English" is on, and a dictation ends
- **THEN** the event has `rules_enabled` `loanwords`, whatever the Nepali digits setting is

#### Scenario: Analytics off

- **WHEN** "Share anonymous usage analytics" is off
- **THEN** no voice event is sent, the app tells the keyboard so when the dictation starts, the keyboard sends no report, and the app keeps no counts for an event

#### Scenario: Dictation without opening the app

- **WHEN** a voice session that began before midnight UTC is used for a dictation after it, with the app in the background
- **THEN** the `voice_dictation` event is sent and no app-opened event is sent with it

#### Scenario: Payload check

- **WHEN** the payloads of the events from ten dictations are checked against the shared analytics schema
- **THEN** every field and value is in it, and no payload holds text, an exact number of seconds or words, or a host app name

