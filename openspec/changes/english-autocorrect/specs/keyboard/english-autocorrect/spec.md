# Spec Delta

## Purpose

Cautious automatic spelling correction for English words on the iPhone and Android keyboards, with the original typed word always one tap away.

## ADDED Requirements

### Requirement: Automatic correction on a word boundary

In English mode, when a word boundary (Space, Return, or closing punctuation `, . ! ? ; : )`) is pressed after a word with a safe English correction, the keyboard SHALL replace that word with the correction and insert the boundary. It MUST NOT correct while letters are still being typed mid-word. On Android, Return commits the correction before an editor action without adding a newline.

#### Scenario: Space corrects a common slip

- **WHEN** the person types `teh` and presses Space in English mode
- **THEN** the text becomes `the ` and the suggestion bar offers `teh` to restore

#### Scenario: Return inserting a newline also corrects

- **WHEN** in a field where Return inserts a newline the person types `teh` and presses Return in English mode
- **THEN** the text becomes `the\n`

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

### Requirement: Ambiguous corrections remain suggestions

When no eligible correction clears the engine's autocorrect floor (final adjusted score at least 40) and margin (at least 10 over the next eligible candidate), the keyboard SHALL keep the typed word as the automatic choice and offer fixes as suggestions only.

#### Scenario: Near-tie is not automatic

- **WHEN** the person types `wich` and presses Space in English mode
- **THEN** the suggestions are `which`, `with`, `rich`, and the text stays `wich `

#### Scenario: Rare guess below the floor is not automatic

- **WHEN** the person types `awng` and presses Space in English mode
- **THEN** `awing` is offered as a suggestion only and the text stays `awng `

### Requirement: Safe corrections in Nepali + EN mode

In Nepali + EN mode, the keyboard SHALL apply an English correction only when the engine finds no curated or high-frequency Nepali evidence for the typed word or nearby context and the candidate correction is common, everyday, or high-frequency English or the context leans English. It MUST NOT override a preferred or trusted high-frequency Nepali reading or change a likely Nepali word.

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

- **WHEN** the person types `pani` and presses Space in Nepali + EN mode
- **THEN** existing Nepali behavior applies and no English autocorrection runs

#### Scenario: Unknown Roman token beside Nepali text is not autocorrected

- **WHEN** the person types `ma ghar wrold` and presses Space in Nepali + EN mode
- **THEN** `wrold` is not corrected to `world` and existing Nepali behavior applies

#### Scenario: All Nepali never autocorrects English

- **WHEN** the person types `teh` and presses Space in All Nepali mode
- **THEN** English autocorrection does not run and existing All Nepali behavior is unchanged

### Requirement: Pending correction is visible before the boundary

While typing a word with a safe correction not suppressed for the session, the suggestion bar SHALL highlight the correction as the word Space will write and keep the typed word as an explicit one-tap choice. When no safe correction exists or it is suppressed, the typed word SHALL remain highlighted and any correction only a suggestion.

#### Scenario: Bar shows what Space will write

- **WHEN** the person has typed `teh` in English mode before pressing Space
- **THEN** the middle highlighted choice is `the` and `teh` is offered as a one-tap choice

#### Scenario: Bar keeps typed word when nothing is safe

- **WHEN** the person has typed `form` or `hel` in English mode
- **THEN** the typed word is highlighted and any other choices are suggestions only

#### Scenario: Nepali + EN bar highlights the pending correction

- **WHEN** the person has typed `teh` in a fresh field in Nepali + EN mode before pressing Space
- **THEN** the middle highlighted choice is `the`, `teh` is an explicit one-tap choice, and existing Nepali candidates remain available

#### Scenario: Marked word omitted from host context is still offered

- **WHEN** on iPhone the host omits the uncommitted marked/composing word from surrounding context and the person has typed `teh` in English or Nepali + EN mode
- **THEN** the bar still highlights `the` and pressing Space writes `the `

#### Scenario: Sentence-clipped host still corrects ordinary text

- **WHEN** on iPhone a sentence-clipped or short-context host returns no line start for ordinary multi-sentence text typed through the keyboard with no unclosed inline code, and the person has typed `teh`
- **THEN** the bar highlights `the` and pressing Space writes `the `

#### Scenario: Suppressed word keeps typed word highlighted

- **WHEN** the person restores `teh` and later types `teh` again before pressing Space
- **THEN** the highlighted choice is `teh`, `the` is only a suggestion, and Space writes `teh `

#### Scenario: Tapping the highlighted correction in Nepali + EN commits it

- **WHEN** the person types `teh` in a fresh field in Nepali + EN mode and taps the highlighted `the`
- **THEN** the text becomes `the `, composition clears, and `teh` is offered to restore

#### Scenario: Tapping the typed word in Nepali + EN keeps it

- **WHEN** the person types `teh` in a fresh field in Nepali + EN mode and taps the typed `teh` choice
- **THEN** the text becomes `teh ` and no correction is applied

#### Scenario: Selecting a Nepali candidate cancels the pending correction

- **WHEN** a pending English correction is offered in Nepali + EN mode and the person selects a Nepali candidate
- **THEN** that candidate commits and the pending English correction is cleared without being applied

### Requirement: Typed word stays one tap away

After an automatic correction, while its owned marked/composing span stays intact, the keyboard SHALL keep the original word as a one-tap choice while the caret stays at the corrected word's end with a single trailing boundary character (space, newline, or `, . ! ? ; : )`). Tapping it restores the word without trailing space after Space, preserves a newline or punctuation boundary, and suppresses it for the session; if the host loses the span, clear the offer without rewriting text.

#### Scenario: Restore after Space correction

- **WHEN** `teh` becomes `the ` on Space and the person taps the offered `teh`
- **THEN** the text becomes `teh` with no trailing space

#### Scenario: Restore after punctuation preserves the mark

- **WHEN** `dont` becomes `don't.` on `.` and the person taps the offered `dont`
- **THEN** the text becomes `dont.`

#### Scenario: Restore after Return preserves the newline

- **WHEN** `teh` becomes `the\n` on Return and the person taps the offered `teh`
- **THEN** the text becomes `teh\n`

#### Scenario: Restored word is not corrected again in the session

- **WHEN** the person restores `teh` after a correction and later types `teh` followed by Space again
- **THEN** the text stays `teh ` and the correction is not applied automatically

#### Scenario: Trailing space deleted keeps restore available

- **WHEN** `teh` becomes `the ` on Space and the person presses Delete once to remove only the space
- **THEN** the text is `the` and the `teh` restore choice is still offered

#### Scenario: Trailing punctuation or newline deleted keeps restore available

- **WHEN** `teh` becomes `the.` or `the\n` and the person presses Delete once
- **THEN** the text is `the`, the `teh` restore choice is still offered, and a second Delete edits the word and clears the offer

#### Scenario: Editing clears the restore offer

- **WHEN** after a correction the person edits the corrected word or starts the next word
- **THEN** the old restore choice is no longer offered

### Requirement: Protected fields and literal tokens are never rewritten

Autocorrection SHALL NOT apply in protected fields: secure/password, one-time-code, email, URL, phone or number fields, fields with autocorrection or suggestions off (`autocorrectionType == .no` on iOS, `TYPE_TEXT_FLAG_NO_SUGGESTIONS` on Android), or NepType's Roman input pad. It MUST leave URLs, emails, inline code, paths, hashtags, numbers, emoji, existing Devanagari and mixed-script tokens untouched, including clipped code context.

#### Scenario: Protected field types literally

- **WHEN** the person types `teh` and presses Space in a password, email, URL, or literal field
- **THEN** the text stays `teh ` with no replacement

#### Scenario: Autocorrection-off and suggestions-off fields stay literal

- **WHEN** the person types `teh` and presses Space in English or Nepali + EN mode in a field with iOS `autocorrectionType == .no` or Android `TYPE_TEXT_FLAG_NO_SUGGESTIONS`
- **THEN** the text stays `teh ` and no pending correction is offered

#### Scenario: Links, code, and paths stay untouched

- **WHEN** the person types or edits `https://teh.com`, `me@teh`, `` `teh` ``, `src/teh`, `#teh`, or `३teh` and presses a boundary
- **THEN** no autocorrection changes that token

#### Scenario: Long inline code span is not corrected

- **WHEN** the opening backtick is more than 48 characters before `teh` inside an inline code span and the person presses a boundary, including on sentence-clipped or short-context hosts
- **THEN** no autocorrection changes the text inside the span

#### Scenario: Clipped context with unknown code parity fails closed

- **WHEN** the keyboard opens in a non-empty clipped field or host context where no valid tracked backtick parity exists, and the person presses a boundary after `teh`
- **THEN** no autocorrection is applied and the text stays as typed, whether or not the hidden text contains an unclosed backtick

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

Existing English suggestions SHALL remain available and tappable in both modes, including when no automatic correction applies. Tapping a suggestion MUST still replace the typed word and keep the typed word available to restore.

#### Scenario: Suggestions still offered

- **WHEN** the person types `teh` in English mode
- **THEN** the suggestions include `the` and the typed word `teh`, and tapping `the` replaces the word as before

#### Scenario: Manual suggestion and typed-word taps work with marked text excluded from host context

- **WHEN** on iPhone a host excludes marked text from surrounding context and the person types `goi` then taps `going` or taps the typed-word choice
- **THEN** the offered replacement replaces the marked word correctly and keeps the typed word available to restore

#### Scenario: Completion tap unchanged

- **WHEN** the person types `goi` in English mode and taps `going`
- **THEN** the text becomes `going ` with `goi` available to restore

### Requirement: Offline and no new data

Autocorrection SHALL use the existing bundled English word data and run entirely on the device. It MUST NOT add a new model, word list, download, network request, or send typed text anywhere.

#### Scenario: Correction works offline

- **WHEN** the device has no network connection and the person types `teh` followed by Space
- **THEN** the correction still works using the bundled engine data
