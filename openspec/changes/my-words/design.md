## Context

- Learned choices only reorder words the engine already offers: `Session::order_learned` and `Composer::order_preferences` move a value that is in the list, and `Composer::choose_at` refuses one that is not in `candidates()`. A word that is never offered cannot be learned.
- The phones call the engine through JSON: a `session` query for each key, with the learned words sent each time and kept out of the session's state, and composer queries for the pads.
- The iPhone keyboard is a separate program from the app. They share an App Group. The keyboard reads it without Full Access (`UpdateNotice`) and writes to it only with Full Access (`KeyboardDays`, `KeyTapSettings`). The Android keyboard and app are one program with shared preferences files.
- "Wrong word? Tell us" fills a report with the first suggestion and the others, so a saved word would end up in one.
- The engine on `main` gives `neptype` first for `neptype` in Nepali + EN, with नेप्टाइप second. `neptypema` gives नेप्टाइपमा. `janma` gives जन्म.

## Goals / Non-Goals

**Goals:** one matching rule in the engine; the person's word always first and never lost; a list that provably stays on the phone.

**Non-Goals:** the items under "Not in this change" in the proposal. Also, a saved word does not change how NepType reads the words around it: whether a neighbor stays English is decided from the Roman text, as today.

## Decisions

### 1. iPhone and Android first
Both have an app with a settings page and a keyboard with a full list of suggestions, so both ways to add a word fit without new kinds of screens. Mac and Windows need a settings window for the input source and a shared store for several processes, which deserve their own review. *Alternative:* all platforms at once. It would hold back the request for the slowest platform.

### 2. A separate list, not a flag on learned choices
`engine/src/my_words.rs` owns a second table: `{"v":1,"words":{"neptype":"नेप्टाइप"}}`, sorted by key. The learned table fades, evicts and only reorders; this one does none of those. Mixing them would put "never fades" exceptions through `learning.rs`, and clearing learned choices would delete words typed by hand.

### 3. Capitals do not matter
Keys are stored in lower case and matched in lower case. Learned choices keep inner capitals apart (`guNa`, `guna`), because a pick says nothing about the other spelling. For a word entered by hand, `NepType`, `Neptype` and `neptype` are plainly the same. The cost: with `guna` saved, `guNa` also gives the saved word first, and गुण is a tap away.

### 4. One lookup
`MyWords::find(letters) -> Option<Match { key, value, ending }>` is the only matching code:

1. The key equal to the lowercase letters. If the value equals the key, the result is the letters as typed.
2. Otherwise the longest key of three or more letters that leaves an ending in `fallback::ending` (which has हरू + endings). The value and the ending are joined. If the value equals the key, the letters of that part stay as typed (`Samko` → `Samको`).

`place(match, engine_first, list)` puts it first. An ending match goes second, unless it is the learned word for the letters, when `engine_first` is a word of its own: `common` or `english` in `signals.rs` (private today, opened to the crate), and not ending in that ending. `engine_first` is the first suggestion before learned choices are applied. The three-letter minimum is the one `fallback::compound` uses.

### 5. Session
`Session.my_words` is `#[serde(skip)]` and comes with each `session` query as `myWords`, like `learned`. In `candidates()` the order is: engine, `keep_original`, `order_learned`, `place`, `keep_picked`. For a word taken up again (`original` is set) the saved word goes second. `word_in` lets a word through when `find` matches it, although `keeps_inner_capital` would keep it as typed. A Nepali short form (`da.`) goes second when a saved word matches. Code, addresses and joined text are decided before this point, so they stay as they are.

### 6. Composer (typing pads)
- `Composer.my_words` is set by a `myWords` action and is not part of undo history.
- Words written from My words go into their own map in the undo state, `applied_words`, beside `applied_spellings`. It is filled and moved in `replace_source` by the same rules as `spellings_after_edit`: only a new or changed word asks the list, so words already in the text keep what they had. A match that goes second is not applied, unless it is the learned word. Voice typing in the pad (`voice.rs`) moves this map with the text, as it moves `applied_spellings`.
- `rendered_from` adds `applied_words` to the overrides where the person picked nothing, as it does for voice words. A pick still wins, and `render` already ends the sentence for an override that is not the short form (`da. ram` → `दा। राम`). Putting them in `applied_spellings` would keep the full stop there, and changing that rule would change learned words with an empty list.
- `tokens()` marks `eSewa` as literal, and a literal token takes no spelling. The composer reads words with its own `words()`, which clears the flag for a token of only letters when `takes_saved` accepts it. For rendering and for keeping picks (`context`, `retain_choices`) the composer accepts tokens with an applied word or a pick at that place, whatever the list holds now. For new words and picks it also accepts tokens that `find` matches. `tokens()` itself does not change.
- `choose_at` also accepts the matched value.
- The Swift and Kotlin pads put a learned word first in `orderedCandidates`, in their own code. A new `choicesFor` field on the composer query takes a caret or a token and returns the word there and its ordered suggestions, with My words and learned choices applied. It replaces that code in both.

### 7. Learned choices
The `learned` query takes `myWords`. `pick_in` counts nothing when `place` puts a saved word first for the spelling. Learned scores stay as they were and return when the entry is deleted. Where the saved word is second (`janma`), picks count as usual.

### 8. English
`englishSuggestions` takes `myWords`. A saved spelling or saved word clears `correction` and `nepaliEnglish`. In English mode a saved word without Nepali letters goes first in `suggestions`. It is not written by Space: the `english-autocorrect` rules on capitals and known words then stay true as they are. The keyboards keep the last lookup (`EnglishLookupKey`), so the list becomes part of that key.

### 9. One query for the list
`{"op":"myWords","table":…}` with optional `remove`, `set` (`roman`, `value`, `replace`) and `find` (`roman`, `written`). It returns `{"table","words","entries","error","present","found"}`, or null for a newer version. `entries` is the list in the order to show it, and `present` is the saved word that `exists` asks about.
- `remove` and `set` in one request are one change, so an edit that changes the spelling either happens whole or not at all.
- `error` is `spelling`, `word`, `long`, `exists` (with the present value) or `full`. The screens show "English letters only" for `spelling`, "Too long" for `long`, "List full" for `full`, the replace question for `exists`, and "Not saved" for the rest. With an error the table is unchanged.
- `find` answers whether a word comes from My words. It takes the Roman letters when known, and the written word, which may have an ending or be one part of a saved word with spaces. A word whose saved word is second (`janma` with `jan` saved) comes from My words too, because its suggestions hold a saved word. The report row uses this when the list opens, not on each key.

### 10. Storage
- **iPhone:** `my-words.json` in a folder of the App Group container, written atomically, marked as excluded from backup, readable after the first unlock. A file is used because `UserDefaults` cannot be left out of backups. The first iPhone task proves on a real iPhone that the keyboard reads it without Full Access. If it does not, the work stops and the maintainer chooses.
- **Android:** its own device-protected preferences file, `neptype.mywords`. `allowBackup` is already false, but from Android 12 that may not stop a copy from phone to phone, so `dataExtractionRules` leaves this file out of device transfer. The keyboard listens for changes.
- A small `MyWords` store in Swift and Kotlin reads the text again before each change, passes it to the engine, writes the answer and reports success. "No file" is an empty list. "Cannot read the file" is an error and blocks writing.
- The iPhone keyboard reads the file each time it appears.

### 11. Adding from the keyboard
"Add word" sits above "Wrong word? Tell us" in the full list. The panel follows `ReportPanel`: choices, Save and Close. A keyboard cannot type into its own panel, so a spelling that is not offered is written in the app.
- **Android:** an explicit intent to the non-exported `MyWordsActivity` carries the spelling.
- **iPhone:** `neptype://my-words` opens the app and carries nothing. Any app can register or open a link like this. The spelling waits in a second file beside the list, also left out of backups, is used once, and is ignored and deleted after 10 minutes.

The "Roman" field uses the marks the pads already have for plain letters: the `app.neptype.roman-input` content type and `ROMAN_INPUT_OPTION`.

### 12. Reports and analytics
For a word that comes from My words, "Edit word" takes the place of the report row, and the pad's "Wrong word?" is not offered. Only a word that comes from My words has a saved word in its suggestions, so every other report is unchanged. *Alternative:* filter the saved word out of the report. The report would then say something the person did not see.

No analytics event is added. The pads' existing "suggestion selected" event has no new value for a saved word.

### 13. Few words
The spec has the full set of words and the place on each platform, so every phase looks the same and mockups need no more input. The place is always next to the menu entry or row people already use to say that a word is wrong, or beside the typing settings; no platform gets a new top-level button except the pads whose settings are all in the toolbar (Linux, website). A saved word is edited by its row, so the list needs no "Edit" or "Delete" of its own. Where the words stay is said in the privacy policy, not on the page.

## Risks / Trade-offs

- **A saved spelling hides a common word** (`ma` → something) → The person chose it, the other words are one tap away, and "Edit word" is in the list.
- **The list is lost with the phone or when the app is deleted** → The cost of keeping it out of backups. Export can come later. The maintainer decides (Open Questions).
- **500 entries cross to the engine with each key** → About 20 KB of JSON. An engine timing test and the iPhone key time check run with a full list. If either fails, the lists are cached in the engine by their text.
- **A mixed-case token changes from literal to a word in the pad** → Only where My words matches; tests cover undo, retained choices and deletion.
- **Two writers on iPhone** (keyboard and app form at once) → Each reads again just before an atomic write. The gap is a few milliseconds and needs two taps in it.
- **Theme work (#402) changes the same settings pages** → The new page uses the pages' shared colors, whichever change lands first.

## Migration Plan

Nothing to migrate: the list starts empty. The engine and both phones go out in one release of each app. To back out, ship without the screens and stop passing the list; the stored text stays for a later version.

## Open Questions

For the maintainer. The spec is written with the first choice in each:

1. **Platforms:** iPhone and Android now, Mac and Windows next? Or all four in one change?
2. **Backups:** keep the list out of iCloud and computer backups, as "never sent anywhere" says? Then a new phone starts with an empty list. Or let the phone's own backup have it?
3. **English mode:** offer `iPhone` for `iphone` and leave Space alone? Or write it on Space?
4. **Capitals:** treat `guna` and `guNa` as one saved spelling?
5. **Field names:** "Roman" and "Word"? They are the shortest pair that says which is which; "What you type" and "What you want" are plainer but longer.
