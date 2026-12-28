## Context

`core::full_stop` returns a mark (`।` or `.`) and whether it replaces a typed space. Frontends write the mark and later swap it, many assuming it is one UTF-16 unit. `Session::candidates` and `render_with_spellings` turn a full stop into `।` in place, one character for one. "Nepali digits" is the existing example of a typing setting: each frontend saves it and passes it to the engine.

## Goals / Non-Goals

**Goals:** a per-person choice, off by default; one rule in the engine; frontends treat the mark as a string of any length.

**Non-Goals:** reformatting existing text; a setting in the iPhone and Android apps' own typing boxes; syncing the choice between devices.

## Decisions

**Off is today's behavior, by construction.** Every engine entry point takes the setting as false when it is not given. Existing tests and expected outputs stay as they are and prove this, except the one assertion of the ABI version number.

**Name and place.** The control is called "Space before ।". It sits next to "Nepali digits (१२३)" and, unlike it, applies in both Nepali modes, so it is never dimmed on desktop or phones.

| Platform | Saved as | Control |
| --- | --- | --- |
| iPhone | `neptype.keyboard.purnabiramSpace` in the keyboard's defaults | Keyboard settings switch |
| Android | `neptype.keyboard.purnabiramSpace` in the keyboard's preferences | Keyboard settings switch |
| Mac | `PurnabiramSpace` in `app.neptype.shared` | Input menu; pad settings, Typing menu and menu bar menu |
| Windows | DWORD `PurnabiramSpace` next to `NepaliDigits` | Tray menu and pad menu |
| Linux | `purnabiramSpace` in `settings.json` | IBus property and pad switch |
| Website | `neptype-purnabiram-space-v1` in local storage | Pad switch |

An absent or unreadable value is off. On Mac, Windows and Linux the keyboard and the pad share the value, and each picks up a change made in the other at the moments it already does for Nepali digits. Linux keeps the engine's answer for the next full stop, so there a change also drops that answer and any reply on its way, and asks again for the same text. Windows changes it from the tray, in another process, so its keyboard also reads the saved value whenever a full stop is typed, after a finished word and after a pick.

**No-break space, not an ordinary space.** With an ordinary space, `।` can wrap alone onto the next line. U+00A0 prevents that and looks the same. The full stop rule already accepts U+00A0. Cost: searching for `घर ।` with an ordinary space may miss it in some apps.

**The mark carries its space.** With the setting on, `full_stop`'s mark and choices are `"\u{a0}।"` and `"."`. `replaces_space` keeps its meaning: remove the typed space first. Frontends write what they are given. Alternative: a separate flag for the space; rejected because every frontend would have to apply the rule.

**Choices describe the text as it is.** With the setting on, `full_stop_choices(before)` returns the mark actually written first: `"\u{a0}।"`, `" ।"` or `"।"`, then `"."`. For a written `.`, the other is `"\u{a0}।"`. Frontends replace exactly the first string, after checking the text before the caret ends with it. With the setting off it answers as today, so `घर ।` offers no marks.

**Shown without the space.** Frontends trim the leading space for the label of the two mark choices only. A word suggestion such as `घर ।` is shown whole.

**Rendering inserts the space.** In `render_with_spellings`, a converted stop with no whitespace before it emits U+00A0 and `।`. If exactly one ordinary or no-break space precedes it, that space becomes U+00A0. With more whitespace, or at the start of a line, only the mark changes. Word output ranges are computed from the growing output, so they stay right. A literal `।` in the source is not touched; typed after a pick it still takes the added space's place, as the composer does today. Like Nepali digits this is a view setting of `Composer`: undo leaves it alone, and flipping it re-renders the pad's full stops.

**How the setting reaches the engine.**
- JSON: a top-level `purnabiramSpace` boolean on `session`, `fullStop`, `fullStopChoices`, `purnabiram`, `render`, `pad` and `composer`, plus a `purnabiramSpace` composer action with `on`. For `session` it comes with every call, like `learned`, and is not part of the stored state.
- C ABI 5: `neptype_engine_set_purnabiram_space(engine, on)`, which `neptype_engine_candidates` and `neptype_engine_document` follow, and `neptype_engine_full_stop_for` and `neptype_engine_continued_candidates_for`, which take the engine so they can follow it too. The two old functions have no engine argument and keep today's answers.
- Conformance tool: `purnabiramSpace` on any session request; absent is off.
- Voice: flag bit 3, `NEPTYPE_VOICE_PURNABIRAM_SPACE`. The composer's `voice` action uses the composer's own setting instead of the bit, as it does for digits.

**The iPhone `।` keys ask the engine.** The Traditional layout types `।` directly. A new operation `purnabiram` takes the text before the caret and returns the same shape as `fullStop`, or null when `।` goes in as it does today: setting off, English mode, nothing before the caret on its line, two spaces, or after `।` or `॥`. Double Space on both phones uses it too, asked with one of the two spaces. Android has no key that types `।` directly; its `।` key types a full stop.

**Sentence end checks** in frontends compare the mark's last character instead of the whole string.

**Linux candidate safety.** `safe_candidate` rejects every space so a suggestion stays one token. It will accept a single U+00A0 only when it is directly before a `।`. `valid_stop` accepts the new pairs only when the setting is on.

**Learning.** `word_parts` drops the no-break space together with the purnabiram, so a pick is stored the same with the setting on or off.

## Risks / Trade-offs

- [Deleting `।` leaves the no-break space] → typing `.` again replaces it; typing Space would leave two spaces.
- [An app turns U+00A0 into an ordinary space] → the choices accept both.
- [A frontend still removes one character and leaves a stray space] → each platform gets a swap test with the setting on.
- [Two open voice pull requests touch the ABI header] → the additions are independent; whichever merges second rebases.

## Migration Plan

Ships with each platform's next release. No one's output changes until they turn the setting on. Rollback is reverting the change; a saved value is then ignored.
