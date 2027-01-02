# learned-word-choices Specification

## Purpose
Defines how NepType learns the word a person picks for a Roman spelling: the rule the shared engine owns, the table each frontend stores on the device, how picks fade and give way to other words, and where the keyboards and typing pads report picks and never learn.
## Requirements
### Requirement: The engine owns learning
The shared engine SHALL decide what is learned from a picked word and which learned word comes first. A frontend SHALL only store the table of learned choices as text on the device, pass it to the engine with the current time, and store the text the engine returns. No frontend SHALL keep its own rule for saving, removing or ordering learned words. The table and the picked words SHALL never leave the device.

#### Scenario: One rule on every platform
- **WHEN** the same picks are made at the same times on the iPhone keyboard, the Android keyboard, the Mac input source, the Windows keyboard and a typing pad
- **THEN** each ends with the same table and the same first suggestion

#### Scenario: A new person
- **WHEN** nothing has been learned
- **THEN** every suggestion list is in the engine's own order

### Requirement: A pick adds to a score that fades
The engine SHALL keep, for each Roman spelling, a score for each word picked for it and the time of the last counted pick. A pick SHALL add 100 points to the picked word, up to 400. Before a pick is counted, every score of that spelling SHALL be halved for each 90 days since the last counted pick, in proportion for part of that time and rounded down. A pick less than 24 hours after the last counted pick SHALL fade nothing. The time SHALL be the Unix time in seconds given by the caller. A time earlier than the last counted pick SHALL fade nothing. A time before 1 January 2026 SHALL be taken as an unset clock: the pick is counted, nothing fades and the stored time stays. A spelling first picked with an unset clock SHALL be stored with no time, and the first pick with a set clock SHALL fade nothing and set it.

#### Scenario: Old picks count less
- **WHEN** a word has 400 points, and another word is picked for the same spelling 180 days later
- **THEN** the first word's 400 points count as 100 before that pick

#### Scenario: Recent picks keep their weight
- **WHEN** a word is picked twice on the same day
- **THEN** it has 200 points

#### Scenario: Seconds between picks
- **WHEN** a word is picked twice, three seconds apart, and the engine's own first word is picked four seconds later
- **THEN** the learned word has 150 points and still comes first

#### Scenario: A day between picks
- **WHEN** a word is picked twice, 24 hours apart
- **THEN** the first pick counts as 99 points and the word has 199

#### Scenario: The clock went back
- **WHEN** a pick arrives with a time in 2027 that is before the last counted pick
- **THEN** no score fades, the pick is counted, and that time becomes the time of the last counted pick

#### Scenario: The clock was unset
- **WHEN** a word has 200 points, a pick arrives with a time in 1970, and the next pick arrives a day after the first with the right time
- **THEN** the pick with the 1970 time is counted without fading and without changing the stored time, and the last pick fades the scores by one day only

### Requirement: A learned word comes first only when it clearly leads
For a spelling, the word with the highest score SHALL come first in the suggestions when it has at least 150 points and at least 50 points more than every other word of that spelling. Otherwise the suggestions SHALL keep the engine's own order. Whether a word leads SHALL change only when a pick is counted, never by time passing alone. A pick or use of the word that already comes first SHALL leave it with at least 150 points. The learned word is looked up by the letters of the word being typed: punctuation typed before or after the word SHALL stay around it. A learned word SHALL be moved first only where it is among the suggestions for those letters, and never for a word taken up again from the text.

#### Scenario: One pick is not enough
- **WHEN** a word other than the first suggestion is picked once
- **THEN** the suggestions keep the engine's own order

#### Scenario: Two picks
- **WHEN** the same word is picked twice within 90 days
- **THEN** it comes first for that spelling

#### Scenario: Two picks far apart
- **WHEN** the same word is picked twice, 91 days apart
- **THEN** the suggestions keep the engine's own order

#### Scenario: A pick after a long time
- **WHEN** a word that comes first is picked or used again three years later
- **THEN** it still comes first

#### Scenario: A comma after the word
- **WHEN** पानी is learned for `pani` and the person types `pani,`
- **THEN** `पानी,` comes first, on the keyboards and in the pads

#### Scenario: Not offered here
- **WHEN** a learned word is not among the suggestions for the word being typed
- **THEN** the suggestions are unchanged

#### Scenario: The Roman word as typed
- **WHEN** the Roman word itself is picked twice for a spelling in a typing pad
- **THEN** the Roman word as typed comes first for that spelling

### Requirement: Picking another word lowers a learned word
A pick SHALL take 50 points from every other word of the same spelling. A word left with no points SHALL be removed. A spelling left with nothing but the engine's own first word SHALL be removed.

#### Scenario: A stray tap
- **WHEN** a word has been picked three times and the engine's own first word is picked once 30 days later
- **THEN** the learned word still comes first

#### Scenario: A stray tap long after
- **WHEN** a word has been picked three times and the engine's own first word is picked once 80 days later
- **THEN** the suggestions keep the engine's own order, the learned word keeps its faded points, and one more pick of it puts it first again

#### Scenario: Another word takes over
- **WHEN** a word has 400 points and another word is picked three times on the same day
- **THEN** the first word still comes first after the second of those picks, and the other word comes first after the third

#### Scenario: Back to the engine's order
- **WHEN** a word has been picked twice and the engine's own first word is then picked twice on the same day
- **THEN** the suggestions keep the engine's own order, and after two more picks of the engine's own first word nothing is stored for the spelling

### Requirement: Picks that are not learned
A pick of the engine's own first word for a spelling with no stored words SHALL store nothing. The engine's own first word is the first suggestion for the spelling alone, in the typing mode of the pick, with nothing learned. A pick SHALL be ignored unless the spelling is 1 to 64 ASCII letters and the word is at most 1024 bytes with no control characters. A spelling SHALL be stored by the shape of what was typed: a word with a capital after its first letter and at least one small letter SHALL keep its capitals, with the first letter in lower case, and any other word SHALL be stored in lower case. A pick of the letters as typed for a word of two or more letters all in capitals SHALL add nothing, because it says nothing about the small letters. It SHALL take points from the other words stored for them as any pick does, so a learned word can be undone, and a spelling left with no word SHALL be removed. For such a word the engine's own first word SHALL be that of its small letters, so picking नेपाल for `NEPAL` SHALL store nothing either. So `guNa` and `guna` are two spellings, and a word learned for one SHALL NOT change the other. Every frontend that looks up a learned word SHALL use the same shape.

#### Scenario: Picking the first suggestion
- **WHEN** nothing is stored for `pani` and the first suggestion is picked
- **THEN** the table is unchanged

#### Scenario: The first suggestion depends on the mode
- **WHEN** nothing is stored for `office`, and अफिस, the first suggestion in All Nepali, is picked there
- **THEN** the table is unchanged

#### Scenario: A Nepali word for an English spelling
- **WHEN** `bus` is the first suggestion for `bus` in Nepali + EN, and बस is picked there twice
- **THEN** बस comes first for `bus`

#### Scenario: An email address
- **WHEN** a pick arrives for `name@example.com`
- **THEN** the table is unchanged

#### Scenario: Capitals inside the word
- **WHEN** गुण is picked twice for `guNa`
- **THEN** गुण comes first for `guNa` and `GuNa`, and the choices for `guna` keep the engine's own order

#### Scenario: Learned without capitals
- **WHEN** a table saved by an earlier version has गुण for `guna`
- **THEN** गुण comes first for `guna`, and the choices for `guNa` keep the engine's own order

#### Scenario: Undoing a word learned with capitals
- **WHEN** a word is learned for `guNa` on the Windows, Mac, iPhone or Android keyboard and the Roman word `guNa` is then picked twice on the same day
- **THEN** `guNa` comes first again

#### Scenario: A sentence start
- **WHEN** पानी is picked twice for `Pani`
- **THEN** पानी comes first for `pani`

#### Scenario: Keeping capitals
- **WHEN** the person types `MERO` twice in Nepali + EN and picks `MERO` each time
- **THEN** nothing is learned and `mero` still gives मेरो first

#### Scenario: Undoing with the capitals
- **WHEN** कम is learned for `kam` by two picks and the person picks `KAM` for `KAM` twice
- **THEN** कम no longer comes first for `KAM`, and `kam` has the engine's own order again

#### Scenario: Picking the usual word for capitals
- **WHEN** the person types `NEPAL` in Nepali + EN and picks नेपाल twice
- **THEN** nothing is learned, and `NEPAL` still stays as typed the next time

### Requirement: Using a learned word keeps it fresh
When a learned word that comes first is written without being picked (Space or punctuation accepts it), a system keyboard SHALL tell the engine. The engine SHALL count it as a pick that takes no points from other words, at most once in 24 hours for a spelling. It SHALL change nothing when the word is not the one that comes first for the spelling, or when the time is before 1 January 2026. Typing pads report picks only. A learned word that a swipe writes SHALL be reported as a use only when the person goes on (another key or swipe, Space, Return or punctuation), and SHALL NOT be reported when the word is replaced or the next key is Delete.

#### Scenario: A word used every day
- **WHEN** a learned word is accepted with Space once a day for a year
- **THEN** it keeps 400 points

#### Scenario: Many uses in one day
- **WHEN** a learned word is accepted twice within 24 hours of the last counted pick
- **THEN** the table is unchanged

#### Scenario: Accepting the engine's first word
- **WHEN** the engine's own first word is accepted with Space for a spelling with no learned word
- **THEN** the table is unchanged

#### Scenario: Learned word written by a swipe
- **WHEN** a swipe writes the learned word for its spelling and the person swipes the next word
- **THEN** one use is reported for that spelling

#### Scenario: Swiped learned word is replaced
- **WHEN** a swipe writes the learned word and the person taps another choice
- **THEN** no use is reported, and the tapped choice is reported as a pick

### Requirement: A full table drops the least recently used spelling
The table SHALL hold at most 256 spellings and at most 4 words for a spelling. When a new spelling does not fit, the spelling whose last counted pick is oldest SHALL be removed, and of two equally old the alphabetically first. When a fifth word does not fit, the word with the lowest score other than the one just picked SHALL be removed.

#### Scenario: A daily word survives
- **WHEN** the table holds 256 spellings and `aama` was picked today while every other spelling was last picked earlier
- **THEN** a new spelling removes the one picked longest ago, and `aama` stays

### Requirement: The stored table
The table SHALL be UTF-8 JSON text with a version number, currently 1. The engine SHALL read a missing, empty or unreadable table as an empty one and SHALL drop single entries that break the limits. The engine SHALL refuse a table whose version is higher than it knows, and the frontend SHALL then leave the stored text and any earlier saved spellings as they are and learn nothing until the app is updated.

#### Scenario: Damaged text
- **WHEN** the stored text is not JSON
- **THEN** the engine treats the table as empty and the next pick stores a valid table

#### Scenario: A table from a newer version
- **WHEN** the stored table has version 2
- **THEN** the engine refuses it, the stored text is not overwritten, and suggestions keep the engine's own order

### Requirement: Saved spellings from earlier versions are kept
On first use, each frontend SHALL hand its saved spellings from earlier versions to the engine, and the engine SHALL add them to the table: 300 points for a spelling that came first, and 100 points for a phone's spelling waiting for its second pick. The time of import SHALL be their last pick. A spelling already in the table SHALL be left as it is. Every saved spelling that came first SHALL still come first after the import. The frontend SHALL remove the earlier storage only after the new table is stored.

#### Scenario: A saved word stays first
- **WHEN** an earlier version saved पानी for `pani`
- **THEN** after the update पानी comes first for `pani`

#### Scenario: A waiting word needs one more pick
- **WHEN** an earlier phone version had पानी waiting for `pani`, and पानी is picked once after the update
- **THEN** पानी comes first for `pani`

#### Scenario: Keeping the Roman word
- **WHEN** an earlier version saved the Roman word itself for `office`
- **THEN** after the update `office` as typed comes first for `office`

#### Scenario: A saved word and a waiting word for one spelling
- **WHEN** an earlier phone version had पानी saved and पाणि waiting for `pani`
- **THEN** after the update पानी has 300 points, पाणि has 100, and पानी comes first

#### Scenario: Import runs twice
- **WHEN** the same saved spellings are imported again after a pick changed the table
- **THEN** the table is unchanged

#### Scenario: More waiting words than room
- **WHEN** 256 saved spellings and 256 waiting spellings for other keys are imported
- **THEN** all 256 saved spellings are in the table

### Requirement: Where NepType learns
The iPhone and Android keyboards, the Mac input source, the Windows keyboard and the Mac, iPhone, Android and Windows typing pads SHALL report picks to the engine. The system keyboards SHALL report a pick of the Roman word as typed only while a learned word comes first for that spelling, so that a learned word can always be undone; the pads always report it. No keyboard SHALL report a pick or a use from a secure or literal field. The Android keyboard SHALL report nothing from a field that sets `IME_FLAG_NO_PERSONALIZED_LEARNING`. Every app using the Windows keyboard SHALL share one table: the keyboard SHALL read the stored table again before it counts a pick or a use and when an app gains focus. A learned word SHALL only change the order of suggestions: the Roman word as typed SHALL stay among them.

#### Scenario: Mac input source
- **WHEN** a person picks the second suggestion for `pani` twice in a Mac app
- **THEN** that word comes first the next time they type `pani` in any app

#### Scenario: Windows keyboard
- **WHEN** a person picks the second suggestion for `pani` twice in a Windows app
- **THEN** that word comes first the next time they type `pani` in any app

#### Scenario: Two Windows apps
- **WHEN** a word is picked once in one running app and then once in another
- **THEN** both picks are in the stored table and the word comes first in both apps

#### Scenario: The Roman word on a keyboard
- **WHEN** nothing is learned for `ma` and the Roman word is tapped twice on a phone keyboard
- **THEN** the table is unchanged

#### Scenario: Undoing a learned word on a keyboard
- **WHEN** बस is learned for `bus` with two picks in Nepali + EN, and `bus` is then tapped twice on the same day
- **THEN** `bus` comes first again

#### Scenario: Incognito field on Android
- **WHEN** a word is picked in a field that asks keyboards not to learn
- **THEN** the table is unchanged

#### Scenario: Password field
- **WHEN** secure input is on
- **THEN** no pick or use is reported

#### Scenario: The Roman word stays
- **WHEN** a learned word comes first for `pani`
- **THEN** `pani` is still one of the suggestions

### Requirement: Swipe choices teach like suggestions
In Nepali + EN and All Nepali, tapping another choice after a swipe SHALL be reported as a pick of that choice for the Roman spelling it belongs to, under the same rules as a tap on a typed word's suggestion, including the rule for the Roman word on a keyboard. The word a swipe writes by itself SHALL NOT be a pick. Swipes in English mode SHALL teach nothing. Fields where the keyboard does not learn from typing SHALL NOT learn from swipes.

#### Scenario: Other reading picked twice
- **WHEN** `pani` is swiped with पनि written, and the person taps पानी, twice in one day
- **THEN** पानी comes first for `pani` both when swiped and when typed

#### Scenario: Choice with other letters
- **WHEN** a swipe writes मन and the person taps a choice whose Roman spelling is `mana`
- **THEN** the pick is counted for `mana`, and nothing is stored for `man`

#### Scenario: Two choices in a row
- **WHEN** the person taps one choice after a swipe and then another
- **THEN** each tap is reported as a pick, as for typed words

#### Scenario: English word
- **WHEN** nothing is learned for `office` and the person taps the English word `office` among the swipe choices
- **THEN** the table is unchanged

#### Scenario: Roman spelling with a capital
- **WHEN** nothing is learned for `janchu`, a swipe at the start of a sentence in Nepali + EN writes जान्छु, and the person taps `Janchu`, twice in one day
- **THEN** the table is unchanged

#### Scenario: Incognito field
- **WHEN** a swipe choice is tapped in an Android field that asks keyboards not to learn
- **THEN** the table is unchanged

