## Purpose

Defines the person's own list of phrases and shortcuts (My words) and the use of the iPhone's Text Replacement list: how the shared engine matches, ranks and protects entries in every typing mode, the limits and the stored text, and how the iPhone keyboard edits and stores the list.

## ADDED Requirements

### Requirement: The engine owns My words
The shared engine SHALL own the matching, the order, the limits, the stored text and the merging of the iPhone's Text Replacement entries. A frontend SHALL store the text the engine returns, pass the merged entries with each `session` and `englishSuggestions` lookup, and show the screens. A phrase with any Devanagari letter SHALL be a Nepali phrase and any other an English phrase.

#### Scenario: Empty lists
- **WHEN** My words and the Text Replacement list are empty
- **THEN** every suggestion, its order and every English correction is as before this change

#### Scenario: Stored text from a newer version
- **WHEN** the stored text has a version the engine does not know
- **THEN** the text is left as stored, the list is shown but cannot be changed, and none of its entries is used

### Requirement: The iPhone's Text Replacement list
The iPhone keyboard SHALL read the system lexicon each time it appears, keep it in memory only, and pass it to the engine, which SHALL use an entry only when it fits the limits, its phrase differs from its shortcut ignoring case, and My words has no phrase of the same kind for that shortcut, while the merged list has room. These entries SHALL never be stored, shown as editable, reported or counted.

#### Scenario: A Text Replacement shortcut
- **WHEN** the iPhone's Text Replacement list has `omw` → `On my way!` and the person types `omw` and Space in English mode
- **THEN** `On my way! ` is written

#### Scenario: A contact name
- **WHEN** the lexicon holds `Maya` → `Maya` and the person types `maya` in Nepali + EN
- **THEN** the suggestions are as if the lexicon were empty

#### Scenario: My words wins
- **WHEN** My words has `neptype` → `नेप्टाइप` and the Text Replacement list has `neptype` → `नेपटाइप`
- **THEN** `नेप्टाइप` is used

### Requirement: An entry comes first in Nepali modes
In Nepali + EN and All Nepali, when the typed word matches a shortcut, the engine SHALL put its Nepali phrase first and its English phrase next, so Space writes the first, also when a phrase is not among the engine's own suggestions. The engine's own suggestions SHALL follow, and the Roman word as typed SHALL stay available. An English phrase in lower case SHALL take the typed word's capitals; one with its own capitals SHALL be written as saved.

#### Scenario: Nepali entry
- **WHEN** My words has `neptype` → `नेप्टाइप` and the person types `NepType` and Space
- **THEN** `नेप्टाइप ` is written

#### Scenario: Both kinds in All Nepali
- **WHEN** My words has `neptype` → `नेप्टाइप` and `neptype` → `NepType`, and the person types `neptype` in All Nepali
- **THEN** `नेप्टाइप` is first, `NepType` second, and `neptype` is still offered

#### Scenario: Capitals
- **WHEN** My words has `teh` → `the` and the person types `Teh` and Space in Nepali + EN
- **THEN** `The ` is written

#### Scenario: Full stop after the word
- **WHEN** My words has `neptype` → `नेप्टाइप` and the person types `neptype.` and Space in Nepali + EN
- **THEN** `नेप्टाइप। ` is written

### Requirement: Which typed words can match
In every mode, a typed word SHALL match only when, with marks around it taken off, it is letters a–z alone with no capital after a small first letter; it is then lowercased. A web address, an email, inline code, a word with a digit, an apostrophe or a hyphen, and the Traditional layout's typing SHALL NOT match. In English mode a word in capitals SHALL be left as typed.

#### Scenario: Apostrophe
- **WHEN** My words has `well` → `वेल` and the person types `we'll`
- **THEN** the suggestions and corrections are as if My words were empty

#### Scenario: Inner capital
- **WHEN** My words has `neptype` → `नेप्टाइप` and the person types `nepType`
- **THEN** the word stays `nepType`

#### Scenario: Capitals in English mode
- **WHEN** My words has `neptype` → `NepType` and the person types `NEPTYPE` and Space in English mode
- **THEN** `NEPTYPE ` is written

### Requirement: Endings on a Nepali phrase
When the typed word is a shortcut of at least three letters followed by one joined ending the engine knows, and the shortcut has a Nepali phrase, the first suggestion SHALL be that phrase followed by the ending in Nepali. An exact shortcut SHALL win over one with an ending, and the longest SHALL win. An English phrase SHALL take no ending.

#### Scenario: Stacked ending
- **WHEN** My words has `neptype` → `नेप्टाइप` and the person types `neptypeharuko`
- **THEN** `नेप्टाइपहरूको` is the first suggestion

#### Scenario: Exact shortcut wins
- **WHEN** My words has `ram` → `राम` and `ramko` → `रामको`, and the person types `ramko`
- **THEN** the first suggestion comes from the `ramko` entry

#### Scenario: English phrase
- **WHEN** My words has only `iphone` → `iPhone` and the person types `iphoneko`
- **THEN** the suggestions are as if My words were empty

### Requirement: A matching word is never corrected away
In Nepali + EN, the engine SHALL give no automatic correction and no Nepali + EN English suggestion for a typed word that matches an entry in any way, endings included. In English mode it SHALL give no correction of its own for a typed word that is exactly a shortcut.

#### Scenario: Shortcut with an ending in Nepali + EN
- **WHEN** My words has `neptype` → `नेप्टाइप`, Auto-correct English is on, and the person types `neptypema` and Space in Nepali + EN
- **THEN** `नेप्टाइपमा ` is written, whatever correction the engine would give without the entry

#### Scenario: Kept as written
- **WHEN** My words has `neptype` → `neptype` and the person types `neptype` and Space in English mode
- **THEN** `neptype ` is written

### Requirement: Space writes an English phrase in English mode
In English mode, a shortcut's English phrase that differs from the typed word after the capitals rule SHALL be the first suggestion, and Space SHALL write it with Auto-correct English on or off, the typed word one tap away. The reply SHALL mark it as from My words. Not in secure, literal or autocorrection-off fields. Once the typed word is restored, Space SHALL keep it until the entry is saved again or iOS loads the keyboard again. English mode SHALL never offer a Nepali phrase.

#### Scenario: Restored once
- **WHEN** `iphone` was replaced by `iPhone` and the person tapped the restore pill, and later types `iphone` and Space in English mode
- **THEN** `iphone ` is written and `iPhone` was the first suggestion

#### Scenario: Auto-correct English off
- **WHEN** My words has `iphone` → `iPhone`, Auto-correct English is off, and the person types `iphone` and Space in English mode
- **THEN** `iPhone ` is written and `iphone` is offered to restore

#### Scenario: Field with autocorrection off
- **WHEN** My words has `iphone` → `iPhone` and the person types `iphone` and Space in English mode in a field that turns autocorrection off
- **THEN** `iphone ` is written

### Requirement: English mode suggests a phrase for its first letters
While two or more letters typed in English mode, meeting the matching rule and not in capitals, are the start of a shortcut with an English phrase, that phrase SHALL be the first suggestion and SHALL NOT be written by Space.

#### Scenario: First letters
- **WHEN** My words has `neptype` → `NepType` and the person types `nep` and Space in English mode
- **THEN** `NepType` was the first suggestion and `nep ` is written

### Requirement: Entries win over learned choices
An entry's phrases SHALL stay ahead of a learned word for the same letters. Picks SHALL NOT change an entry. After an entry is deleted, the learned word for its shortcut SHALL come first again where it leads.

#### Scenario: Learned word for the same shortcut
- **WHEN** the keyboard has learned another word for `neptype` and My words has `neptype` → `नेप्टाइप`
- **THEN** `नेप्टाइप` is first and the learned word is still offered after it

#### Scenario: Deleting the entry
- **WHEN** a learned word leads for `neptype` and the person deletes the entry for `neptype`
- **THEN** the learned word comes first for `neptype`

### Requirement: Limits on an entry
The engine SHALL accept an entry only when its shortcut has 2 to 32 letters a–z, stored lowercase, and its phrase has 1 to 64 characters with only single spaces inside, no line breaks or control characters but ZWJ and ZWNJ, and no Latin mixed with Devanagari. A phrase MAY equal its shortcut. A blank shortcut SHALL be allowed only for an English phrase that is a valid shortcut, and SHALL be its letters lowercased. A refused entry SHALL get a reason.

#### Scenario: Blank shortcut
- **WHEN** the person saves the phrase `iPhone` with no shortcut
- **THEN** it is stored as `iphone` → `iPhone`

#### Scenario: Refused entries
- **WHEN** the person tries to save the shortcut `m`, a shortcut with a digit, the phrase `नेप्टाइप` with no shortcut, or `iphone` → `iPhoneको`
- **THEN** it is not saved and the reason is shown

### Requirement: Size of the list
A shortcut SHALL hold at most one Nepali phrase and one English phrase. The merged list SHALL hold at most 256 entries, My words first.

#### Scenario: Second phrase of the same kind
- **WHEN** My words has `neptype` → `नेप्टाइप` and the person saves `नेपटाइप` for `neptype`
- **THEN** the keyboard asks before replacing `नेप्टाइप`

#### Scenario: Full list
- **WHEN** My words has 256 entries and the person adds a new one
- **THEN** it is not saved and the keyboard says the list is full

### Requirement: Nothing is added unless the person asks
An entry SHALL be added, changed or removed only by the person's own Save, Edit or Delete.

#### Scenario: Repeated picks
- **WHEN** the person picks the same suggestion for a word many times
- **THEN** no My words entry is added

### Requirement: Editing on iPhone without Full Access
The iPhone keyboard SHALL let the person add, edit and delete entries inside the keyboard, from Settings → My words, with or without Full Access, in a form with the fields Phrase and then Shortcut. Edits SHALL apply from the next suggestion shown, including for the word being typed, and a save SHALL lift an earlier refusal of the engine's own correction for its shortcut.

#### Scenario: Add from settings
- **WHEN** Full Access is off and the person adds the phrase `नेप्टाइप` with the shortcut `neptype` and saves
- **THEN** typing `neptype` next gives `नेप्टाइप` first

#### Scenario: Save after a restore
- **WHEN** the person restored `iphone` after a correction in English mode, then saves `iPhone` for `iphone`, and types `iphone` and Space
- **THEN** `iPhone ` is written

### Requirement: Add to My words while typing on iPhone
With the Roman layout, the full suggestion list SHALL end with "Add to My words" ("Edit in My words" for a matched word), after "Wrong word?", for the word being typed or at the caret, with 2 to 32 Roman letters, never in secure or literal fields. The chevron SHALL keep its existing rule and also show in English mode for a word the engine does not know. The form SHALL open filled in from the word, as the scenarios show.

#### Scenario: Unknown English word
- **WHEN** the person types `neptype` in English mode and the engine does not know it
- **THEN** the chevron shows, and Add to My words opens the form with the phrase `neptype` and the shortcut `neptype`

#### Scenario: Known English word
- **WHEN** the person types `hello` in English mode
- **THEN** the bar is as before this change

#### Scenario: Nepali word being typed
- **WHEN** the person types `neptaaip` in Nepali + EN, opens the full suggestion list and taps Add to My words
- **THEN** the form shows the selected suggestion as the phrase and `neptaaip` as the shortcut

### Requirement: Typing in the form stays in the form
While the person types in the My words form, the keys SHALL write only into the form, SHALL NOT be reported to learning, and SHALL NOT offer "Wrong word?" or Add. The word being typed in the app SHALL be as it was when the form closes.

#### Scenario: Typing a phrase
- **WHEN** the person types `neptaaip` in the Phrase field and picks a suggestion
- **THEN** the app's text is unchanged and nothing is learned

### Requirement: The list stays on the device
My words SHALL be stored only in the keyboard's own storage, SHALL survive app updates, and SHALL be left out of device backups. No entry from either list SHALL be sent anywhere, shared with the NepType app, put in a word report, or counted in analytics. "Wrong word?" SHALL NOT be offered for a word that matched an entry.

#### Scenario: App update
- **WHEN** a newer version of NepType is installed over the old one
- **THEN** the list is unchanged

#### Scenario: Word report
- **WHEN** the word being typed matched an entry
- **THEN** the full suggestion list does not offer "Wrong word?"
