# keyboard/english-autocorrect Specification

## Purpose

Cautious automatic spelling correction for English words on the iPhone and Android keyboards, with the original typed word always one tap away.

## Requirements

### Requirement: Automatic correction on a word boundary

When **Auto-correct English** is on, in English mode, pressing a word boundary (Space, Return, or closing punctuation `, . ! ? ; : )`) after a word with a safe English correction SHALL replace that word with the correction and insert the boundary. It MUST NOT correct while letters are still being typed mid-word. On Android, Return commits the correction before an editor action without adding a newline.

#### Scenario: Space corrects a common slip

- **WHEN** the person types `teh` and presses Space in English mode
- **THEN** the text becomes `the ` and the suggestion bar offers `teh` to restore

#### Scenario: Return inserting a newline also corrects

- **WHEN** in a field where Return inserts a newline the person types `teh` and presses Return in English mode
- **THEN** the text becomes `the\n`

#### Scenario: iPhone Return sends the corrected word and line break separately

- **WHEN** on iPhone the person types `teh` and presses Return in English or Nepali + EN mode
- **THEN** `the` is committed first and the `\n` is sent in its own insert, so search/send fields act as Enter and never lose the line break

#### Scenario: Typing over selected text replaces the selection

- **WHEN** the person selects text and presses Space, Return, `.`, or types a letter in English or Nepali + EN mode, with Auto-correct English on or off
- **THEN** the key replaces the selected text instead of doing nothing

#### Scenario: Android Return editor action corrects before acting

- **WHEN** on Android the person types `teh` and presses Return where the editor requests a search, send, next, done, raw key, or custom action
- **THEN** `the` is committed before the editor action runs and no newline is inserted

#### Scenario: Punctuation also corrects

- **WHEN** the person types `dont` and presses `.` in English mode
- **THEN** the text becomes `don't.`

#### Scenario: Closing parenthesis is a boundary

- **WHEN** the person types `teh` and presses `)` in English mode
- **THEN** the text becomes `the)`

#### Scenario: Mid-word typing does not rewrite

- **WHEN** the person has typed `teh` without pressing a boundary
- **THEN** the text field still contains `teh`

### Requirement: Case-preserving corrections

Automatic correction SHALL preserve the typed word's ordinary capitalization: lowercase stays lowercase and an initial capital stays an initial capital. Correction MUST preserve forms with their own capitals (such as `I` or `don't`).

#### Scenario: Sentence-start capitalization

- **WHEN** the person types `Teh` and presses Space in English mode
- **THEN** the text becomes `The `

#### Scenario: Sentence capitalization with marked text excluded from host context

- **WHEN** on iPhone a host excludes marked text from surrounding context and the person starts a sentence in English mode with sentence capitalization
- **THEN** the word is capitalized and the correction preserves the initial capital

#### Scenario: Contraction keeps its apostrophe and case

- **WHEN** the person types `Dont` and presses Space in English mode
- **THEN** the text becomes `Don't `

### Requirement: Conservation for known and intentional words

Autocorrection SHALL NOT automatically change a typed word that is already a known English word or shorthand in the engine, a prefix completion, an ALL-CAPS acronym, or a word with internal capitals. It MUST only apply spelling fixes, never completions of an unfinished word.

#### Scenario: Real words stay as typed

- **WHEN** the person types `form` or `from` and presses Space in English mode
- **THEN** the typed word stays unchanged

#### Scenario: Shorthand and acronyms stay as typed

- **WHEN** the person types `u`, `thx`, or `API` and presses Space in English mode
- **THEN** the typed word stays unchanged

#### Scenario: Completions remain suggestions

- **WHEN** the person types `hel` and presses Space in English mode
- **THEN** `hel` stays in the text and `hello` is offered as a suggestion only

#### Scenario: Mixed-case identifiers stay as typed

- **WHEN** the person types `iPhone` or `NepType` and presses Space in English mode
- **THEN** the typed word stays unchanged

#### Scenario: Lowercase known English words are not auto-capitalized

- **WHEN** the person types `monday` or `tuesday` and presses Space in English or Nepali + EN mode
- **THEN** the lowercase typed word stays as typed and any capitalized suggestion is only tappable

#### Scenario: Sentence-start real words keep their capitalization

- **WHEN** the person starts a sentence with `Well`, `Its`, or `Actions` and presses Space in English or Nepali + EN mode
- **THEN** the word stays as typed and is not changed to `We'll`, `It's`, or `Action`; lowercase real words are equally protected

### Requirement: Nepali words, names, and places are protected in both modes

The Nepali word guard SHALL apply in both English and Nepali + EN modes. Autocorrection MUST NOT automatically change Roman Nepali words or common Nepali chat words, names, and places, using existing bundled Nepali evidence plus a documented project-authored keep list; any new list MUST state its source and reuse terms.

#### Scenario: Common Nepali names and places stay as typed in English mode

- **WHEN** the person types `sita`, `binod`, `didi`, `jasto`, `kathmandu`, `nepal`, `nepali`, or `pokhara` and presses Space in English mode
- **THEN** the typed word stays unchanged and no English word replaces it

#### Scenario: Same protected words stay in Nepali + EN mode

- **WHEN** the person types `sita`, `binod`, `didi`, `jasto`, `kathmandu`, `nepal`, `nepali`, or `pokhara` and presses Space in Nepali + EN mode
- **THEN** no English autocorrection changes the word

#### Scenario: Guard list has documented provenance

- **WHEN** a maintainer reviews the project-authored keep list
- **THEN** its header states the source, project MIT reuse terms, and that it adds no undocumented third-party data

### Requirement: Ambiguous corrections remain suggestions

When no eligible correction clears the engine's autocorrect floor (final adjusted score at least 40) and margin (at least 10 over the next eligible candidate), the keyboard SHALL keep the typed word as the automatic choice and offer fixes as suggestions only.

#### Scenario: Near-tie is not automatic

- **WHEN** the person types `wich` and presses Space in English mode
- **THEN** the suggestions are `which`, `with`, `rich`, and the text stays `wich `

#### Scenario: Rare guess below the floor is not automatic

- **WHEN** the person types `awng` and presses Space in English mode
- **THEN** `awing` is offered as a suggestion only and the text stays `awng `

### Requirement: Safe corrections in Nepali + EN mode

In Nepali + EN mode, a pending English correction SHALL apply on the same Space/Return/closing-punctuation boundaries as English mode (including Android Return editor actions), only when the engine finds no curated/high-frequency Nepali evidence and the candidate is common, everyday, or high-frequency English or context leans English. In a fresh field with no English context, automatic correction SHALL be limited to high-confidence one-slip fixes to very common English words; weaker fixes remain tappable suggestions so likely Roman Nepali words are not rewritten. It MUST NOT change a likely Nepali word.

#### Scenario: English typo in a fresh field is corrected

- **WHEN** the person types `teh` and presses Space in Nepali + EN mode in a fresh field
- **THEN** the text becomes `the ` with `teh` offered to restore

#### Scenario: Contraction in a fresh Nepali + EN field is corrected

- **WHEN** the person types `dont` and presses Space in a fresh field in Nepali + EN mode
- **THEN** the text becomes `don't ` with `dont` offered to restore

#### Scenario: One-letter I in a fresh Nepali + EN field is corrected

- **WHEN** the person types `i` and presses Space in a fresh field in Nepali + EN mode
- **THEN** the text becomes `I ` with `i` offered to restore

#### Scenario: Likely Nepali word is left to Nepali behavior

- **WHEN** the person types `pani`, `khaen`, or `ghamle` and presses Space in a fresh Nepali + EN field
- **THEN** existing Nepali behavior applies and no English autocorrection runs

#### Scenario: Weak English typo in a fresh Nepali + EN field stays a suggestion

- **WHEN** the person types a less common English slip such as `wrold` in a fresh Nepali + EN field with no English context
- **THEN** the text stays as typed and `world` is offered as a suggestion only; with English context (`the wrold`) it is corrected

#### Scenario: Unknown Roman token beside Nepali text is not autocorrected

- **WHEN** the person types `ma ghar wrold` and presses Space in Nepali + EN mode
- **THEN** `wrold` is not corrected to `world` and existing Nepali behavior applies

#### Scenario: Nepali + EN Return and punctuation are correction boundaries

- **WHEN** a pending correction is active in Nepali + EN mode and the person presses Return in a newline field, or presses `.` after `dont`
- **THEN** `the\n` or `don't.` is committed; `.` preserves the restore offer, while iPhone Return sends the newline in its own insert and does not keep a restore offer

#### Scenario: Android Return editor action corrects in Nepali + EN before acting

- **WHEN** on Android a pending correction is active in Nepali + EN mode and the person presses Return where the editor requests a search, send, next, done, raw key, or custom action
- **THEN** the correction is committed before the editor action runs and no newline is inserted

#### Scenario: All Nepali never autocorrects English

- **WHEN** the person types `teh` and presses Space in All Nepali mode
- **THEN** English autocorrection does not run and existing All Nepali behavior is unchanged

### Requirement: Pending correction is visible before the boundary

While typing a word with a safe correction not suppressed for the session and **Auto-correct English** is on, the suggestion bar SHALL highlight the correction as the word Space will write and keep the typed word as a one-tap choice. When no correction exists or is suppressed, English mode keeps the typed word highlighted with suggestions, while Nepali + EN keeps the existing Session candidate layout, with the English suggestion slot only where the requirement "Nepali + EN offers another way to write a word that stays English" applies.

#### Scenario: Bar keeps typed word when nothing is safe

- **WHEN** the person has typed `form` or `hel` in English mode
- **THEN** the typed word is highlighted in the center and any other choices are suggestions only

#### Scenario: Marked word omitted from host context is still offered

- **WHEN** on iPhone the host omits the uncommitted marked/composing word from surrounding context and the person has typed `teh` in English or Nepali + EN mode
- **THEN** the bar still highlights `the` and pressing Space writes `the `

#### Scenario: Sentence-clipped host still corrects ordinary text

- **WHEN** on iPhone a sentence-clipped or short-context host returns no line start for ordinary multi-sentence text typed through the keyboard with no unclosed inline code, and the person has typed `teh`
- **THEN** the bar highlights `the` and pressing Space writes `the `

#### Scenario: Suppressed word keeps typed word highlighted in English mode

- **WHEN** in English mode the person restores `teh` and later types `teh` again before pressing Space
- **THEN** the highlighted choice is `teh`, `the` is only a suggestion, and Space writes `teh `

#### Scenario: Suppressed word keeps existing Nepali + EN layout

- **WHEN** in Nepali + EN mode the person restores `teh` after a correction and later types `teh` again before pressing Space
- **THEN** no pending English correction bar slot appears and the existing Nepali + EN candidate layout/conversion applies

### Requirement: Suggestion bar slots are exact

With a pending correction, the English bar SHALL show typed word on the left, highlighted correction in the middle, and runner-up suggestion on the right. The Nepali + EN bar SHALL show typed Roman word on the left, highlighted correction in the middle, and best Nepali choice on the right, with the remaining choices on the next page. With no pending correction, when the engine names an English suggestion for the Nepali + EN bar, that bar SHALL show the typed Roman word, the first Nepali spelling and the first named English suggestion, arranged like every Nepali + EN bar so the word Space writes is highlighted in the middle; the next pages SHALL keep the typed word on the left and show Nepali choices only, two at a time: the best completion, then the remaining Nepali spellings.

#### Scenario: English bar shows exact slots for a pending correction

- **WHEN** the person has typed `teh` in English mode with Auto-correct English on before pressing Space
- **THEN** the left slot is `teh`, the middle highlighted choice is `the`, and the right slot is the runner-up English suggestion

#### Scenario: Nepali + EN bar shows exact slots for a pending correction

- **WHEN** the person has typed `teh` in a fresh field in Nepali + EN mode with Auto-correct English on before pressing Space
- **THEN** the left slot is `teh`, the middle highlighted choice is `the`, the right slot is the best Nepali choice, and the remaining Nepali/English choices are on the next page

#### Scenario: Tapping the highlighted correction in Nepali + EN commits it

- **WHEN** the person types `teh` in a fresh field in Nepali + EN mode and taps the highlighted `the` in the middle slot
- **THEN** the text becomes `the `, composition clears, and `teh` is offered to restore

#### Scenario: Tapping the typed word in Nepali + EN keeps it

- **WHEN** the person types `teh` in a fresh field in Nepali + EN mode and taps the left `teh` choice
- **THEN** the text becomes `teh ` and no correction is applied

#### Scenario: Selecting a Nepali candidate cancels the pending correction

- **WHEN** a pending English correction is offered in Nepali + EN mode and the person selects the best Nepali choice or a candidate from the next page
- **THEN** that candidate commits and the pending English correction is cleared without being applied

#### Scenario: Nepali + EN bar shows an English suggestion for a word that stays English

- **WHEN** the person has typed `its` in a fresh field in Nepali + EN mode with Auto-correct English on
- **THEN** the left slot is the best Nepali spelling, the middle highlighted choice is `its`, and the right slot is `it's`

#### Scenario: Highlighted Nepali choice keeps the middle slot

- **WHEN** the word Space writes for a typed word that stays English is a Nepali spelling, such as one the person chose before
- **THEN** the left slot is the typed Roman word, the middle highlighted choice is that Nepali spelling, and the right slot is the best English suggestion

#### Scenario: Next pages stay Nepali

- **WHEN** the person has typed `its` in Nepali + EN mode and turns to the next page of the bar
- **THEN** the page shows `its` on the left and Nepali choices only, the selected choice is a Nepali one as today, and Space writes that Nepali choice

#### Scenario: All suggestions lists the English suggestion after the typed word

- **WHEN** the person has typed `its` in Nepali + EN mode and opens the All suggestions list
- **THEN** the list holds `its`, then `it's`, then every Nepali spelling and the completions

### Requirement: Auto-correct English setting defaults on

The keyboard settings SHALL include an **Auto-correct English** switch, stored locally and on by default, applying to English and Nepali + EN modes. When off, automatic English corrections and pending/restore offers MUST NOT appear: English mode keeps its existing typed-word-centered bar with tappable suggestions and restorable typed word; Nepali + EN keeps existing Session conversion/candidates unchanged.

#### Scenario: Fresh install defaults to on

- **WHEN** the person opens the keyboard settings on a fresh install with no saved switch value
- **THEN** the Auto-correct English switch is on and automatic correction is enabled

#### Scenario: Off keeps English typed word and tappable suggestions

- **WHEN** Auto-correct English is off, the person types `teh`, and presses Space in English mode
- **THEN** the text stays `teh `, the typed word is highlighted, and `the` is offered as a tappable suggestion

#### Scenario: Off preserves existing Nepali + EN behavior

- **WHEN** Auto-correct English is off, the person types `teh`, and presses Space in Nepali + EN mode
- **THEN** no English correction is applied and the existing Session conversion/candidate behavior is unchanged

#### Scenario: Turning the switch on enables automatic correction

- **WHEN** the person turns Auto-correct English on and types `teh` followed by Space in English mode
- **THEN** the text becomes `the ` with `teh` offered to restore

### Requirement: Typed word stays one tap away

After a correction, while its owned marked/composing span stays intact, the keyboard SHALL offer the original word as a one-tap choice while the caret remains at the corrected word's end with at most one trailing boundary character. Tapping it restores the original (removing Space's space, preserving punctuation/newline) and suppresses that fix for the session; host loss clears the offer without rewriting text.

#### Scenario: Restore after Space correction

- **WHEN** `teh` becomes `the ` on Space and the person taps the offered `teh`
- **THEN** the text becomes `teh` with no trailing space

#### Scenario: Restore after punctuation preserves the mark

- **WHEN** `dont` becomes `don't.` on `.` and the person taps the offered `dont`
- **THEN** the text becomes `dont.`

#### Scenario: Android restore after Return preserves the newline

- **WHEN** on Android `teh` becomes `the\n` on Return and the person taps the offered `teh`
- **THEN** the text becomes `teh\n`

#### Scenario: Restored word is not corrected again in the session in English mode

- **WHEN** in English mode the person restores `teh` after a correction and later types `teh` followed by Space again
- **THEN** the text stays `teh ` and the correction is not applied automatically

#### Scenario: Restored word suppresses only English correction in Nepali + EN mode

- **WHEN** in Nepali + EN mode the person restores `teh` after a correction and later types `teh` followed by Space again
- **THEN** no English automatic correction runs and the existing Nepali + EN conversion/candidate behavior applies

#### Scenario: Trailing space deleted keeps restore available

- **WHEN** `teh` becomes `the ` on Space and the person presses Delete once to remove only the space
- **THEN** the text is `the` and the `teh` restore choice is still offered

#### Scenario: Trailing punctuation or Android newline deleted keeps restore available

- **WHEN** on Android `teh` becomes `the.` or `the\n`, or on either platform it becomes `the.`, and the person presses Delete once
- **THEN** the text is `the`, the `teh` restore choice is still offered, and a second Delete edits the word and clears the offer

#### Scenario: Editing clears the restore offer

- **WHEN** after a correction the person edits the corrected word or starts the next word
- **THEN** the old restore choice is no longer offered

### Requirement: Protected fields and literal tokens are never rewritten

Autocorrection SHALL NOT apply in protected fields: secure/password, one-time-code, email, URL, phone or number fields, fields with autocorrection or suggestions off (`autocorrectionType == .no` on iOS, `TYPE_TEXT_FLAG_NO_SUGGESTIONS` on Android), or NepType's Roman input pad. It MUST leave URLs, emails, inline code, paths, hashtags, numbers, emoji, existing Devanagari and mixed-script tokens untouched where the context exposes them.

#### Scenario: Protected field types literally

- **WHEN** the person types `teh` and presses Space in a password, email, URL, or literal field
- **THEN** the text stays `teh ` with no replacement

#### Scenario: Autocorrection-off and suggestions-off fields suppress English correction

- **WHEN** the person types `teh` and presses Space in English mode in a field with iOS `autocorrectionType == .no` or Android `TYPE_TEXT_FLAG_NO_SUGGESTIONS`
- **THEN** the text stays `teh ` and no pending correction is offered

#### Scenario: Suggestions-off fields keep existing Nepali + EN conversion

- **WHEN** the person types `teh` and presses Space in Nepali + EN mode in a field with iOS `autocorrectionType == .no` or Android `TYPE_TEXT_FLAG_NO_SUGGESTIONS`
- **THEN** no English correction or pending correction offer is applied and existing Nepali + EN Session conversion/suggestions continue unchanged, including Android setup practice

#### Scenario: Links, code, and paths stay untouched

- **WHEN** the person types or edits `https://teh.com`, `me@teh`, `` `teh` ``, `src/teh`, `#teh`, or `३teh` and presses a boundary
- **THEN** no autocorrection changes that token

#### Scenario: Long inline code span typed through the keyboard is not corrected

- **WHEN** the person types an opening backtick, more than 48 characters, `teh`, and a boundary in one field, including on a sentence-clipped or short-context host
- **THEN** no autocorrection changes the text inside the span

#### Scenario: Visible unmatched backtick suppresses in an existing field

- **WHEN** the keyboard opens in an existing field whose available context contains an unclosed backtick before `teh`, and the person presses a boundary
- **THEN** no autocorrection is applied and the text stays as typed

#### Scenario: Existing-message clipping does not disable ordinary correction

- **WHEN** on iPhone the person edits an existing message in a sentence-clipped or short-context editor whose visible context has no unmatched backtick, types `teh`, and presses Space
- **THEN** the text becomes `the `, with no correction disabled merely because the line start was not visible

### Requirement: Automatic correction never rewrites committed text

Automatic boundary correction SHALL apply only to the keyboard's own uncommitted marked or composing word and write the correction with the boundary without deleting or rewriting committed text. On iPhone, the corrected word and boundary SHALL stay the keyboard's marked span while restore is offered, and restore MUST replace only that span in one insertText; if the host loses or changes the span, the keyboard SHALL clear the offer and leave text untouched.

#### Scenario: Committed or lost marked word is left alone

- **WHEN** on iPhone the marked word is committed or dropped by the host after `teh` and before Space
- **THEN** no replacement or deletion occurs and the text remains as the host has it

#### Scenario: iPhone restore replaces only the marked span

- **WHEN** on iPhone `teh` becomes marked `the ` and the person taps the offered `teh`
- **THEN** one `insertText` replaces only the marked span with `teh`, no committed text is deleted, and the text becomes `teh`

#### Scenario: iPhone lost marked span clears restore without rewrite

- **WHEN** on iPhone after `teh` becomes marked `the ` the host unmarks or changes the span before the person taps `teh`
- **THEN** the restore offer clears and no post-commit replacement or deletion occurs

### Requirement: Only the exact current-document word is replaced

Autocorrection MUST only replace the exact word immediately before the caret in the current document. If the caret moved, a selection exists, the document changed, or the keyboard's marked/composing word was lost before the boundary, the keyboard SHALL leave the text alone.

#### Scenario: Caret moved before boundary

- **WHEN** the person moves the caret away from the typed word or the document changes before pressing Space
- **THEN** the keyboard does not rewrite the earlier word

### Requirement: Undo and redo preserve whole-word actions

On Android, the keyboard SHALL issue an automatic boundary correction as one `commitText` replacing the composing word and a restore as one guarded batch edit, never ungrouped multi-call deletion. Host undo grouping is host-implemented; documented Android hosts SHALL be verified to group that edit as one Undo/Redo step. On iPhone, UIKit has no undo grouping API; correction and restore SHALL stay single edits over the owned marked span, with Undo/Redo verified as a manual host check.

#### Scenario: Android undo and redo boundary correction where host groups the edit

- **WHEN** on an Android host that records the keyboard's single commit as one undo step, `teh` plus Space becomes `the `, the person presses Undo, then Redo
- **THEN** Undo leaves `teh` and Redo returns `the `

#### Scenario: Android undo and redo restore where host groups the batch

- **WHEN** on an Android host that records the keyboard's guarded batch edit as one undo step, `the ` is restored to `teh`, the person presses Undo, then Redo
- **THEN** Undo returns `the ` and Redo returns `teh`

### Requirement: Existing suggestion choices still work

Existing English suggestions SHALL remain available and tappable in English mode, including when no automatic correction applies or the setting is off; Nepali + EN keeps its existing Session suggestions and choices; a word with an English suggestion in its bar moves the Nepali choice that suggestion displaced to the next page. Tapping a suggestion MUST still replace the typed word and keep the typed word available to restore.

#### Scenario: Suggestions still offered

- **WHEN** the person types `teh` in English mode
- **THEN** the suggestions include `the` and the typed word `teh`, and tapping `the` replaces the word as before

#### Scenario: Manual suggestion and typed-word taps work with marked text excluded from host context

- **WHEN** on iPhone a host excludes marked text from surrounding context and the person types `goi` then taps `going` or taps the typed-word choice
- **THEN** the offered replacement replaces the marked word correctly and keeps the typed word available to restore

#### Scenario: Completion tap unchanged

- **WHEN** the person types `goi` in English mode and taps `going`
- **THEN** the text becomes `going ` with `goi` available to restore

#### Scenario: Existing Nepali + EN suggestions remain unchanged

- **WHEN** the person is composing in Nepali + EN mode and selects an existing Session suggestion
- **THEN** the existing corresponding candidate choice and commit behavior still work

#### Scenario: Displaced Nepali choice stays reachable

- **WHEN** the person has typed `its` in Nepali + EN mode and the English suggestion has taken the third slot
- **THEN** the completion or second Nepali spelling that slot showed before is on the next page and in the All suggestions list, and selecting it commits it as before

### Requirement: Measured test set with strict wrong-change limits

A checked-in evaluation set SHALL cover English typos plus real words, Roman Nepali words, common Nepali chat words, common Nepali names and places, and protected tokens across English, Nepali + EN, and All Nepali modes. Its verifier MUST enforce zero wrong automatic changes on keep/keep-Nepali categories and at most 0.5% wrong automatic changes overall.

#### Scenario: Protected categories have zero wrong automatic changes

- **WHEN** the evaluation verifier runs every keep and keep-Nepali case, including `sita`, `binod`, `didi`, and `jasto`
- **THEN** it reports zero automatic changes on those cases and fails if any occurs

#### Scenario: Overall wrong-change limit is enforced and broken down

- **WHEN** the evaluation verifier runs all cases
- **THEN** it prints per-category counts and every wrong change, passes only when the overall wrong automatic-change rate is at most 0.5%, and always has at least 200 typo, 150 keep, and 200 keep-Nepali cases

### Requirement: Typing performance stays within the existing budget

Autocorrection SHALL keep keyboard typing responsive: English and Nepali + EN per-key latency with the setting on MUST stay within the existing keyboard key budget and add no model loading, network, or background work to typing. The Nepali guard SHALL run only when an automatic correction candidate exists and use bounded in-memory lookups.

#### Scenario: English and Nepali + EN typing with autocorrect on stays in budget

- **WHEN** the iPhone simulator host types sample English and Nepali + EN words with Auto-correct English on
- **THEN** each mode's median and p95 key times stay within the existing key budget and the on median is at most 1 ms slower than the same mode with Auto-correct English off

#### Scenario: Ordinary typed words stay fast

- **WHEN** the person types ordinary English, Nepali + EN, or protected words that have no automatic correction candidate
- **THEN** per-key latency stays within the existing keyboard key budget with no model load or network work

### Requirement: Offline and no new third-party data

Autocorrection SHALL use existing bundled English/Nepali data plus a small documented project-authored MIT keep list and run entirely on the device. It MUST NOT add a new model, undocumented third-party dataset, download, or network request, or send typed text anywhere.

#### Scenario: Correction works offline

- **WHEN** the device has no network connection and the person types `teh` followed by Space
- **THEN** the correction still works using the bundled engine data

#### Scenario: New guard list is documented

- **WHEN** the keep list is added to the engine data
- **THEN** its header records that it is project-authored under the project MIT licence, with no third-party source or reuse restriction omitted

### Requirement: Nepali + EN offers another way to write a word that stays English

In Nepali + EN mode, when no correction is pending or was paged away, the bar SHALL add an English suggestion for the word being typed only from the list the engine names for that mode. The engine SHALL name a suggestion only when the lookup has no automatic correction, the suggestion is another way to write the typed letters (an apostrophe, capitals or the usual long form, such as `it's` for `its`), and Nepali + EN's own first choice for the word is the typed word in English letters. The iPhone and Android keyboards SHALL tell the engine that first choice from their composing session, so the engine judges it from the same context the bar shows. The rest of an unfinished word and near words MUST NOT be named. The decision MUST be made in the shared engine, not in the iPhone or Android code. The bar SHALL show the suggestion only when the looked-up word is exactly the Roman word being composed. A word the engine writes in Devanagari, and a word with no such other way to write it, MUST keep the bar it has today. Showing the suggestion MUST NOT change what Space, Return or punctuation write, on the first page or after turning the page. Tapping the suggestion SHALL write it with a space and offer the typed word as the one-tap restore choice. The suggestion SHALL NOT appear when Auto-correct English is off, in protected or suggestions-off fields, with a selection, with the caret inside the word, or in All Nepali mode.

#### Scenario: its offers it's

- **WHEN** the person types `its` in a fresh field in Nepali + EN mode
- **THEN** `it's` is shown in the bar as a one-tap choice and `its` stays the highlighted word

#### Scenario: well and were offer their contractions

- **WHEN** the person types `well` or `were` in Nepali + EN mode
- **THEN** the bar offers `we'll` or `we're` as a one-tap choice

#### Scenario: Space still writes the typed word

- **WHEN** the person types `its`, `well`, or `were` and presses Space, Return, or closing punctuation in Nepali + EN mode
- **THEN** the typed word is written unchanged and no English suggestion is applied

#### Scenario: Tapping the English suggestion writes it and offers the typed word back

- **WHEN** the person types `its` in Nepali + EN mode and taps `it's`
- **THEN** the text becomes `it's `, composition clears, and `its` is offered to restore; tapping it gives `its`

#### Scenario: Roman Nepali words keep today's bar

- **WHEN** the person types `pani`, `sita`, `khaen`, `ghamle`, or `hel` in Nepali + EN mode
- **THEN** the bar shows the same choices as before this change and no English suggestion is added

#### Scenario: A word written in Devanagari gets no English slot even with another way to write it

- **WHEN** the person types `nepal`, `kathmandu`, or `thats` in Nepali + EN mode, which English mode would offer as `Nepal`, `Kathmandu`, and `that's` but Nepali + EN writes in Devanagari
- **THEN** the engine names no suggestion and the bar shows the same choices as before this change

#### Scenario: Nepali words before the word can keep it in Nepali

- **WHEN** the engine is asked about `r` alone and about `ram r` in mode 0
- **THEN** it names `are` for `r` alone and nothing for `ram r`, where Nepali + EN writes the word in Devanagari

#### Scenario: Words both languages use keep today's bar

- **WHEN** the person types `the`, `sun`, `ka`, `me`, `to`, `par`, `time`, `office`, or `we` in Nepali + EN mode
- **THEN** the bar shows the same choices as before this change: no `they`, `Sunday`, `officer`, `were` or other English guess takes a slot

#### Scenario: Engine names the suggestions

- **WHEN** the engine's `englishSuggestions` operation is asked about `its` in mode 0, and about `pani`, `the` and `teh` in mode 0 and `its` in modes 1 and 2
- **THEN** the first answer has `nepaliEnglish` equal to `["it's"]` and the others have no `nepaliEnglish`

#### Scenario: The session's own choice decides after punctuation

- **WHEN** the person types `hello,` and then `london` in Nepali + EN mode, and the bar's first choice for `london` is the Devanagari word
- **THEN** no `London` slot is shown; and when the engine is asked about `hello, london` in mode 0 it names `London` if told the session writes `london` and nothing if told the session writes `लन्डन`

#### Scenario: A bracket typed before the word gives no English slot

- **WHEN** the Roman word being composed is `(its`, so it is not exactly the looked-up word `its`
- **THEN** the bar shows today's choices and no English suggestion

#### Scenario: Setting off or a suggestions-off field keeps today's bar

- **WHEN** Auto-correct English is off, or the field has iOS `autocorrectionType == .no` or Android `TYPE_TEXT_FLAG_NO_SUGGESTIONS`, and the person types `its` in Nepali + EN mode
- **THEN** no English suggestion is shown and the existing Nepali + EN bar is unchanged

#### Scenario: All Nepali never offers English suggestions

- **WHEN** the person types `its` in All Nepali mode
- **THEN** no English suggestion is shown

#### Scenario: Pending correction keeps its own layout

- **WHEN** the person types `teh` in a fresh field in Nepali + EN mode with Auto-correct English on
- **THEN** the bar shows the pending correction layout (`teh`, highlighted `the`, best Nepali choice) and not the English suggestion layout
