## Context

**Learned choices live in the engine.** `engine/src/learning.rs` owns the rule and the stored text; `LearnedChoices.swift` keeps the text in the keyboard's `UserDefaults.standard`. The leading words go into `InputSession.learned`, one map for the process, sent as `learned` with every `session` query and never part of the session state (`Session::learned`, `#[serde(skip)]`), because the keyboard puts older session copies back. `order_learned` moves a learned word first in `Session::candidates` only when it is offered, and not for a word taken up again (`original`).

**Suggestions for a typed word.** `Session::candidates` takes the word part (`parts()`), reads it with `context`, builds the list with `contextual_candidates`, then `keep_original` and `order_learned`, adds the full stop or purnabiram, and the Roman word as typed last. The session's context holds Roman words, not what was written (`Session::commit`), and the keyboard writes the chosen value with one `insertText` (`commit` in `KeyboardViewController.swift`).

**English mode does not use the session.** `Session::append` refuses keys in English mode. Letters go into the text as typed (`englishComposition`), and `english::suggestions_for` gives suggestions and the one `correction` safe at a word boundary. In Nepali + EN the keyboard asks the same query for the Roman word: a `correction` there makes Space write the English word instead of the session's first (`pendingCorrection`). Corrections run only with **Auto-correct English** on and in fields that allow them (`pendingCorrection`, `reconcileOwnedState` clears a restore offer otherwise). After a correction, a tap on the restore pill puts the typed word back (`restoreCorrectedWord`); the marked span and the restore compare whole strings.

**The full suggestion list.** The chevron (`moreButton`) opens `CandidatePanel`, ending in "Wrong word? Tell us". `updateAllSuggestions` shows the chevron when the bar cannot show every suggestion or `wordToReport` has a word (a Nepali mode and two or more suggestions). In English mode `allSuggestions` has a list only when the engine has suggestions for the word at the caret. The Traditional layout (#183) hides the bar.

**iPhone storage and the system lexicon.** Full Access is optional (haptics, paste). The keyboard's own `UserDefaults.standard` and container need no permission. `UIInputViewController.requestSupplementaryLexicon` gives a keyboard, without Full Access, a read-only `UILexicon` of `UILexiconEntry` (`userInput`, `documentText`): the Text Replacement list, plus unpaired first and last names from Contacts and common words, with no source label and no change notification.

**Reports and analytics.** "Wrong word?" saves the typed word, the word it gave and up to five other suggestions to `ReportMailbox`; the app sends them only from its form. `NepTypeMobile/Analytics.swift` is not in the keyboard and its events carry no text.

## Goals / Non-Goals

**Goals:**
- One engine rule for entries that any frontend uses by handing over a list, as for learned choices.
- On iPhone, behave like iOS Text Replacement, and use the person's existing Text Replacement list.
- Add, edit and delete without Full Access; add the word being typed.

**Non-Goals:**
- Other platforms, Nepali completions, English slip suggestions, swipe typing, sync, import and export, the Traditional layout's Nepali keys.

## Decisions

### Following iOS
iPhone features behave like the iPhone's own keyboard (the iPhone number row was closed for that reason, PR #137).

| Behaviour | iOS keyboard | NepType |
| --- | --- | --- |
| Where the list is edited | Settings > General > Keyboard > Text Replacement | Keyboard settings > My words (a keyboard cannot write the iOS list) |
| Fields and order | Phrase, then Shortcut; Add, Save, Edit to delete | Same words and order; Add, Save, Edit, Delete |
| Blank shortcut | Keeps the phrase from being replaced | Keeps an English phrase as written; its lowercase letters are the key |
| The iOS list | Used | Read each time the keyboard appears, used after My words |
| Typing a shortcut | The phrase "automatically replaces" it; the key that triggers it is not documented | Space writes the phrase |
| Auto-Correction off | Undocumented; likely still replaces | Still writes the phrase |
| Field with autocorrection off | Undocumented; a forum post says it still replaces | Not applied (see below) |
| Typed word afterwards | Shown in quotation marks in the bar, a tap keeps it | Restore pill, as for corrections; the typed word in quotes in the full list |
| Phrases with spaces | Yes | Yes |
| Adding from the bar | None documented | Add to My words in the full list, asked for by the maintainer |
| Sync | iCloud | None: the list stays on the device |

Android will follow Android's own conventions in its follow-up, not copy these screens.

### The list travels like learned choices
- **Stored text, owned by the engine.** A `myWords` query takes the stored text, at most one edit (`add` or `remove` a shortcut and phrase) and the iOS entries (`system`, a list of shortcut and phrase pairs). It returns the text to store, the person's entries, the merged map, and the reason for a refused edit. Missing or damaged text is an empty list; entries outside the limits are dropped; a newer version is refused (`null`), left as stored and shown read-only. The text is `{"v":1,"words":{"neptype":["नेप्टाइप","NepType"]}}`.
- **The map goes with each lookup.** `InputSession.myWords`, set from the merged map, is one map for the process like `InputSession.learned`, sent with every `session` and `englishSuggestions` query. `Session::my_words` is `#[serde(skip)]` and passes the same limits.

The draft's single list inside the engine, behind a lock, would be hidden state that tests must reset and every host must set with a new call; the learned map already shows a per-call map is cheap. The merged map holds at most 256 entries, the size the learned design accepted.

### The iPhone's Text Replacement list
The keyboard calls `requestSupplementaryLexicon` each time it appears, keeps the pairs in memory only, and passes them as `system`. The engine merges: the person's entries first, then iOS entries that fit the limits and do not repeat a shortcut and kind already taken, until the map holds 256. An iOS entry whose phrase equals its shortcut ignoring case is skipped in every mode: the lexicon gives no source, and otherwise a contact named Maya would put `Maya` ahead of माया for `maya`. The cost: `iphone` → `iPhone` and iOS entries with a blank shortcut are not used, and have to be added in My words. iOS entries are never stored, shown as editable, reported or counted. A change in iOS Settings shows the next time the keyboard appears.

### One Nepali and one English phrase per shortcut
A phrase with any Devanagari letter is a **Nepali phrase**; any other is an **English phrase**. A shortcut holds at most one of each, so `neptype` gives नेप्टाइप in Nepali modes and `NepType` in English mode. Saving a second phrase of the same kind replaces the first after the person confirms. English mode never offers a Nepali phrase.

### Which typed words match
In every mode a typed word matches only when, with marks around it taken off, it is letters a–z alone with no capital after a small first letter (`neptype`, `Neptype`, `NEPTYPE`; not `nepType`, `we'll`, `wi-fi`, `neptype2`, nor `roTi`-style words `keeps_inner_capital` lets through). It is then lowercased. `english::key` is not used: it drops apostrophes and hyphens. In English mode a word in capitals is left as typed, as the autocorrect rules leave ALL-CAPS words.

In Nepali modes an exact shortcut wins; otherwise a shortcut of three or more letters plus one ending `fallback::ending` knows gives the Nepali phrase plus the ending's Devanagari, the longest shortcut winning. An English phrase takes no ending. The three-letter floor is the one `compound` uses.

### Order of suggestions
In `Session::candidates`, after `keep_original` and before `order_learned`: the Nepali phrase, then the English phrase, added when `candidates` lacks them and kept first in All Nepali. A learned word comes right after them. A full stop is handled as for any first suggestion (`neptype.` gives नेप्टाइप।). A word taken up again keeps its own spelling first. An English phrase in lower case takes the typed word's capitals, as English suggestions do (`Teh` gives `The` for `teh` → `the`); one with its own capitals is written as saved. The `session` reply gains `myWord`, the phrase used first, or null. Ranking with an empty list is unchanged.

### English mode and correction
`english::suggestions_for` takes the map and the rule above.

- **Nepali + EN:** for a word that matches an entry in any way, endings included, no `correction` and no `nepaliEnglish`. The session already puts the entry first.
- **English mode:** for an exact shortcut, no correction of the engine's own. When it has an English phrase that differs from the typed word after the case rule, that phrase is the first suggestion and the `correction`, and the reply sets `fromMyWords: true`. While two or more letters typed are the start of a shortcut with an English phrase, that phrase is the first suggestion, never the correction.
- **Not known:** the reply sets `unknown: true` for a word that meets the matching rule, is not in capitals, is not a form or shorthand in the English list (`exactly`), is not a protected Nepali word (`nepali_evidence`: lexicon or keep list) and is not a shortcut.

A correction with `fromMyWords` is a text replacement, not an autocorrection: the keyboard applies it on Space and keeps the restore offer with Auto-correct English on or off, as iOS keeps Text Replacement apart from Auto-Correction. The engine's own corrections still follow the switch. A restore puts the typed word into `suppressedEnglishWords`, which lives as long as the keyboard's view controller, so Space keeps that word until the entry is saved again or iOS loads the keyboard again; the person has just refused the phrase, which stays the first suggestion. Secure and literal fields are untouched. In a field that turns autocorrection off (`hostAutocorrectionOff`), the replacement is not applied: our bar shows no suggestions there, so the person could not see or undo it, and apps use such fields for usernames, codes and searches. Apple's behaviour there is undocumented, so it is compared on a device before this part is built.

### Phrases with spaces
A phrase may hold single spaces inside it, as iOS phrases do (`omw` → `On my way!`). The code carries one safely: the session's context keeps Roman words, not the written phrase; the keyboard writes the value with one `insertText`; and the restore and the tapped-word undo compare whole strings (`ownedMarkState`, `TappedCompletion.written`). A phrase longer than a host's clipped `contextBefore` loses the tapped-word undo, which already fails closed.

### My words beat learned choices
Learning is unchanged and may still hold words for a shortcut; they come after the entry. Picks never change an entry. Deleting an entry brings back what was learned.

### Limits
- Shortcut: 2 to 32 letters a–z, stored lowercase.
- Phrase: 1 to 64 characters, single spaces only inside, no line breaks or control characters (ZWJ and ZWNJ allowed), not mixing Latin letters with Devanagari. A phrase may equal its shortcut in any case.
- A blank shortcut takes the phrase's letters, lowercased, and is allowed only for an English phrase that is itself a valid shortcut. A Nepali phrase needs a shortcut, and the form says so.
- One Nepali and one English phrase per shortcut; at most 256 entries.

### Add to My words while typing
iOS has no such option; it is here because the maintainer asked for it on Dec 24. The last row of the full list is "Add to My words", or "Edit in My words" for a word that matched an entry, after "Wrong word?" where offered. It is for the word being typed or the word at the caret, with 2 to 32 Roman letters, never in secure or literal fields. The chevron keeps today's rule, plus one case: in English mode, a word the engine reports `unknown`, typed or at the caret, so the list opens even with no suggestions. The bar otherwise looks as it does today.

The form opens with the Phrase set to the selected suggestion in a Nepali mode, or the word as typed in English mode, and the Shortcut set to the Roman letters, lowercased. After a correction, the person taps the pill to restore the word; on Space the caret is then right after it, so it is the word at the caret. A word kept by tapping it in the bar has its space after it, so it is reached after one Delete. A restore after punctuation leaves the caret past the mark, so that word is added from settings.

After Save, Edit or Delete the keyboard sets `InputSession.myWords`, clears `englishLookupCache` (its key does not hold the list) and ranks the word being typed again. A Save or Edit also removes the shortcut from `suppressedEnglishWords` and clears `correctionDismissed` for the word being typed: both came from refusing the engine's own correction, and the save is a newer choice.

### Editing on iPhone: inside the keyboard
- **Settings → My words** lists entries as the phrase with its shortcut, with Add, Edit and Delete. It says the list stays on this phone and that the iPhone's Text Replacement list works too.
- **The form** has two fields, Phrase then Shortcut, filled with the keyboard's own keys through a small in-memory `NepTypeDocumentEditing` (the `testEditor` seam), while the host's word being typed is kept as a session copy. Shortcut uses the English letter keys with no conversion; Phrase uses the current mode and layout. Save is enabled only for an entry the engine accepts; otherwise its reason is shown. Typing in the form never reaches the host, learning, `typedRoman`, completions, reports or Add.

Rejected:
- *Only the iPhone's Text Replacement list, with no list of our own.* A keyboard cannot add to it, so there would be no adding while typing; its entries carry no source, so names and plain words cannot be told from real replacements; and the issue asks for a list in NepType's settings.
- *Editing in the NepType app.* Its storage reaches the keyboard only through the App Group or shared keychain, which need Full Access.
- *A system text field in the keyboard.* iOS shows no keyboard for it.
- *Learning entries automatically.* The issue asks that nothing is added unless the person asks.

### Storage on iPhone
The engine's text is kept in a file in the keyboard's own Application Support folder, excluded from backup, read by a `MyWords` class in `Sources/NepaliCore` like `LearnedChoices`. Learned choices use `UserDefaults.standard`, which is backed up; the issue asks that this list stays on the device. Neither list goes into `ReportMailbox`, the App Group, the pasteboard or analytics, and "Wrong word?" is not offered for a word that matched an entry.

### Relation to other changes
Learned choices (#273): same transport, entries first. English auto-correct (#290) and suggestions (#363): matching words are never corrected; entries replace on Space as text replacements. Traditional layout (#183): no matching and no Add from its Nepali keys; settings and English mode work. Nepali digits: shortcuts have no digits; phrases are written as saved. English swipe typing (spec only): unchanged; adding phrases to its vocabulary is a follow-up.

## Risks / Trade-offs

- [A shortcut plus an ending is another word the person meant] → Only shortcuts of three letters or more take endings, and the engine's word is still offered.
- [The map goes with every key press] → At most 256 entries, the size the learned map was judged fine at.
- [The iOS lexicon mixes in names and words, unlabelled] → Entries whose phrase equals the shortcut are skipped; real replacements like `iphone` → `iPhone` are lost with them and must be added in My words.
- [Space and Text Replacement with Auto-Correction off are undocumented by Apple] → Compared on a device before this part is built.
- [Leaving the list out of backups loses it on a new phone] → The issue asks that it stays on the device; the page says so.
