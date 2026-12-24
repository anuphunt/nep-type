---
name: neptype-analytics
description: Build or refresh the private NepType analytics dashboard from PostHog, GitHub releases and public App Store ratings. Covers installs, setup funnel, keyboard use, return, word choices, website traffic, downloads and ratings. Use when the maintainer asks for NepType analytics, metrics, install or usage numbers, a dashboard refresh, or /neptype-analytics. Needs the maintainer's own PostHog connector.
---

# NepType analytics dashboard

Makes one self-contained page, `.neptype-analytics/dashboard-<date>.html`.

**This repository is public.** Everything a run reads or writes stays in
`.neptype-analytics/` (ignored by Git). Never put metrics, review text, project IDs or
keys in this skill, a commit or a pull request. Publish the page only if the user asks.

`S` below is `.claude/skills/neptype-analytics/scripts/dashboard.py`. Run it from the main
checkout: the ignored data folder does not exist in other worktrees.

## Steps

1. **Start.** `python3 S start` fixes the cutoff time, downloads the public GitHub and App
   Store figures, and prints one PostHog command per query.

2. **Query PostHog.** Load the PostHog connector's `exec` tool and its analytics guidance.
   Confirm the active project has `neptype_ios_app_opened`; if not, ask which project to use.
   Run every printed command (they are independent, so send them together) and save each
   result unchanged to `.neptype-analytics/run/<name>.txt`. If PostHog is not connected, stop
   and say so.

3. **Build.** `python3 S build` checks the saved rows against independently queried totals,
   writes the page and prints a summary. If a check fails, a row was cut off or miscopied:
   fix the file or query again. Never edit a number to make it pass.

4. **Findings.** From the summary, write 3 to 6 short findings to
   `.neptype-analytics/run/findings.json` as
   `{"cutoff": "<cutoff from step 1>", "items": [["Title", "One or two sentences."]]}`, then
   run `build` again. Give the counts behind each rate. Compare full days only.

5. **Check** the page in the browser: each date range, a phone width, no console errors.
   Report the main changes and anything that was not refreshed.

## Reading the numbers

- **iPhone installs** are first app opens, not App Store downloads. Test traffic is excluded.
- **Keyboard activated** means practice was finished or the app reported a day of keyboard
  use. The second needs Full Access and a later app open, so it is a minimum.
- **From 0.1.5** setup skips practice for most people. "Keyboard on" and "Practice" undercount
  there, so do not present a fall between versions as a pure behavior change.
- **Opening the app is not keyboard use.** Next-day return measures only the app.
- **Mac and Windows** counts are installer downloads and can include automatic updates, bots
  and tests. Each run records what was added since the previous run.
- **App Store downloads, written reviews and benchmark accuracy** are carried over from the
  previous dashboard with their own dates. They need sources this skill does not read.
- Events can arrive late, so recent days rise slightly between runs.

Queries are in `assets/queries.sql` and the page in `assets/template.html`. When an app adds
or renames an event, update the query and the page together.
