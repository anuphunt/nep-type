## Context

Learning today is a `roman → word` map kept by each frontend. The engine already takes such a map: `Composer::set_preferences` (C: `neptype_engine_set_preferences`) puts a saved word first in the pads' suggestions and writes it for newly typed words. The phone keyboards do not use that call. They hold two maps (saved, and "pending" until a second pick) and reorder `InputSession.candidates` themselves. The Mac input source uses `InputSession` and the Windows keyboard uses `neptype_engine_document` on an engine handle; neither learns.

The engine is stateless between calls except for a handle's composer, has no clock and reads no files.

## Goals / Non-Goals

**Goals:** one learning rule, in Rust, with deterministic tests; frontends reduced to storing text and calling the engine; no loss of saved spellings; no change for a person who has learned nothing.

**Non-Goals:** context from the previous word; learning in the website pad, the Linux pad or the Linux IBus keyboard, none of which learns today; one table shared by a keyboard and a pad; syncing between devices.

## Decisions

### 1. Stored table: versioned JSON text, opaque to frontends

```json
{"v":1,"spellings":{"pani":{"t":1798070400,"words":{"पानी":300,"पनि":100}}}}
```

- `v`: format version, 1. A higher version is refused (the call fails) so an older app never overwrites a newer table. Anything else unreadable is an empty table.
- key: the Roman spelling, lower case, 1 to 64 ASCII letters.
- `t`: Unix seconds of the last counted pick for the spelling.
- `words`: word → points, 100 per pick, 1 to 400. A word equal to the key means "the Roman word as typed", as in today's maps.
- Limits: 256 spellings, 4 words each, word at most 1024 bytes without control characters, input text at most 512 KiB. Entries outside the limits are dropped on read.
- Output is written with sorted keys, so equal tables are equal text and tests can compare strings.

One time per spelling, not per word: every score of a spelling fades at the same rate and is brought up to date at each pick, so a time per word would never be read. Points are integers so that no platform's number formatting can change a stored score. Frontends never parse the text.

Alternative considered: a binary format. Rejected: every platform store here already holds strings, and the table is at most a few tens of kilobytes.

### 2. Time is passed in

Every call that counts a pick takes `now` in Unix seconds from the frontend (`Date()`, `System.currentTimeMillis() / 1000`, `std::time`). The engine never reads a clock, so tests pass fixed times.

Two kinds of wrong clock are handled. A `now` before the stored `t` fades nothing and becomes the new `t`, so a clock that ran ahead corrects itself at the next pick. A `now` before 1 January 2026 (1767225600) is an unset clock, as after a flat battery: a pick is counted, nothing fades and `t` stays, and a use is ignored. A spelling first picked with an unset clock is stored with `t` 0, "no time yet": the first pick with a set clock fades nothing and sets it. Without that floor, a pick stamped 1970 would make the next real pick fade every score of the spelling to nothing.

### 3. The rule, with numbers

On a pick of word `W` for spelling `R` at `now`:

1. Ignore it unless `R` and `W` are within the limits above.
2. If nothing is stored for `R` and `W` is the engine's own first word, store nothing.
3. Fade: each score of `R` becomes `floor(score × 0.5^((now − t) / 90 days))`. Rounding down makes "within 90 days" exact: a pick 91 days old counts as 49.
4. `W` gains 100 (at most 400). If `W` was the leading word before the pick, it ends with at least 150. Every other word of `R` loses 50; words at 0 or less go.
5. `t = now`. A fifth word removes the lowest other word. If only the engine's own first word is left, the spelling goes.
6. A new spelling in a full table first removes the spelling with the oldest `t` (alphabetical on a tie).

The engine's own first word is `Session { mode }` given `R` alone, with nothing learned: its first candidate. It depends on the typing mode, so a pick carries the mode. In Nepali + EN the first word for `bus` is `bus`, so बस can be learned there; in All Nepali the first word for `office` is अफिस, so picking it stores nothing. `candidates(R)[0]`, which has no mode, gets both wrong.

On a use (the first suggestion accepted without a pick): only if `W` is the leading word of `R` and `now − t ≥ 24 hours`: fade, `W` gains 100 (at most 400, at least 150), `t = now`. Nothing else changes. The 24 hours keep a daily word at full strength with at most one stored write a day for a spelling.

Leading word of `R`: the highest score, if it is at least 150 and at least 50 above every other word. It is worked out from the stored scores, without the current time, so the first suggestion never changes between two picks. Step 4's floor of 150 means picking or using the word that comes first can never take its place away, however long it was left.

Why these numbers:

| Case | Result |
| --- | --- |
| One pick | 100: not first. Replaces the phones' pending step |
| Two picks up to 90 days apart | at least 150: first |
| Two picks 91 days apart | 149: not first |
| Picked twice, a stray pick of the default the same day | 150 to 100: still first |
| Picked three times, a stray pick up to 52 days later | at least 150 to 100: still first |
| Picked three times, a stray pick 80 days later | 112 to 100: not first, not erased; one more pick restores it |
| Strongest word (400), another word picked | 350/100, 300/200, 250/300: replaced on the third pick |
| Strongest word unused for a year, another word picked | fades to 24, gone at the first pick of another word |

Half-life of 90 days: long enough that a word typed a few times a season keeps its place, short enough that a habit of last year yields to this month's picks. Fading only acts when a pick is counted, and a use counts as one, so a word in daily use never weakens.

Alternatives considered. No penalty for other words, only competition between scores: replacing a word at the cap would take five picks. A penalty of 100 with a lead of 100: any fading at all between the third pick and a stray tap (198 to 100 after one day) took the word's place away. Halving other words on a pick: one stray tap would demote a word picked three times.

### 4. Engine surface

New module `engine/src/learning.rs`:

- `pick(table, roman, word, mode, picked, now) -> table`
- `import(table, saved, pending, now) -> table`
- `preferences(table) -> map roman → leading word`

JSON transport (Swift, Kotlin, Python, WebAssembly), through the existing `neptype_engine_query`:

```json
{"op":"learned","table":"…","now":1798070400,
 "pick":{"roman":"pani","value":"पानी","mode":0,"picked":true},
 "import":{"saved":{"pani":"पानी"},"pending":{}}}
→ {"table":"…","preferences":{"pani":"पानी"}}
```

`pick` and `import` are optional; import runs first. `table` in and out is the stored text as a JSON string. For a newer-version table the reply is `null`: the Swift and Kotlin transports treat a failed query as a programming error and stop the app, so this expected case must be an ordinary reply.

C ABI, version 3 (for the C++ frontends, which have no JSON parser):

```c
/* table: the stored text, NULL or "" for none. Each returns new text the caller frees with
 * neptype_string_destroy, or NULL for invalid input or a table from a newer version. */
char *neptype_learned_pick(const char *table, const char *roman, const char *value,
                           int32_t mode, int32_t picked, int64_t now);
char *neptype_learned_import(const char *table, const char *saved_json,
                             const char *pending_json, int64_t now);
/* The leading words as the JSON object neptype_engine_set_preferences takes. */
char *neptype_learned_preferences(const char *table);
```

`neptype_engine_abi_version` returns 3. The C++, JNI and Python adapters check for 3. Every package ships the engine and its adapter built together, so no installed pair mixes versions.

### 5. Applying the leading words

The leading-word map is exactly what `set_preferences` takes today, so the Composer path (pads, and the Windows keyboard through its engine handle) needs no new ordering code.

`Session` gains a `learned` map that is not part of its serialized state. The `session` query takes it as a top-level `learned` object on every call. `Session::candidates` looks the learned word up by the word part of what is typed (`parts()`), as the Composer does by token, and moves it first among the alternatives when the word is not one taken up again (`original` is none) and the learned word is offered. Punctuation typed around the word stays around it, so `pani,` gives `पानी,` on the keyboards as it already does in the pads. This gives the Mac input source the learned word as its marked text with no new logic there, and the phones' own reorder code is deleted.

The Swift and Kotlin `InputSession` adapters keep one map for the process (`InputSession.learned`, set from `LearnedChoices.preferences`) and send it with each query. It cannot live in a session value: both phones keep older copies of the session and put them back (`self.session = last.session`, `session = typed`), and a copy made before a pick would bring the old map back. A keyboard process has one learner, so one map for the process is exact.

Alternatives considered. Frontends keep moving the word to the front: it leaves ranking code in four frontends, and the Mac input source would also have to override the engine's marked text. The map inside the session state, set by a session action: restored copies carry a stale map, and up to 256 pairs would be decoded and encoded twice on every key.

### 6. Frontend stores and migration

Each store holds the table text under a new key and converts its old data once, through `import`. The old data is removed only after the new text is stored.

| Frontend | New store | Old data imported |
| --- | --- | --- |
| iPhone keyboard | `UserDefaults` `neptype.keyboard.learned.v1` | `neptype.keyboard.spellings.v2` as saved, `neptype.keyboard.spellings.pending` as pending |
| Android keyboard | device-protected prefs `neptype.keyboard.learned.v1` | the same two keys |
| Mac pad, iPhone pad (`LocalExperience.swift`) | `UserDefaults` `neptype.experience.v1.learned` | `neptype.experience.v1.spellings` as saved |
| Android pad (`LocalExperience.kt`) | prefs `neptype.experience.v1.learned` | `neptype.experience.v1.spellings` as saved |
| Windows pad (`local_experience.hpp`) | `learned.json` beside the draft | `spellings.tsv` as saved |
| Mac input source | `UserDefaults` `neptype.input.learned.v1` | none (did not learn) |
| Windows keyboard | `HKCU\Software\NepType\Keyboard`, string value `LearnedChoices` | none (did not learn) |

Saved words import at 300 points: they come first at once and survive one stray tap, like a word picked three times. Pending words import at 100: one more pick makes them first, as before. Saved words are imported before pending ones, so the 256 limit can only drop pending words. Where a phone held a saved word and a different waiting word for one spelling, both are kept, at 300 and 100.

If the engine refuses the stored table as newer, the store leaves the table and the old data untouched and reports no learned words.

Swift and Kotlin each get one small `LearnedChoices` class (load, import, `pick`, `use`, `preferences`) shared by that platform's keyboard and pad. It holds no rule: it calls the `learned` query and stores the result. `use` asks the engine only when the spelling has a learned word in the map it already holds, so ordinary typing costs no engine call and no write; the engine counts the use only if that word was the one written. The key for that lookup is the letters typed, without marks around them: a keyboard hands `pani,` and `पानी,` over as they are, and `Table::pick_in` takes the marks off both. A person with nothing stored causes no engine call and no write at start.

The Windows pad's engine lives on its document worker's thread, so that worker owns the pad's store: a pick is queued for it apart from the document request, so it is not lost when a newer request replaces an older one, and it reads and writes `learned.json` itself. The window's `LocalExperience` no longer touches the spellings.

The Windows text service is created in every host app, each with its own engine handle. The registry value is the one table they share: the service reads it again right before it counts a pick or a use, so two running apps never overwrite each other's picks, and it reads it again and calls `set_preferences` when an app gains focus, beside the existing `load_mode()`. The read, count and write are a few short registry calls on the commit path; two picks in two apps within the same instant could still lose one, which costs one pick. A host that cannot write the registry learns nothing: a pick that cannot be stored is not counted.

### 7. Where picks and uses are reported

- On every system keyboard, writing the suggestion shown first is a use, whether a tap, Space or punctuation writes it; only another suggestion is a pick. The first shown word can differ from the engine's own first word when the sentence decides it, and choosing what was already first teaches nothing.
- Phones: where `remember` is called today (a tapped suggestion that is not a completion, a joined word or a word taken up again; the Roman word only as described below), and a use where Space or punctuation writes the first suggestion. Literal fields are already excluded there; Android keeps its `IME_FLAG_NO_PERSONALIZED_LEARNING` check for both.
- Mac input source: a pick when the committed word was chosen with Tab or the arrow keys; a use when the first suggestion is committed. Nothing when `IsSecureEventInputEnabled()` is true. (`candidateSelected` is deliberately empty there: the mouse does not pick.)
- Windows keyboard: at `Kind::Commit`, a pick when the chosen suggestion is not the first, else a use. It already converts nothing in password fields.
- Pads: a pick where they call `remember` / `save_word` today, the Roman word included.

The system keyboards report a tap on the Roman word only while a learned word comes first for that spelling. The phones leave the Roman word out today (`value != session.roman`): it is the one-tap way to keep a word as typed once, and two such taps should not make every later `ma` stay Roman. But where the engine's own first word is the Roman word (`bus` in Nepali + EN), it is also the only way to undo a learned बस, so it counts there. `LearnedChoices.pick(…, keyboard: true)` makes that check against the map it holds. The pads learn the Roman word today and keep doing so. The engine rule is the same everywhere; only what is reported differs.

The one map per process is read on the phones' conversion threads and written on the main thread, so the adapters guard it (a lock in Swift, a `@Volatile` immutable map in Kotlin).

Whether a pick or use may be reported is decided in one small pure function per platform (`mayLearn(literal:, secure:)` in Swift, `mayLearn(literal, imeOptions)` in Kotlin), so the password and incognito cases have unit tests.

## Risks / Trade-offs

- A Mac or Windows pad user who relied on one pick now needs two → the issue asks for this; one pick no longer sticks by mistake.
- The leading words travel with each session query → at most 256 short pairs, usually a handful, encoded once per key; small against candidate generation.
- Pads do not report uses, so a pad word unused for a year yields to one pick of another word → pads are for drafts; the keyboards, where daily typing happens, report uses.
- Windows and Linux code cannot be built on the Mac this is developed on → the C++ pad store and the session logic have tests that run under clang here; the TSF glue is kept to a few lines and left to CI and a manual check.
- ABI 3 → an adapter paired with an older engine fails at load with the existing "Unsupported shared engine ABI" error rather than misbehaving.

## Migration Plan

Ships in the normal app updates. On first run each store imports its old data and removes it. Rolling back to an older app loses the learned words (the old keys are gone) but nothing else; the table stays on the device for the next update.
