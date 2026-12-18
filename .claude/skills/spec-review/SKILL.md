---
name: spec-review
description: Review an OpenSpec change once for real problems - contradictions, gaps, designs that don't fit the code, and missing tests - and report findings without editing anything. Use when asked to review, critique or check a spec, proposal or design, or whether a change is ready to build. Also sets the review standard for review-loop.
---

# Spec review

Treat the artifacts as claims to check against each other and against the repository that has to implement them. Don't edit anything.

## Read first

- Every artifact of the change: proposal, design, tasks and delta specs.
- The main specs it touches, and any earlier change it depends on.
- The repository's agent guidance and architecture notes.
- The code, tests, data formats and dependency versions the change names.

Run `openspec validate <change> --strict`. Passing only means the files are well formed, not that the design is right.

## Method

Follow each promise along this chain and look for a missing, contradictory or impossible link:

`outcome → requirement → design decision → task → test → existing code`

Then check what applies:

1. **Requirements:** contradictions, vague terms, missing error and edge cases, scenarios that don't prove their requirement, and changed behavior written up as new.
2. **Fit:** the work sits in the right module, uses what already exists, and adds no layers for imagined future needs.
3. **Feasibility:** named files, functions, APIs and versions exist and behave as claimed. Read the code before accepting that something can be reused unchanged.
4. **Data and state:** data loss, undo and recovery, ordering, repeated or interrupted operations, concurrency, migration and compatibility with existing data.
5. **Security and privacy:** permissions, secrets, what gets logged or sent, and any promise the project makes to its users.
6. **Platforms and performance:** every supported platform is covered or ruled out, and speed, memory or size limits are respected.
7. **Tests and release:** each scenario has a test at a sensible level, existing behavior stays covered, and there is a way to roll out and back out.

## What counts as a finding

Report only problems with a concrete way to fail. Leave out praise, style preferences and guesses.

- **P0:** data loss, a security hole, or a broken product for most users.
- **P1:** blocks the work, or is likely to produce wrong behavior.
- **P2:** an ambiguity, missing test or maintenance problem to fix before approval.
- **P3:** minor, but worth fixing.

Keep separate causes separate.

## Output

```markdown
## Spec review: <change>

1. **R1 [P1] Short instruction** - `path/to/file:line`
   What is wrong, the evidence, and how it fails.
   **Fix:** the smallest sufficient correction, with a test if one is needed.

**Validation:** passed, failed or not available
**Not checked:** anything you could not verify
```

If nothing qualifies, reply with `No findings.` and, unless the caller asked for exactly that text, list anything you could not check.
