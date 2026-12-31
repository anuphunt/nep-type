## Context

The bar above the keys is a stack: typing mode chip, suggestions, the arrow for all suggestions, and the gear when the bar is idle. The mode's name, the paste chip, the restore chip and the voice bar (Undo, "Insert dictation", the English hint) are laid over it. The microphone key was built into the bottom row by `buildBottomRow`, with one layout for iPhones with a home button and another for the rest.

## Goals / Non-Goals

**Goals:** no microphone beside Space; one place for it on every iPhone and iPad; a bottom row that never depends on voice typing.

**Non-Goals:** when the key is offered; what a tap does; undo and redo of typed words; Android.

## Decisions

**The right end of the bar.** The strip below the keyboard, where iOS draws its own microphone, is not part of a keyboard extension's view. Alternative: the left end of the bar. Rejected, since the mode chip and the paste chip are there, and Android has the microphone at the right.

**Last in the bar's stack, 44 points wide, always the same view.** The stack then keeps every other item clear of it, and hiding it gives its width back. 44 points is the width of the gear and the arrow beside it.

**The emoji beside three words is left out under 56 points a word.** This is Android's rule and number (`android-voice-typing`). With one or two words the emoji stands in an empty place and stays. The rule applies only while the microphone is shown, so the bar is unchanged for everyone else. It is not only for the narrowest phones. The bar is 13 points narrower than the screen, and the mode chip, the emoji, the arrow and the microphone come off it before the words. In Nepali + EN the chip is about 82 points, so the emoji is left out on iPhones 320, 375, 390 and 393 points wide and stays from about 395 points (402, 430, 440). In All Nepali the chip is about 53 points, so it is left out at 320 and stays at 375. Alternative: a lower number that keeps the emoji on more phones. Rejected, since the words are what the person types and the two apps should have one rule.

**The mode's name is centered with a lower priority and must end before the gear.** It stays in the middle of the bar wherever it fits. Alternative: center it in the space left. Rejected, since it would move on wide phones for no reason. The restore chip already gives way in the same manner and now stops before the microphone.

**In the listening state only the microphone stays in the bar.** The panel covers the whole keyboard. Cancel takes the place of the keys left of Space, or of 123 alone where the row has a globe, and Done takes the rest. The words and the level start below the microphone, or beside it where the screen is wide enough.

**A press on the microphone does what a press on a key does.** It is no longer a key of the grid, so it asks the grid to finish the letters still held, and then calls the grid's press handler for the haptic tap and for ending a moving cursor. The grid says no while Space moves the cursor, and the press then does nothing.

**Close on a page over the keys moves one microphone width to the left.** It was at the right end, where the microphone now is, so a second tap on it would start voice typing. It now stands where the gear is, as on Android, where the arrow that closes a panel is directly left of the microphone. Alternative: ignore the microphone for a short time after a page closes. Rejected, since a timer also ignores taps that are meant.

**The voice bar gives up the space before it when its words need it.** That space is 44 points and mirrors the gear. "Insert dictation" needs part of it at 320 points. Undo is centered on the whole bar and not on the space left.

## Risks / Trade-offs

- [Suggestions are narrower: at 320 points a typed Roman word can be shortened] → The word stays a choice, and its whole text is in the list under the arrow.
- [In Nepali + EN many iPhones, up to 393 points wide, lose the emoji beside three words] → It still shows with one or two words, and it is always on the emoji page. Turning voice typing off in the app brings it back.
- [A mistaken tap on the microphone when reaching for the gear] → They are 44 points each, and a mistaken dictation is ended with Cancel.
- [The simulator cannot show how the place feels under a thumb] → A manual check on a real iPhone is listed.
