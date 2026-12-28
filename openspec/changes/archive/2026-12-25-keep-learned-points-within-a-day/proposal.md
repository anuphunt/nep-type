## Why

Every counted pick fades all scores of its spelling and rounds them down. One second between two picks therefore costs each word a whole point, although a score takes 90 days to halve. A word picked twice a few seconds apart has 199 points, one stray pick of another word leaves it 149, and it loses first place, which needs 150. The spec asks for both sides of this: it rounds every fade down, and it says that a word picked twice on the same day has 200 points.

## What Changes

- A pick less than 24 hours after the last counted pick of its spelling fades nothing.
- From 24 hours on, scores fade as before.

Not in this change: the points for a pick, the lead a word needs, the half-life, and the stored table.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `learned-word-choices`: when a pick fades the scores of its spelling.

## Impact

- `Spelling::fade` in `engine/src/learning.rs`, which every platform uses. No frontend change, and no change to the C ABI, the JSON operations or the stored text.
