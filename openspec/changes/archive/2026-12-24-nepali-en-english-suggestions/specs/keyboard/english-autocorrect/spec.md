## ADDED Requirements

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

## MODIFIED Requirements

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
