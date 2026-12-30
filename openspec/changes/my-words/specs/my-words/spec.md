## ADDED Requirements

### Requirement: A list the person fills in
NepType SHALL keep a list called My words. An entry SHALL have a spelling, which is 1 to 64 ASCII letters, and a saved word, which is what NepType writes for it. The saved word SHALL be 1 to 64 characters in Nepali letters, English letters or both, and MAY have spaces inside it. Spaces at its ends SHALL be removed. A saved word with a line break or another control character SHALL be refused, and so SHALL a spelling or saved word that is too long. The list SHALL hold at most 500 entries and one entry for a spelling, whatever its capitals. An entry SHALL be added, changed or removed only when the person asks for it.

#### Scenario: A Nepali word
- **WHEN** the person saves `neptype` → नेप्टाइप
- **THEN** the list has that entry

#### Scenario: A name of two words
- **WHEN** the person saves `rambdr` → `राम बहादुर`
- **THEN** typing `rambdr` offers `राम बहादुर` first

#### Scenario: A spelling that is not letters
- **WHEN** the person tries to save the spelling `ram1`, `ram bdr` or `राम`
- **THEN** nothing is saved and the form says "English letters only"

#### Scenario: The same spelling again
- **WHEN** `sujal` → सुजल is saved and the person saves `Sujal` → सुजाल
- **THEN** the form asks "Replace सुजल?", and nothing changes until they agree

#### Scenario: A full list
- **WHEN** the list has 500 entries and the person adds another
- **THEN** nothing is saved or removed, and the form says "List full"

#### Scenario: Learning adds nothing
- **WHEN** the person picks the same suggestion ten times
- **THEN** My words does not change

### Requirement: A saved word comes first
In Nepali + EN and All Nepali, the saved word SHALL be the first suggestion for its spelling, before the engine's own first word, a learned word and a Nepali short form. The other suggestions SHALL follow in the order they would have without it, and the letters as typed SHALL stay among them. The spelling SHALL match whatever its capitals. The saved word SHALL be written exactly as saved, except that an entry whose saved word is its spelling in small letters SHALL write the letters as typed. Marks typed around the word SHALL stay around it. A word the person selected while composing it SHALL still go before the saved word. For a word taken up again from the text, the word that was there SHALL stay first and the saved word SHALL be offered after it. Suggestions for any other spelling SHALL be unchanged, except for a saved spelling with a Nepali ending.

#### Scenario: Both Nepali modes
- **WHEN** `neptype` → नेप्टाइप is saved and the person types `neptype` in Nepali + EN or All Nepali
- **THEN** the first suggestion is नेप्टाइप, and `neptype` is among the others

#### Scenario: Any capitals
- **WHEN** `neptype` → नेप्टाइप is saved and the person types `NepType`, `Neptype` or `NEPTYPE`
- **THEN** the first suggestion is नेप्टाइप, and the letters as typed are among the others

#### Scenario: An English word
- **WHEN** `iphone` → `iPhone` is saved and the person types `iphone` and Space in either Nepali mode
- **THEN** the text is `iPhone `

#### Scenario: Keeping a word in English letters
- **WHEN** `sam` → `sam` is saved and the person types `Sam` in All Nepali
- **THEN** the first suggestion is `Sam`

#### Scenario: A name with capitals inside
- **WHEN** `esewa` → इसेवा is saved and the person types `eSewa`
- **THEN** the first suggestion is इसेवा, and `eSewa` is among the others

#### Scenario: A comma after the word
- **WHEN** `neptype` → नेप्टाइप is saved and the person types `neptype,`
- **THEN** the first suggestion is `नेप्टाइप,`

#### Scenario: Before a short form
- **WHEN** `da` → दा is saved and the person types `da.`
- **THEN** the first suggestion is `दा।`, and `डा.` is among the others

#### Scenario: A short form in the pad
- **WHEN** `da` → दा is saved and the person types `da. ram` in the pad
- **THEN** the text is `दा। राम`

#### Scenario: A word taken up again
- **WHEN** `ram` → रामु is saved and the person goes back into राम in the text
- **THEN** राम stays the first choice and रामु is among the others

#### Scenario: Traditional mode
- **WHEN** the person types in Traditional
- **THEN** My words changes nothing

#### Scenario: An empty list
- **WHEN** My words has no entries
- **THEN** every suggestion, correction and output is the same as before this feature

### Requirement: A saved word beats what was learned
A saved word SHALL come first whatever was learned for its spelling, and SHALL NOT fade or move down because of time or picks. Only editing or deleting the entry SHALL change it. Deleting an entry SHALL bring back the order there was without it, with learned choices as they were.

#### Scenario: Learned before
- **WHEN** शुजल comes first for `sujal` because it was picked twice, and the person saves `sujal` → सुजाल
- **THEN** सुजाल comes first and शुजल is the next suggestion

#### Scenario: Other picks do not move it
- **WHEN** `sujal` → सुजाल is saved and the person picks शुजल for `sujal` ten times
- **THEN** सुजाल still comes first and the table of learned choices is unchanged

#### Scenario: Three years later
- **WHEN** a saved word has not been typed for three years
- **THEN** it still comes first

#### Scenario: Deleting the entry
- **WHEN** शुजल was learned for `sujal` and the person deletes the entry `sujal` → सुजाल
- **THEN** शुजल comes first again

### Requirement: Nepali endings work on saved words
When the letters typed are a saved spelling of three or more letters followed by a Nepali ending from the engine's fixed table, with or without हरू before it, the engine SHALL offer the saved word with that ending in Nepali letters. When more than one saved spelling fits, the longest SHALL be used. An entry for the whole of the letters typed SHALL go before it. The saved word with its ending SHALL come first, unless the letters typed are a word of their own. They are a word of their own when the engine's own first word for them is a common Nepali word or an English word and does not end in that ending. It SHALL then be the second suggestion, until the person has picked it often enough to be the learned word for those letters.

#### Scenario: Endings on a Nepali word
- **WHEN** `neptype` → नेप्टाइप is saved and the person types `neptypema`, `neptypeko` or `neptypeharulai` in either Nepali mode
- **THEN** the first suggestion is नेप्टाइपमा, नेप्टाइपको or नेप्टाइपहरूलाई

#### Scenario: Endings on an English word
- **WHEN** `iphone` → `iPhone` is saved and the person types `iphoneko`
- **THEN** the first suggestion is `iPhoneको`

#### Scenario: A word of its own
- **WHEN** `jan` → ज्यान is saved and the person types `janma`
- **THEN** जन्म stays the first suggestion and ज्यानमा is the second

#### Scenario: A short spelling
- **WHEN** `ra` → रा is saved and the person types `rama`
- **THEN** the suggestions are the same as without the entry

#### Scenario: Letters kept as typed
- **WHEN** `sam` → `sam` is saved and the person types `Samko`
- **THEN** the first suggestion is `Samको`

#### Scenario: An entry for the whole word
- **WHEN** `ram` → राम् and `ramko` → रामको are saved and the person types `ramko`
- **THEN** the first suggestion is रामको

### Requirement: Text that is not a word stays as typed
My words SHALL NOT change a URL, an email address, a path, an identifier, a hashtag, inline code, a number, an emoji or existing Nepali text, and SHALL NOT be used in a field where the keyboard types letters as they are.

#### Scenario: Addresses and code
- **WHEN** `neptype` → नेप्टाइप is saved and the text has `neptype.com`, `me@neptype.com`, `https://neptype.com/neptype` or `` `neptype` ``
- **THEN** each stays as typed

#### Scenario: A password field
- **WHEN** the person types `neptype` in a password, email or web address field
- **THEN** the letters go in as typed and no saved word is shown

### Requirement: English mode respects saved words
In English mode, and for English corrections in Nepali + EN, a typed word that is a saved spelling in any capitals SHALL never be corrected automatically. A typed word that is the same as a saved word SHALL NOT be either. In English mode, a saved word in English letters SHALL be the first suggestion for its spelling when it differs from what was typed. Space SHALL keep the letters as typed there. A saved word with Nepali letters SHALL NOT be offered in English mode.

#### Scenario: A name is not corrected
- **WHEN** `teh` → तेह is saved, Auto-correct English is on, and the person types `teh` and Space in English mode
- **THEN** the text is `teh `, and तेह is not offered

#### Scenario: Not corrected in Nepali + EN
- **WHEN** `teh` → तेह is saved and the person types `teh` and Space in Nepali + EN
- **THEN** the text is `तेह `

#### Scenario: An English word is offered
- **WHEN** `iphone` → `iPhone` is saved and the person types `iphone` in English mode
- **THEN** `iPhone` is the first suggestion, and Space writes `iphone `

### Requirement: The engine owns the matching
The shared engine SHALL decide which entry matches, where its word goes among the suggestions, what an entry may hold and how the list is stored. A frontend SHALL store the list as text it does not interpret, pass it to the engine, and store the text the engine returns. No frontend SHALL match, order or check entries itself.

#### Scenario: Keyboard and pad agree
- **WHEN** the same list is used on the iPhone keyboard, the Android keyboard and both typing pads, and `neptypema` is typed in each
- **THEN** each writes the same word

### Requirement: The typing pads use the list
The iPhone and Android typing pads SHALL use the same list as the keyboard on that phone. Changing the list SHALL NOT change words already in the pad's text while the pad stays open, and undo and redo SHALL work as before. A saved draft that is opened again SHALL be converted with the list as it is then. The Roman text of the draft SHALL never change.

#### Scenario: Typing in the pad
- **WHEN** `neptype` → नेप्टाइप is saved and the person types `neptype ma` in the pad
- **THEN** the text is `नेप्टाइप मा`

#### Scenario: Picking another suggestion
- **WHEN** नेप्टाइप comes first for `neptype` in the pad and the person picks `neptype`, then taps Undo and Redo
- **THEN** the text shows `neptype`, then नेप्टाइप, then `neptype`

#### Scenario: Picking the saved word
- **WHEN** the person picked `neptype` for that word in the pad and then picks नेप्टाइप
- **THEN** the text shows नेप्टाइप

#### Scenario: A picked name with capitals
- **WHEN** `esewa` → इसेवा is saved, the person picks `eSewa` and then इसेवा for `eSewa` in the pad, deletes the entry and types another word
- **THEN** the pad still shows इसेवा

#### Scenario: Deleting an entry with text in the pad
- **WHEN** the pad shows नेप्टाइप for `neptype` or इसेवा for `eSewa`, and the person deletes that entry and types another word
- **THEN** the pad still shows नेप्टाइप or इसेवा for the word that was there

### Requirement: The list in the app
On iPhone and Android the app's settings SHALL have a My words page, at the place and with the words that "Where My words is, and what it says" gives. It SHALL show the entries in alphabetical order of their spellings, each with its saved word, and let the person add, edit and delete an entry. The form SHALL have one field for the spelling and one for the saved word, and SHALL show the engine's suggestions for the spelling as choices that fill the second field. The spelling field SHALL take plain letters also when NepType is the keyboard in use. Save SHALL be off while a field is empty. Deleting SHALL ask first. Every control SHALL have a label for screen readers and a touch area of at least 44 points on iPhone and 44 dp on Android, and the page SHALL work in landscape and at the largest text size.

#### Scenario: Adding in the app
- **WHEN** the person adds `neptype` → नेप्टाइप in the app and then types `neptype` with the NepType keyboard in another app
- **THEN** the first suggestion is नेप्टाइप

#### Scenario: Editing the spelling
- **WHEN** the person changes the entry `neptyp` → नेप्टाइप to `neptype` → नेप्टाइप
- **THEN** the list has `neptype` and not `neptyp`

#### Scenario: Editing to a spelling that is taken
- **WHEN** the person changes the spelling of an entry to one that another entry has, and does not agree to replace it
- **THEN** both entries stay as they were

#### Scenario: Deleting
- **WHEN** the person deletes an entry and confirms
- **THEN** the next word typed with that spelling has the suggestions it had without the entry

#### Scenario: Plain letters in the form
- **WHEN** the person types `neptype` in "Roman" with the NepType keyboard in All Nepali
- **THEN** the field has `neptype`

### Requirement: Where My words is, and what it says
On iPhone and Android, My words SHALL be at the place below. A change that brings My words to another platform SHALL put it at that platform's place below, with the same words.

| Platform | Phase | Place |
| --- | --- | --- |
| iPhone | 1, this change | App → gear → "My words" row, just above "Rate" and "Report" |
| Android | 1, this change | App → gear → "My words" row, just above "Rate" and "Report" |
| Mac | 2 | "My words…" in the NepType menu bar icon's menu, under "Typing settings…"; in the app menu, under "Typing Settings…"; and in the keyboard's input menu, under "Report a wrong word…" |
| Windows | 2 | "My words…" in the tray icon's menu and in the pad's "More" menu, under "Report a wrong word…" |
| Linux | 3 | "My words…" in the keyboard's IBus menu, under "Space before ।"; and a "My words" button in the pad's toolbar, before the help button |
| Website | 3 | "My words" button in the pad's toolbar, before "Try an example" |

The screens SHALL have these words and no tagline, description, example, hint or other helper text:

| Screen | Words |
| --- | --- |
| List | Title "My words". Button "Add". Each row has the spelling and the saved word. Tapping or clicking a row opens Edit. An empty list has only the title and "Add". |
| Add | Title "Add". Fields "Roman" and "Word". Buttons "Save" and "Cancel". |
| Edit | Title "Edit". The same fields and buttons, and "Delete". |
| Delete question | "Delete neptype?", with the entry's spelling. Buttons "Delete" and "Cancel". |
| Replace question | "Replace नेप्टाइप?", with the present saved word. Buttons "Replace" and "Cancel". |
| Phone keyboard, full list | Row "Add word", or "Edit word" for a word that comes from My words. |
| Phone keyboard, panel | Title "Add neptype", with the letters typed. The suggestions, "Other…", "Save", and a close button that screen readers call "Close". |
| iPhone panel without Full Access | Title "Add neptype". The line "NepType → ⚙ → My words". Button "Open NepType". |

A problem SHALL be told in one of these messages: "English letters only", "Too long", "List full", "Not saved" or "Update NepType". Labels that only a screen reader speaks MAY say more. On Mac, Windows, Linux and the website, how the list is stored and whether a word can be added while typing SHALL be settled in the change for that platform.

#### Scenario: Finding My words on a phone
- **WHEN** the person opens the app on iPhone or Android and taps the gear
- **THEN** a "My words" row with no second line is just above "Rate" and "Report"

#### Scenario: An empty list
- **WHEN** the person opens My words with no entries
- **THEN** the page has the title "My words", the button "Add" and no other text

#### Scenario: Editing and deleting
- **WHEN** the person taps the row `neptype` and then "Delete"
- **THEN** the page asks "Delete neptype?" with "Delete" and "Cancel"

### Requirement: Adding a word from the keyboard
In Nepali + EN and All Nepali, the full list of suggestions for a word of 1 to 64 letters being typed SHALL have an "Add word" row. It SHALL open a panel over the keys that shows the spelling and the engine's suggestions, with the letters as typed among them. Tapping one and then Save SHALL save it. "Other…" SHALL open the app's form with the spelling filled in. Closing the panel SHALL save nothing. After Save, the word being typed SHALL show the saved word first, and nothing SHALL be written into the text until the person accepts it. The row SHALL NOT be shown in a field where letters are typed as they are, nor on Android in a field that sets `IME_FLAG_NO_PERSONALIZED_LEARNING`. When the word already comes from My words, the row SHALL be "Edit word" and SHALL open that entry in the app.

#### Scenario: Saving an offered word
- **WHEN** the person types `neptype` in Nepali + EN, opens the full list, taps "Add word", नेप्टाइप and Save
- **THEN** नेप्टाइप is saved for `neptype`, it is the first suggestion for the word being typed, and the text field has nothing more than before

#### Scenario: A word that is not offered
- **WHEN** the person taps "Other…" for `neptype` on Android, or on an iPhone with Full Access
- **THEN** the app opens the My words form with `neptype` in "Roman"

#### Scenario: Closing the panel
- **WHEN** the person closes the panel without tapping Save
- **THEN** the list is unchanged and the word being typed is as it was

#### Scenario: Private browsing
- **WHEN** the person types in an Android field that asks keyboards not to learn
- **THEN** the full list has no "Add word" row, and saved words are still offered

#### Scenario: A word that is saved
- **WHEN** `neptype` → नेप्टाइप is saved and the person opens the full list for `neptypema`
- **THEN** the row is "Edit word" and opens the entry `neptype`

### Requirement: Full Access on iPhone
The iPhone keyboard SHALL use the list without Full Access. iOS lets a keyboard save to the storage it shares with its app only with Full Access. Without it, the "Add word" panel SHALL offer no Save. It SHALL say where My words is in the app and offer to open the app. It SHALL NOT offer "Other…" then, and "Edit word" SHALL open the list and not the entry. When iOS does not open the app, that line SHALL stay on the panel. When a save fails, the panel SHALL say "Not saved".

#### Scenario: Using the list without Full Access
- **WHEN** Full Access is off and `neptype` → नेप्टाइप was added in the app
- **THEN** the keyboard offers नेप्टाइप first for `neptype`

#### Scenario: Adding without Full Access
- **WHEN** Full Access is off and the person taps "Add word"
- **THEN** the panel shows "NepType → ⚙ → My words" and "Open NepType"

#### Scenario: A save that fails
- **WHEN** the list cannot be written
- **THEN** the panel says "Not saved", and the list is as it was

### Requirement: Kept on the phone across updates
The list SHALL be stored on the phone as UTF-8 JSON text with a version number, currently 1. It SHALL survive app updates and restarts. The keyboard SHALL use a change made in the app the next time it appears, without being switched off and on. Before each change, the stored text SHALL be read again, so that a word added on the keyboard and one added in the app are both kept. The engine SHALL read missing, empty or unreadable text as an empty list and SHALL drop single entries that break the limits. It SHALL refuse a list whose version is higher than it knows. The stored text SHALL then be left as it is, no saved word SHALL be used, and the My words page SHALL say "Update NepType". When the stored text exists but cannot be read from the phone, nothing SHALL be written over it.

#### Scenario: An app update
- **WHEN** the person updates NepType
- **THEN** every entry is still there and still comes first

#### Scenario: Added in two places
- **WHEN** a word is added from the keyboard while the app's My words page is open, and another is then added on that page
- **THEN** both are in the list

#### Scenario: A list from a newer version
- **WHEN** the stored list has version 2
- **THEN** the text is not overwritten, suggestions are as without a list, and the page says "Update NepType"

#### Scenario: Storage that cannot be read
- **WHEN** the phone refuses to read the stored list, and the person tries to add a word
- **THEN** the page or panel says "Not saved", and the stored list is not overwritten

### Requirement: The list never leaves the phone
NepType SHALL send no entry, spelling, saved word or number of entries anywhere. The list SHALL NOT be in analytics, word reports, logs, phone backups, a copy made when the person moves to a new Android phone, or the link that opens the app. For a word that comes from My words, the keyboard and the typing pad SHALL NOT offer to report a wrong word. That covers a word being typed, one taken up again, one with an ending, and one part of a saved word that has spaces. A sentence that the person chooses to add to a report about another word is text they wrote and see on the form, so it MAY have a saved word in it. The spelling that "Other…" hands to the app SHALL stay in NepType's own storage or inside NepType, and SHALL be removed when the form opens or after 10 minutes.

#### Scenario: No report for a saved word
- **WHEN** `neptype` → नेप्टाइप is saved and the person opens the full list for `neptype`, for `neptypema`, or with the cursor in a नेप्टाइप written before
- **THEN** there is no "Wrong word? Tell us" row

#### Scenario: Part of a saved name
- **WHEN** `rambdr` → `राम बहादुर` is saved and the person opens the full list with the cursor in the बहादुर of a `राम बहादुर` written before
- **THEN** there is no "Wrong word? Tell us" row

#### Scenario: The pad offers no report for a saved word
- **WHEN** the cursor in the pad is on a word that comes from My words
- **THEN** "Wrong word?" is not offered for it

#### Scenario: A report about another word
- **WHEN** My words has entries and the person reports another spelling
- **THEN** the report's word and choices are the same as with an empty list

#### Scenario: Analytics
- **WHEN** usage analytics is on and the person adds, edits, uses and deletes entries
- **THEN** no event is sent for it, and no event says that a word came from My words

#### Scenario: Opening the app from the keyboard
- **WHEN** the iPhone keyboard opens the app for "Other…"
- **THEN** the link has no spelling and no word in it

### Requirement: Typing stays fast
With 500 entries, the keyboards SHALL stay within their present time budget for a key.

#### Scenario: A full list
- **WHEN** a list of 500 entries is loaded and the iPhone simulator host types its sample words
- **THEN** its key time check passes
