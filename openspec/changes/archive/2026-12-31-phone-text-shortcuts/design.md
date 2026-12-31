## Context

- My words is the model: the engine owns the format and the limits (`engine/src/my_words.rs`), each phone stores the text the engine returns, and the keyboard reads it. On iPhone it is a file in the App Group folder that the keyboard reads without Full Access. On Android the app and keyboard are one program and share a device-protected preferences file.
- The iPhone bar is UIKit views; `updateBar(literal:)` shows one thing at a time. When it is idle the mode's full name is in the middle; otherwise the short mode chip is at the left.
- The Android bar is drawn. `BarStateComposer` picks one content, `BarLayout.compute` places slots, `BarTouchTracker` reads touches, and each slot is a virtual view for TalkBack. All three are tested without a device.
- Literal fields (password, code, email, link, number, phone) type plain letters. Their bar has only the word English.
- A paste is one undo step on both phones. The iPhone has Undo and Redo only in Debug builds until its trial passes.

## Goals / Non-Goals

**Goals:** one tap on both phones, the same date on both, no cost to typing or suggestions, nothing leaves the phone.

**Non-Goals:** the items under "Not in this change" in the proposal.

## Decisions

### 1. The engine owns the list and the dates
`engine/src/shortcuts.rs` holds the stored form:

`{"v":1,"items":[{"label":"Name","text":"…"},{"label":"मिति","date":"bs-words"}]}`

An item has either `text` or `date`. Order in the list is the order in the bar. Op `shortcuts`: `{table, add | replace | remove | move, today}`.
- `add`: an item, put last. `replace`: `{at, item}`. `remove`: a place. `move`: `{from, to}`.
- The reply is `{table, items, error}`, or null for a list from a newer version. Each item in `items` also has `now`: what it types on `today` (`{year, month, day}`), or null when that day is not in the table. `error` is `label`, `text`, `line`, `long`, `full` or `place`; with an error the list is as it was.
- Limits: 20 items, label 1–16 letters, text 1–500 letters, letters counted as characters. The label is trimmed. The text is kept as it is, spaces at its ends included; only-space text and control characters (line breaks and tabs too, and the Unicode line and paragraph separators U+2028 and U+2029) are refused. An unknown `date` in stored text drops that item.

Op `shortcutDates`: `{today}` gives every format in order with its text, for the form.

Only the app writes the list, one page at a time, so places in the list are safe to use.

### 2. Bikram Sambat
`engine/data/bikram-sambat.csv` has one row per year: year, the English date of Baisakh 1, twelve month lengths. It is copied from `data/calendar.csv` of `sambat` at a pinned commit, less the evidence columns, and only from 2070 on: shortcuts need today, and a phone with a wrong clock is no reason to ship the disputed older years. A test checks every row: months of 29 to 32 days, years of 365 or 366, and each Baisakh 1 following from the year before.

`engine/src/bikram_sambat.rs` counts days between two English dates with integer arithmetic and walks the months. No clock and no time zone: the phone passes its own local date. No date library is added.

A day before the first or after the last year gives no date. *Alternative:* an estimate from the sun's position. The published calendar is decided by a committee, and the open tables disagree from 2084 on, so an estimate would be wrong for some people without saying so.

The phones take the local day in the **Gregorian** calendar whatever calendar the phone is set to (`Calendar(identifier: .gregorian)`, `java.time.LocalDate`).

### 3. Formats
| Name | Example |
| --- | --- |
| `bs-words` | २०८३ पुस ११ |
| `bs-numbers` | २०८३/०९/११ |
| `bs-latin-numbers` | 2083/09/11 |
| `bs-latin-words` | 11 Poush 2083 |
| `ad-words` | 26 December 2026 |
| `ad-numbers` | 2026-12-26 |
| `ad-nepali-words` | २६ डिसेम्बर २०२६ |

Months: वैशाख, जेठ, असार, साउन, भदौ, असोज, कात्तिक, मंसिर, पुस, माघ, फागुन, चैत; Baisakh, Jestha, Asar, Shrawan, Bhadra, Ashwin, Kartik, Mangsir, Poush, Magh, Falgun, Chaitra.

### 4. Storage
- **iPhone:** `shortcuts.json` in `Shortcuts/` in the App Group folder: atomic, left out of backups, readable after the first unlock. `MyWords` has the code for this; the file part moves to a small shared type that both use, with no change for My words.
- **Android:** `neptype.shortcuts`, device-protected, left out in `data_extraction_rules.xml`. The keyboard listens for changes, and asks the engine again when it opens on another local day than the one it last asked for. The service can live for days, and can start before the clock is right.
- The iPhone keyboard reads the file when it appears. It never writes it. The read and the engine call happen there and not on a key.
- "Cannot read" and "newer" show no buttons, and the page shows the same messages as My words.

### 5. Which fields
A second question beside `requiresLiteralInput`: `allowsShortcuts`. The rule for literal typing does not change.

| Field | iPhone | Android | Shortcuts |
| --- | --- | --- | --- |
| Ordinary text | default, ASCII, web search, Twitter, numbers and punctuation keyboards | text class, other variations | yes |
| Email, link | `.emailAddress`, `.URL` | email, web email, URI variations | yes |
| Password | secure; password, new password and one-time code content types | password, visible and web password variations; number password | no |
| Number, phone, date | number, phone, decimal and ASCII number pads | number, phone and date-time classes | no |
| Phone or card by content type | telephone number and every credit card type, on any keyboard | | no |
| Raw keys, no type | no keyboard type reported | `TYPE_NULL` | no |
| NepType's Roman box | its content type | its private option | no |

A field that reports no keyboard type cannot be told from a password box, as `voiceAllowed` already says.

### 6. When and where
Shown when the field allows them, the keyboard holds no unfinished word, no page covers the keys or the bar, the list has a usable item, and the bar's content is empty or only Undo and Redo. That puts them last, after the paste chip. In Traditional, in email and link fields, and in English where the app turns suggestions off, letters go straight into the text and the bar has nothing to show, so the shortcuts stay while typing.

From left to right: the mode chip (or the word English in email and link fields), Undo and Redo when shown, the shortcuts, the gear, the microphone. If less than 44 points or dp is left for them, after the small space before the first one, they are not shown.

- **iPhone:** a horizontal `UIScrollView` of buttons. While it is shown the short mode chip is used in place of the full name in the middle. Buttons are rebuilt only when the list changes, so a normal key press only checks whether the strip is hidden.
- **Android:** `BarContent.UndoRedo` and `Empty` keep their meaning; `BarState` gets `shortcuts: List<String>` (labels). `BarLayout.compute` takes a scroll offset and gives a slot for each shortcut, with its bounds cut to the strip, and the strip's bounds and largest offset. A sideways drag that starts in the strip scrolls it and cancels the tap. All slots stay in the list, so TalkBack's numbers for them do not change while scrolling; one that is scrolled out has the edge of the strip as its place and still works.
- A button has the paste chip's look: a rounded pill, at least 44 wide and as high as the bar to touch, with 10 of padding. A label wider than the strip is shortened between whole letters.
- The strip goes back to its start when the keyboard opens in another field.

*Alternative:* one button that opens a page of shortcuts. It takes two taps, and the issue asks for one.

### 7. The tap
In this order, as for an emoji: end a swipe result, finish a word still being typed with what the bar has accepted, end the undo step, insert the text, end the step, start a new context for the engine, clear the automatic space. For a date, the text is asked for at the tap with the day as it is then; if there is none (the table ended at midnight), nothing is typed and the buttons are brought up to date. The tap uses the item that was drawn: when the list changed since, nothing is typed.

The finished word gets no space before the shortcut's text, because the text is typed exactly as saved.

**The end of the text is a word boundary.** Both keyboards take a finished word back out of the text when a letter is typed against it (`correctTouchedWord`), and offer other spellings for the word before the cursor (`updateCaretWord`). Either would change text the person asked for exactly as saved. So the keyboard remembers that the text before the cursor ends with a shortcut. While it does, a letter starts a word of its own, the word before the cursor has no alternatives and no emoji, English correction does not reach into it, and the full-stop choices are not offered for a mark in it. The mark goes with the next edit, cursor move or field change; the letter that ends it has by then started its own word. A word that is taken up later, after moving the cursor back, follows the normal rules.

### 8. The page
"Shortcuts" is a row above "My words" where the app has it. The list shows the label and what it types now. Add and a tap on a row open a form: label, kind (Text, Nepali date, English date), then the text or the format, each format shown as today's date. Edit has Delete. The text is entered in a box that keeps pasted line breaks (`UITextView`, a multi-line `EditText`) and wraps long texts, so that the page can refuse them with a message; a plain one-line field changes them to spaces without saying so. Return closes the iPhone keyboard. The iPhone reorders with the system's handles, which VoiceOver supports. Android has Up and Down buttons on each row. A new date shortcut starts with the label `मिति` or `Date`.

Messages: "Add a label", "Add a text", "One line only", "Too long", "List full", "Not saved", "Update NepType".

### 9. Privacy
No text of a shortcut goes to a log, crash report, analytics event or report of a wrong word, and nothing is counted. Screen readers say the label, not the text. The typed text is not learned: it goes in as a paste does.

## Risks / Trade-offs

- **The table ends on 13 April 2027.** → Hidden buttons and a clear message, never a wrong date. The proposal names the day, and `engine/data/bikram-sambat.csv` says at its top how to add a year. A test that depends on the day it runs would break unrelated pull requests, so there is none.
- **The source is new and has few users.** → Its last three years are checked by it against the printed national calendar, and 2070 to 2083 were compared here with five other open tables: 2070 to 2081 agree in all, 2082 and 2083 in four of five.
- **A strip that comes and goes beside suggestions** → It is hidden as soon as a word starts and never takes a suggestion's place.
- **Little room at 320 with Undo, Redo and the microphone** → One button and scrolling.

## Migration Plan

Nothing to migrate. Without shortcuts the bar is exactly as before.

## Open Questions

None that block. The defaults in the proposal are for the maintainer to confirm.
