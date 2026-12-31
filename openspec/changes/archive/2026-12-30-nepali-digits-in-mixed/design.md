## Context

The engine takes "write ०–९" as a request value (`nepaliDigits`, `enabled`, `localizeDigit`, voice flag bit 2) and then ignores it unless the mode is All Nepali (mode 2). Each frontend adds its own All Nepali check, dims its switch elsewhere and keeps one saved value:

| Frontend | Saved as |
| --- | --- |
| Website | `localStorage` `neptype-nepali-digits-v1` (`on` / `off`) |
| Mac input method and pad | `NepaliDigits` in the `app.neptype.shared` preferences domain, with one older key per app |
| Windows keyboard and pad | `NepaliDigits` DWORD in `HKCU\Software\NepType\Keyboard` |
| Linux keyboard and pad | `nepaliDigits` in `neptype/settings.json` |

iPhone and Android call the same engine. Both decide the effective value for the mode before they ask it (`KeyboardViewController.nepaliDigits(_:)`, `TypingMode.nepaliDigits`), including for voice.

## Goals / Non-Goals

**Goals:** one engine rule for both Nepali modes; a separate saved choice per mode; no change for anyone who does not touch the switch.

**Non-Goals:** phones; a new switch or setting name; changing which numbers count as numbers; offering the Nepali number as a suggestion while the switch is off.

## Decisions

**The engine honors the value in both Nepali modes.** The three `mode == 2` checks in `core.rs` (rendered text, `digit_keys`, `append_key`) and the one in `voice.rs` become "not English". `nepali_digits_default` stays true only for All Nepali. Alternative: rewrite digits in each frontend. Rejected, since language logic belongs in the engine.

**Phones are protected by their own checks, which already exist.** iOS returns 0–9 before asking the engine unless `nepaliDigits(language)` is true, and Android does the same with `nepaliDigits(mode)`. Nothing there changes. Alternative: a new engine option for the phones. Rejected as a second rule for the same thing.

**The old saved value stays the All Nepali one, and Nepali + EN gets a new key beside it.** `neptype-nepali-digits-mixed-v1` on the website, `NepaliDigitsMixed` on Mac and Windows, `nepaliDigitsMixed` on Linux. No migration is needed, an older version still reads its own key, and an earlier "on" cannot turn on Nepali digits in Nepali + EN. The older per-app Mac keys are read for All Nepali only. Alternative: one value for both modes. Rejected, since turning it off in All Nepali and on in Nepali + EN could not both hold.

**Every load and save takes the mode.** A frontend that caches the choice (the website, the Mac pad, the Linux keyboard and pad) keeps both values and works out the shown one from the current mode, also after undo changes the mode. The Linux keyboard hands its open composition the new mode's choice when the mode changes.

**The website asks the engine again when undo or redo lands in a mode with another choice.** A mode change is an undo step, and the request carries the choice of the mode before the undo, so the reply can hold the wrong digits. When the restored mode's choice differs from the one sent, the website sends a plain compose with the restored text and mode, and shows only that result. That adds no undo step and keeps redo. The Mac pad already passes the choice again on every refresh; the Windows and Linux pads have no undo that restores the mode.

**Windows checks the text before the caret in both Nepali modes.** `literal_number` returns early outside All Nepali today. It must run in Nepali + EN too, or `19` typed right after `covid` would become `१९`.

**The Windows tray shows the mode's default without loading the engine on the UI thread.** The background lookup stays for All Nepali; Nepali + EN is off until chosen, which is also what the menu shows while the answer is unknown.

**Dictation follows the switch.** Mac and Windows already pass "the effective value for this mode" as a flag. Keeping 0–9 for speech while typing gives ०–९ would make one switch mean two things. Voice practice always runs in Nepali + EN, so it uses the Nepali + EN choice whatever mode is selected. Mac already asks for that mode's choice; the Windows practice window passes a fixed "off" and must read it. `voice-practice` already requires the same engine call as dictation and Nepali + EN, so it does not change.

## Risks / Trade-offs

- [English text in Nepali + EN gets ०–९ too: `iPhone 15` becomes `iPhone १५`] → The switch is off by default, and the person turned it on for numbers. The keyboards keep the typed digits as a choice.
- [Someone turns it on in Nepali + EN and is surprised it is not on in All Nepali, or the reverse] → The switch always shows the current mode's state.
- [A phone path that relied on the engine check] → Both phone call sites were read; their existing tests for Nepali + EN stay unchanged and must pass.
