# Tasks

## 1. Return key

- [x] 1.1 In `returnKey`, write the word first, then send the line break and each later key in its own main-queue turn through `returnQueue`, as design.md describes; verify the host checks `return_inserts_top_suggestion`, `return_never_writes_completion` and `return_waits_for_last_letter` pass after waiting one turn
- [x] 1.2 Record the main run-loop pass of every editor write in the host test, and check `ghar` Return, `ghar` Return Return and `ghar` Return `m`: each `"\n"` is its own insertion and no other write shares its pass; verify the checks fail on the old code
- [x] 1.3 Add a host check that Return in English mode writes the line break at once; verify it passes
- [x] 1.4 Add host checks for keys pressed right after Return (`ghar`, Return, `ma`, Return, `na`, Space), for Return, Return, Delete, for a key pressed while the list is draining, and for a waiting letter that changes a finished word (`ghar`, Return, Delete, `m`, `a`, Space) with another key pressed during that change; also type a letter against a finished word and press Return and `x` while that word is being replaced, and check that no other write shares the pass of `"\n"`; verify the text matches slow typing
- [x] 1.5 Add host checks with a held Return and a held letter: all are dropped when the field becomes protected and when another field takes over, and the letter is dropped when the field changes just after the line break; verify they pass and that typing works in the new field

## 2. Whole keyboard

- [x] 2.1 Run `platforms/ios/Tests/SimulatorHost/run.sh` on a simulator and verify every check passes
- [x] 2.2 Install the built keyboard in a simulator and verify in Safari that Return after a Nepali word runs a search, and adds a line break after the word in a text box

## 3. Manual checks on a real iPhone

- [ ] 3.1 Manual: in Safari on google.com, type a Nepali word and press Return; verify the search runs
- [ ] 3.2 Manual: in Notes and Messages, type quickly across several Returns; verify the lines and words are in order
