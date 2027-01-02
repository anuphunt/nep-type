# Design

## Context

Line-level facts below are from `main` at 52c921ad.

- `KeyGridView` opens `DirectAlternatePopup` after 0.4 s for any key with `directAlternates`, and reports the choice through `onDirectAlternate`. Traditional letters and the digit keys use it. The first value is under the finger, and the popup opens to the left when it would not fit on the right.
- `updateKeyboard` refreshes the digit keys through `offerHeldDigit`, which sets the choice, corner digit, hint and VoiceOver action together. It handles one choice per key.
- `showsNumberRow` is computed live from the setting, orientation and width. What is drawn is `shownNumberRow`, which changes only in `updateKeyboard`. Turning the phone runs `viewDidLayoutSubviews`, which changes the height but refreshes the keys only if the globe key changed, so the drawn row can be out of date until the next key press.
- Swiping and holds have never met on one key: swiping is off in Traditional, and digit keys have no `letter`. For a letter that can swipe, `moved` returns before it reaches the open popup, and the hold timer keeps running after a swipe has started.
- Android (`HeldKeys.letter`, `KeyboardView.waitForMenu` and `openMenu`) already has the behavior wanted here.

This spec assumes the behavior agreed on 2027-01-01, which `main` does not have yet: the row is off by default, digits follow the mode only, and a tapped digit does not end a Roman word. No code starts before that follow-up has merged.

## Goals / Non-Goals

**Goals:** the same digits as Android under the same conditions, using the popup iPhone already has.

**Non-Goals:** accents, a setting, a new popup design, engine changes.

## Decisions

### The digit under the finger is the one a digit key types now

`activeDigitKeys()` gives the digits. In All Nepali it gives 0–9 in the middle of a Roman word and ०–९ elsewhere, so holding `e` after `mp` has `3` under the finger and types `mp3`. This is what Android does. A fixed ०–९ would break such words.

### Two ways to write, chosen by what a digit key would type

- The chosen digit is what the digit key types now: send it as that digit key, `type(_:digitIndex:)`. It joins the word, so `covid` and then held `q` and `o` is `covid19`.
- It is the other script: `type(_:asWritten:)`, which writes the word's current choice first. `ghar` and then `२` is `घर२`. Existing digit keys do this.

Letters still being converted are finished before this comparison, because they can change which digits `activeDigitKeys()` gives. The digit written is always the one that was shown.

### Same popup, same side as today

The values are `[digit, other script]`, or `[digit]` in English and literal fields. The popup keeps the first value under the finger at both edges. It opens right for most keys and left for `p`. Android opens left from `y`; copying that would need a new popup option for no gain in what can be typed.

### The first digit stays chosen until the finger slides

`DirectAlternatePopup.move` picks a cell from the finger's place alone. The first cell is only about as wide as the key, and a letter also takes touches beside it: in the gap between keys, from the letter model, in the one-handed slack beside `p`, and after a drift too short to be a swipe. There, a one-point jitter would pick the other script.

A drift can even end outside the popup's range, where a jitter would clear the choice.

The popup therefore remembers where the finger was when it opened. Until the finger has moved 8 points from there in any direction, the first choice stays. After that, being outside the popup's range clears the choice, straight up or down included, and switching to another choice needs 8 points sideways. Otherwise the finger's place decides, as today. This is in the shared popup, so Traditional and the digit keys get it too; a deliberate slide to the next cell is longer than 8 points.

### Turning the phone refreshes the keys

When `showsNumberRow` differs from `shownNumberRow` after layout, `viewDidLayoutSubviews` calls `updateKeyboard()`. The row, corner digits and holds then change together. If the follow-up to `phone-number-row` already does this, nothing is added here.

### Swipe and hold exclude each other

- A swipe that starts stops the hold timer.
- When the popup opens, the swipe being traced is dropped, so moving picks a choice and lifting writes it.

Until either happens both are possible, as on Android. A finger that rests 0.4 s on `w` before swiping gets the popup. Waiting longer before opening would make every hold slower, and Android uses the same order.

### Corner digit

The ten letters show the digit a lift types, using the existing `cornerHint`. Without it nothing on screen tells people the hold exists. It follows `activeDigitKeys()`, so in All Nepali it changes to 0–9 during a Roman word, as the digit keys do. It is set and cleared together with the choices, so it goes when the number row shows.

Alternative: no corner digit, as Traditional on iPhone today. Rejected because a hidden hold does not replace the number row for most people.

### VoiceOver

Each offered digit becomes a custom action named by that digit, and the hint names them. A double tap still types the letter.

### No setting

Turning on the number row removes the holds. A separate switch would be a second way to say the same thing.

## Risks / Trade-offs

- [A slow press types a digit instead of the letter] → same delay as the other held keys; the preview changes to the digit before the finger lifts; Delete removes it; the number row turns the holds off.
- [A rest at the start of a swipe opens the digits] → only on `q` to `p` and only after 0.4 s without passing the swipe distance; checks cover both orders.
- [Corner digits crowd wide letters such as `W` on narrow keys] → screenshots at 320 points and in one-handed mode, with capital and lowercase keys.
- [`main` and #495 change the same code before this is built] → re-read the code and update this design before implementing.

## Migration Plan

Nothing is stored. Rollback is reverting the change.
