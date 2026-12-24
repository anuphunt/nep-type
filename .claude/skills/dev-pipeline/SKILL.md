---
name: dev-pipeline
description: Take a feature or fix from idea to finished change with OpenSpec - write the spec, review it in a loop, implement it, review the code in a loop, then sync and archive. Use when asked to run the dev pipeline, build something end to end with specs, or resume a change through to archive. Not for quick edits that need no spec.
---

# Dev pipeline

```
idea ─► 1 write spec ─► 2 spec review loop ─► 3 implement ─► 4 code review loop ─► 5 sync + archive
                              ▲      │                             ▲      │
                              └ fix ─┘                             └ fix ─┘
```

Run all five stages from one request. Report one line as each stage ends and carry on; do not ask the user to start the next one.

**Input:** a feature description, a requirements file, or the name of an existing OpenSpec change. Optional: the base branch.

**Load each stage's skill.** Every stage below names a skill. Load it with the Skill tool when the stage begins and follow it in full: its setup, agents, ledger, limits and finish. The one-line notes here only say which skill and mode to use, so never run a stage from them alone. In the report, name the skills you loaded.

## What running this authorizes

Invoking the pipeline is the user's explicit request for every stage, so when an OpenSpec skill says to wait for a new request before implementing, syncing or archiving, this is that request.

It does not authorize commits, pushes, pull requests, merges or releases. Do those only if the user asks, under the repository's own rules. Those rules win wherever they are stricter than this skill.

## Before stage 1

1. Read the repository's agent guidance (`CLAUDE.md`, `AGENTS.md`, including nested ones for the areas you will touch) and `openspec/config.yaml`. Note the required tests and checks.
2. Check `git status`. Leave unrelated changes alone and never stash them. If you are on the default branch, create a branch before editing.
3. Run `openspec list --json`. If the request matches an active change, resume it. If a name collides with unrelated work, ask.
4. State the change name, branch, base and expected areas in one line.

**Resuming:** start at the first stage whose result you can't confirm. Checked-off tasks and old reports don't prove that the current files passed a review, so rerun the review when unsure.

## 1. Write the spec

Follow the `openspec-propose` skill to create the change's artifacts. Ground them in the code as it is today.

- Give each test task one behavior and the lowest test level that can prove it.
- Put checks only a person can do in one last group of tasks, marked as manual.

**Done when** every required artifact exists and `openspec validate <change> --strict` passes.

## 2. Spec review loop

Load the `review-loop` skill and run it in full in **spec** mode: a separate reviewer that follows `spec-review`, a separate implementer, a ledger, and its five-round cap.

**Done when** the reviewer returns `No findings.` and strict validation passes.

## 3. Implement

Follow the `openspec-apply-change` skill for the same change. Leave manual tasks unchecked.

If the work shows that a requirement or design decision is wrong, update the artifacts, run stage 2 again on what changed, then continue. Don't quietly narrow the spec to fit the code.

**Done when** every non-manual task is complete and the repository's checks for the touched areas pass.

## 4. Code review loop

Load the `review-loop` skill and run it in full in **code** mode against the base branch, as in stage 2.

**Done when** the reviewer returns `No findings.` and the repository's required checks pass on the final code. If a failure looks like it was there before, prove it by running the same check on the base in a separate worktree.

## 5. Sync and archive

Enter this stage only with stages 2 and 4 done. Follow the `openspec-archive-change` skill, which syncs the specs first. Answer its routine prompts like this:

| Prompt | Answer |
| --- | --- |
| Specs need syncing | Sync now |
| Specs already synced | Archive now |
| Only manual tasks are incomplete | Proceed, and list them in the report |
| Any other task or artifact is incomplete | Stop and go back to the stage that owns it |
| Sync is blocked or fails | Stop and report; never archive without syncing |

Then run `openspec validate --specs --strict`.

## When to stop

Fix ordinary technical problems and keep going. Stop only for:

- a product decision the code, docs and spec can't answer;
- a review loop that hit its cap or a dispute;
- something the user must authorize or provide;
- a required check that can't run here.

Say which stage stopped, why, and what is needed to resume.

## Report

- the change and what it now does;
- rounds, fixes and declines for each review loop;
- checks run and their real results, including any not run;
- where the change was archived and which specs changed;
- what is left for the user: manual checks, and committing or opening a pull request.

Call the pipeline complete only if all five stages finished.
