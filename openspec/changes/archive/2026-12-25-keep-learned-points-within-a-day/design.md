## Context

`Spelling::fade` multiplies each score by `0.5^(elapsed / 90 days)`, rounds down, and stores the time of the pick. Scores are whole numbers in a stored table that released apps read.

## Goals / Non-Goals

**Goals:** picks made close together keep their full weight; every existing fading result from one day on stays the same; the stored table keeps its form and meaning.

**Non-Goals:** exact fading over less than a day.

## Decisions

### Less than 24 hours fades nothing
A full day takes at most 4 of 400 points, so skipping a shorter time drops at most 4 points per pick. The same pick adds 100 points and takes 50 from every other word, so the skipped points cannot build up to matter: without picks nothing is skipped, and with them the picks decide the scores. 24 hours is also the interval after which a use counts, so a counted use always fades as before.

### The stored time stays the time of the last counted pick
Alternative: leave the stored time alone when nothing fades, so that skipped time adds up. That time also decides which spelling a full table drops and when a use counts again, so both would work from a time up to a day old. A second stored time would avoid that, for a gain of at most 4 points per pick.

### Rounding stays down
Rounding to the nearest point would give a pick 91 days old 50 points, and two picks that far apart would then come first. Finer scores do not help alone: 149.99 is still below 150, and released apps drop scores that are not whole numbers.

## Risks / Trade-offs

- [A stray pick more than a day after two picks still takes the first place back] → as before; a word picked three times stays first after a stray pick for about 52 days.
- [Points already lost in a stored table are not given back] → the next pick adds 100.
