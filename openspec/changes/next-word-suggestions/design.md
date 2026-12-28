## Context

- `engine/src/learning.rs` owns the rule and stored text for learned choices; the keyboards only store the text. This change follows that pattern.
- The engine's `context` holds Roman words, so only the keyboard knows which Nepali word was written.
- The bar's content is chosen in `BarStateComposer.compose` on Android and `updateBar` on iPhone.

## Goals / Non-Goals

**Goals:** the same words on both phones; nothing stored while off; typing and Space unchanged.

**Non-Goals:** those listed in the proposal.

## Decisions

### One engine query
`nextWords` takes the stored text, the time and at most one pair. It returns the text to store and a `next` map from a word to the one or two words after it. The keyboard keeps the map in memory, so showing a word does not parse the table on the typing path.

### Reporting a pair
The keyboard remembers the last word it wrote. It reports a pair only if the text before the new word ends with that word and one space, so a moved caret, a paste or an app's edit ends the pair without extra tracking.

The newest pair waits in memory until its second word is kept. Otherwise a word deleted and typed again would count twice. If the system stops the keyboard first, that pair is lost.

Only the newest pair waits. If someone types A B C, deletes C and B and types B again, A–B counts twice. This is accepted: holding more pairs would add state for a rare case.

### Ranking
Points work as in `learning.rs`: 100 the first time, then 200 to 1,000, halving every 90 days. A pair is suggested from 200 points, so from the second time. All pairs fade at the same rate, so the map stays right until the next pair is learned.

### Stored text
`{"v":1,"pairs":[["नेपाल","जाने",200,20815]]}`: two words, points and the day last typed. The limit is 2,000 pairs, about 420 KB at most, under the 524,288 bytes `learning.rs` reads. A higher limit would make the file bigger and each save slower.

### A full table
Dropping the pair with the fewest points would mostly drop pairs typed only once, before they are typed again. So 1,000 of the 2,000 places are reserved for them.

In a rough simulation with made-up word frequencies and 300 pairs a day, a once-typed pair lasted about 5 to 8 days (median) in a full table, against 4 to 6 without the reserve. Reserving 1,500 gave 7 to 12 days, but showed a next word 4 to 5 points less often than 1,000. At 50 pairs a day the reserve made little difference: 6 to 9 weeks either way. A heavy typist can still lose a pair before its second typing.

### Where it is stored
- **iPhone:** a file in the keyboard's Application Support folder, excluded from backup.
- **Android:** a file in `noBackupFilesDir`. `allowBackup="false"` alone does not stop every phone-to-phone transfer on Android 12 and later.

Reads, engine calls and writes run on one background queue. The file is read again before each pair, so two running copies of the keyboard do not overwrite each other. The Android keyboard can run before the first unlock, when the file cannot be read; that is not treated as an empty table.

### Place in the bar
Next words come last, just above the empty bar. The undo after a tapped completion stays first because it is the only way back to the typed letters, so no next word shows right after one. The paste offer stays first because typing sets it aside, while next words return at every space.

On Android this changes the order fixed in `android-keyboard-top-bar`. On iPhone, `updateBar` hides the gear whenever the bar shows a word; it must stay beside next words, because it leads to this feature's switch and Clear row.

### Speed and memory limits
A learned pair reads, parses and rewrites the whole file, so the spec sets limits with a full table of the longest words: 100 ms per pair and 5 MB of added memory. The 5 MB matches the limit `android-voice-typing` sets for the keyboard process.

They are measured on a physical iPhone, its model recorded with the results, and a Samsung Galaxy F62, the reference device in `android-voice-typing`. An Android emulator is used for behavior only, because its speed says little about a phone.

### Rejected
- *Sentences or three-word runs:* the issue allows only words and pairs.
- *`UserDefaults` and `SharedPreferences`:* the first is backed up, and both load everything into memory.
- *Our own encryption:* the key would sit beside the file.

## Risks / Trade-offs

- [A private word appears where others can see it] → Off by default, needs typing twice, and can be cleared.
- [iPhone keyboards cannot detect private browsing] → Said on the privacy page.
- [An app does not mark a sensitive field, such as a one-time code declared as ordinary text] → It cannot be detected. Numbers, Latin text and links are never stored in any field.
- [A full table costs time and memory] → Work is off the typing path, with limits checked on real phones.
