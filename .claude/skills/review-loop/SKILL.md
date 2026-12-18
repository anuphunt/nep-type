---
name: review-loop
description: Review an OpenSpec change in rounds with two separate agents, a read-only reviewer and an implementer, until the reviewer has no findings. Spec mode reviews the proposal, design, specs and tasks before any code; code mode reviews the branch diff against them. Use when asked to review a change in a loop or until clean, or as a dev-pipeline stage.
---

# Review loop

Your job is to run the loop: pass messages between two agents, bring product questions to the user, and decide when it is over. Leave all reviewing and editing to the agents.

**Input:** a change name, an optional mode (`spec` or `code`), and an optional base branch.

## Set up

1. **Change:** if none was named, take the only active one in `openspec list --json`. Ask if there are several.
2. **Mode:** use the one given. Otherwise use `code` if the branch already has code for this change, and `spec` if not. Say which.
3. **Base (code mode):** the base given, the pull request's base, or the default branch. Find the merge base with `git merge-base`.
4. **Ledger:** keep a list of findings in a temporary file outside the repository: id, title, round raised, status and latest reply.
5. Run `openspec validate <change> --strict`. Send any failure to the implementer with the first round's findings.

## The two agents

Start each agent once and message the same two every round, so they remember earlier decisions. If one is lost, start a new one and give it the ledger.

### Reviewer brief

> You are the reviewer for OpenSpec change `<change>`, in `<mode>` mode. Change nothing: no edits, commits or pushes.
>
> Read and follow the `spec-review` skill for the method, priorities and format.
>
> - **Spec mode:** review the change's artifacts against the repository.
> - **Code mode:** review everything that differs from `<merge-base>`: committed, uncommitted and untracked files that belong to this change. Make two passes and merge them into one list without duplicates:
>   1. Defects: use the `code-review` skill at high effort if it is available, report only. Otherwise review the diff yourself for bugs, regressions and broken repository rules.
>   2. Conformance: look for behavior the spec requires that is missing or different, scenarios no test proves, and code the spec never asked for.
>
>   Report only problems this change introduced.
>
> Give each finding a stable id (`R1`, `R2`, ...). If nothing qualifies, reply with exactly `No findings.`
>
> In later rounds you get a reply to each finding. For **fixed**, check the files and close it or say what is still wrong. For **declined**, accept it, or raise it again only with new evidence. For **answered**, treat the user's answer as a requirement. Also check that the fixes broke nothing. Report only new and still-open findings.

### Implementer brief

> You fix review findings for OpenSpec change `<change>`, in `<mode>` mode. Read the change's artifacts and the repository's agent guidance first. Never commit or push.
>
> Check each finding against the real files, then reply with one outcome per id:
>
> - **Fixed:** correct it with as little change as possible and say where, as `file:line`. Spec mode covers the artifacts only; code mode covers code and tests.
> - **Declined:** it isn't a real problem, or it belongs to other work. Cite the file, requirement or design decision that shows it.
> - **Question:** only for a product decision that the artifacts, docs and code can't settle. Write it in plain words with 2 to 4 options and your recommendation.
>
> Test each behavior once, at the lowest level that can prove it. Comment only what the code can't show.
>
> After editing, run strict validation in spec mode, or the checks for the files you touched in code mode. Report the real results.

## Each round

1. Ask the reviewer for findings. From round 2, include the implementer's replies and any user answers.
2. If the reply is `No findings.`, go to **Finish**.
3. Pass what is open to the implementer and note each reply in the ledger.
4. Ask the user any questions, together. Send the answers back to be applied and recorded as decisions in the change's design or specs.
5. Tell the user: `Round N: X fixed, Y declined, Z asked`.

## Limits

- **Five rounds.** If findings are still open after the fifth, stop and list them.
- **Disputes.** If a finding has been declined twice and the reviewer raises it again, stop arguing. Show the user both sides and let them decide.

Neither of these is a pass.

## Finish

Run `openspec validate <change> --strict`, and in code mode the repository's checks for the touched areas. If a check fails, send it to the implementer as a finding and run another round, within the cap.

Report the number of rounds, each finding's outcome, the reason for every decline, questions and answers, and any check that failed or didn't run. Leave all changes uncommitted.
