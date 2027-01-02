## Why

People type the same things again and again: their name, their email address, today's date. Issue 390 asks for buttons above the keys that type them with one tap. Today the bar only has suggestions, full-stop choices, Undo and Redo, and copied text.

## What Changes

- The iPhone and Android apps get a **Shortcuts** page: add, edit, reorder and delete. Each shortcut has a short label and is one of three kinds: a text, today's Nepali date (Bikram Sambat) or today's English date.
- The keyboards show the shortcuts as buttons in the empty space of the bar. Suggestions always come first.
- A tap types the text exactly as saved, with no conversion and no added space. A word still being typed is finished first. Dates are worked out at the tap.
- The shared engine gets a Bikram Sambat calendar from a licensed table, so both phones give the same date.
- The privacy page says that shortcuts stay on the phone.

### Decisions on the issue's open questions

These are defaults chosen for the maintainer to confirm.

- **Date formats.** Nepali date: `२०८३ पुस ११` (first choice), `२०८३/०९/११`, `2083/09/11` and `11 Poush 2083`. English date: `26 December 2026` (first choice), `2026-12-26` and `२६ डिसेम्बर २०२६`. The format decides the digits; the keyboard's digit setting does not change them. Forms such as 12/26/2026 are left out because people read them in two ways.
- **How many.** Up to 20 saved. The bar shows as many as fit, and the rest scroll sideways.
- **Beside Undo and Redo.** Undo and Redo came after the issue was written, and on Android they are in the bar after almost every word. If shortcuts waited for a bar with nothing at all in it, they would be gone after the first word. So they use the space beside Undo and Redo. Everything else in the bar, copied text included, takes their place.
- **Month table.** `sambat` by Rojan Acharya and contributors, Apache License 2.0, whose NOTICE names the table. It has only published years, up to 2083, which ends on 13 April 2027. NepType never guesses: after the last year in the table the Nepali date buttons are hidden and the page says to update NepType. **Someone has to add the row for 2084 and release before 14 April 2027**, and again each year.
- **iPhone without Full Access.** The app saves the list in the folder it shares with the keyboard, as My words does. The keyboard only reads it, which iOS allows without Full Access.
- **Email and link fields.** Shortcuts are shown there, because an email address is one of the main uses. They are hidden in password, one-time code, number and phone fields.
- **Backups.** The list is left out of phone backups and copies to a new phone, as My words is. A new phone starts with an empty list.
- **One line each.** A text cannot have a line break, because in a chat or a form a line break can send the message.

## Not in this change

Shortcuts on Mac, Windows, Linux or the website; the typing pad inside the apps; adding a shortcut from the keyboard; line breaks; time of day; abbreviations that turn into text; import, export or sync.

## Capabilities

### New Capabilities
- `phone-text-shortcuts`: saved shortcuts, their page, their buttons and their privacy.
- `bikram-sambat-date`: the calendar table, conversion and date formats in the engine.

### Modified Capabilities
- `android-keyboard-top-bar`: a place for shortcuts in the order of the bar, and the label of email and link fields beside them.
- `android-voice-typing`: the same label rule in its scenario.
- `ios-voice-typing`: where the typing mode's name goes beside shortcuts.
- `phone-undo-redo`: a shortcut is one step; where Undo and Redo go beside shortcuts.

## Impact

- `engine/`: new modules, two JSON operations, the table in `engine/data/`.
- `Sources/NepaliCore`, `platforms/ios` and `platforms/android`: store, page, bar.
- `data/sources/` and `THIRD_PARTY_NOTICES.md`: attribution for the table.
- `landing-page/legal-pages.mjs`: privacy text in English and Nepali.
