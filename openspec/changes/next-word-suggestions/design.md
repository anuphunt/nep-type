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

### Ranking
Points work as in `learning.rs`: 100 the first time, then 200 to 1,000, halving every 90 days. A pair is suggested from 200 points, so from the second time. All pairs fade at the same rate, so the map stays right until the next pair is learned.

### Stored text
`{"v":1,"pairs":[["नेपाल","जाने",200,20815]]}`: two words, points and the day last typed. The limit is 2,000 pairs, about 420 KB at most, under the 524,288 bytes `learning.rs` reads.

### Where it is stored
- **iPhone:** a file in the keyboard's Application Support folder, excluded from backup.
- **Android:** a file in `noBackupFilesDir`. `allowBackup="false"` alone does not stop every phone-to-phone transfer on Android 12 and later.

Reads, engine calls and writes run on one background queue. The file is read again before each pair, so two running copies of the keyboard do not overwrite each other. The Android keyboard can run before the first unlock, when the file cannot be read; that is not treated as an empty table.

### Place in the bar
Next words come last, just above the empty bar. The undo after a tapped completion stays first because it is the only way back to the typed letters, so no next word shows right after one. The paste offer stays first because typing sets it aside, while next words return at every space.

The open `android-keyboard-top-bar` change also lists the bar's order; whichever is archived second adds next words to it.

### Rejected
- *Sentences or three-word runs:* the issue allows only words and pairs.
- *`UserDefaults` and `SharedPreferences`:* the first is backed up, and both load everything into memory.
- *Our own encryption:* the key would sit beside the file.

## Risks / Trade-offs

- [A private word appears where others can see it] → Off by default, needs typing twice, and can be cleared.
- [iPhone keyboards cannot detect private browsing] → Said on the privacy page.
- [An app does not mark a sensitive field] → Numbers, Latin text and links are never stored in any field.
- [A full table costs time and memory] → Work is off the typing path; both are measured with a full table.
