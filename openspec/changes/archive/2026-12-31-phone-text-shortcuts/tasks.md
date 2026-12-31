## 1. Engine

- [x] 1.1 Add `engine/data/bikram-sambat.csv` (2070 to 2083, pinned commit) with a note on adding a year, `data/sources/SAMBAT-ATTRIBUTION.txt`, the Apache license text and the entry in `THIRD_PARTY_NOTICES.md`; add the notice where the apps show theirs
- [x] 1.2 Test: every row has months of 29 to 32 days, 365 or 366 days, and follows from the year before
- [x] 1.3 `bikram_sambat.rs`: English day to Bikram Sambat. Test: both sides of the new year 2081, 2082 and 2083, a month end, a leap day, the first and last day of the table and the days outside it, impossible days
- [x] 1.4 Date formats and op `shortcutDates`. Test: every format for 26 December 2026 and 18 April 2026
- [x] 1.5 `shortcuts.rs` and op `shortcuts`. Test: add, replace, remove, move, each limit, exact text, control characters with U+2028 and U+2029, damaged and newer text, unknown format, `now` in and outside the table

## 2. iPhone

- [x] 2.1 Store: read, change, not in backups, unreadable and newer files; the file code shared with My words. Test in the core tests
- [x] 2.2 Shortcuts page and form, with reorder, opened from the row beside My words
- [x] 2.3 Host test of the page: add each kind, edit, move, delete, each message, two pasted lines, a changed form is not lost
- [x] 2.4 `allowsShortcuts` for a field. Core test of every row of the table in design section 5
- [x] 2.5 The strip in the bar and its tap
- [x] 2.6 Host test: shown when empty and beside Undo and Redo; replaced by suggestions, paste, voice, restore and full-stop choices; nothing overlaps at 320, 375 and 440 points with 20 shortcuts; no shortcuts gives the same bar as before
- [x] 2.7 Host test: exact text in all four modes and over a selection; an unfinished word in Nepali + EN, All Nepali and English; one undo step; a date at the tap after midnight; a changed list or field types nothing
- [x] 2.8 The word boundary at the end of the text. Host test: `नमस्ते`, `Ram` and `ram@example.com`, each followed by `ma` and Space, by a second shortcut and by Undo; English correction leaves the text alone; after a cursor move the normal rules are back
- [x] 2.9 Host test: the shortcuts stay while typing in Traditional, in an email field and in English without suggestions
- [x] 2.10 Host test: hidden in password, code, number and phone fields and the Roman box; shown in email and link fields
- [x] 2.11 Host test: the key time with 20 shortcuts stays within the existing budget

## 3. Android

- [x] 3.1 Store with its own device-protected file, left out of backup and transfer. The usable dates follow the local day when the keyboard opens. JVM and manifest tests as for My words, and of a wrong day followed by the right one and the end of the table
- [x] 3.2 Shortcuts page and form, with Up and Down, opened from the row beside My words; two pasted lines are refused with the message
- [x] 3.3 `allowsShortcuts` for a field. JVM test of every row of the table in design section 5
- [x] 3.4 `BarState`: shortcuts only with empty or Undo and Redo content and an allowed field. JVM test of every other content
- [x] 3.5 `BarLayout` and touch: order, cut bounds, scroll limits, no overlap at 320, 360 and 411dp with 20 shortcuts, a drag is not a tap, TalkBack places. JVM test
- [x] 3.6 Drawing and the tap in the service, with the finished word, the undo step and the date at the tap
- [x] 3.7 The word boundary at the end of the text, as a rule tested on the JVM: set by a tap, ended by the next edit, cursor move or field change

## 4. Privacy and docs

- [x] 4.1 Privacy text in English and Nepali in `landing-page/legal-pages.mjs`; website tests
- [x] 4.2 Check that no log, report or analytics call gets a label or text

## 5. Checks

- [x] 5.1 Engine tests, accuracy check, Swift tests, iPhone core, container and host tests, iPhone Release build, Android unit tests, lint and build, website tests
- [x] 5.2 Real iPhone keyboard in the simulator with Full Access off, on a small and a large phone: page, every kind, every mode, an unfinished word, email and password fields, with screenshots of sample text
- [x] 5.3 Android emulator on a small and a large phone: page, every kind, every mode, an unfinished word, a letter and a second shortcut right after one, Undo, scrolling, email and password fields, rotation, with screenshots of sample text

## 6. Manual

- [ ] 6.1 Manual: on a real iPhone with Full Access off, use a shortcut saved in the app
- [ ] 6.2 Manual: with VoiceOver and TalkBack, reorder and use a shortcut, and reach the last of 20
- [ ] 6.3 Manual: confirm today's Nepali date with a printed calendar
