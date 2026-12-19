# Review, Report and Session Manifest

The review process itself posts nothing to GitHub. Only `auto.md` may post, and only after the report is written.

## Review Process

1. **Verify the local HEAD matches the PR's head commit.**
   Run `verify-sha` (see Scripts in `SKILL.md`) with `<pr_url>`. Once it passes, note the output of
   `git rev-parse HEAD` right away: it is the `reviewed_sha` of the session manifest, and the user may switch or pull
   branches before the manifest is written.

2. **Read the spec.** Open `<spec_file>` with the `Read` tool. Extract the intended behavior,
   acceptance criteria, and any explicitly called-out focus areas. Keep these in mind throughout.

3. **Fetch PR data.** Run `fetch-pr-data` (see Scripts in `SKILL.md`) with `<pr_url>`. From the file it
   reports, parse `PR_TITLE`, `BASE_BRANCH`, `BASE_SHA`, and `PR_MESSAGE` (the content inside
   `<pr_message>…</pr_message>`).

4. **Collect full diff of all changed files**: run `git diff <BASE_SHA>...HEAD` with the `BASE_SHA` from Step 3.
   `BASE_SHA` is the base branch's current tip on GitHub, so the diff matches GitHub's PR diff
   whatever the state of the local `origin/<base>` tracking ref.

5. **Explore local context** using `Read`/`Grep` and `Bash` — including `git log` and `git blame`
   for history and authorship context — to understand how the changed code fits into the
   surrounding codebase. Check tests, related modules, and any configuration touched by the PR.

6. **Evaluate against the spec:**
   - Does the implementation match the spec's intent and acceptance criteria?
   - Are the focus areas called out in the spec adequately addressed?
   - Are there bugs, missing edge cases, or security concerns?
   - Is code quality acceptable: naming, structure, error handling, test coverage?
   - If anything is unclear due to unfamiliar technology, use web search before concluding.

## Output Format

Write the following Markdown structure to `<report_file>` (create or overwrite):

```markdown
---
description: >
  Front matter tracks which findings have been posted to GitHub as change requests,
  which have been dismissed, and remaining concerns if any.
  changes_requested is a flow sequence of finding labels posted to GitHub that are still open.
  findings_dismissed is a flow sequence of finding labels the reviewer chose not to post.
  notes is for optional notes about remaining concerns.
pr_url: <actual URL of the PR>
changes_requested: []
findings_dismissed: []
notes:
---
# PR Review: <PR title>

**PR:** <pr_url>
**Spec:** <spec_file>
**Reviewed:** <YYYY-MM-DD>

## Summary

<2–4 sentence overall assessment of the PR.>

## Spec Compliance

<For each requirement or focus area in the spec, state: Met / Partially Met / Not Met.
Use a table or bullet list.>

## Findings

Label every individual finding with a short identifier: `[C1]`, `[C2]`, … for Critical;
`[M1]`, `[M2]`, … for Major; `[m1]`, `[m2]`, … for Minor. Use the label as the finding's
bold heading so it can be referenced unambiguously in the front matter.
**Labels are globally unique per PR across all review sessions** — never reuse a label that
appears anywhere in the report file.

### Critical
<!-- Issues that must be resolved before merge -->
<!-- e.g. **[C1] Missing input validation** — … -->

### Major
<!-- Significant concerns that should be addressed -->
<!-- e.g. **[M1] N+1 query in loop** — … -->

### Minor
<!-- Small improvements, nits, suggestions -->
<!-- e.g. **[m1] Inconsistent naming** — … -->

## Positive Observations

<What the PR does well.>

## Recommendation

**<Approve | Request Changes | Needs Discussion>** — <one sentence rationale>.
```

Fill `pr_url` with the actual PR URL and leave `notes` empty. The two lists depend on the subcommand:

- `start`: write them in their **initial state** as shown above, `changes_requested: []` and
  `findings_dismissed: []`. Triage fills them in.
- `auto`: fill them in from the classification in `auto.md`, Step 3.

## Session Manifest Generation

For `start`, do this after completing the triage (`triage.md`). For `auto`, do it together with writing the report,
before anything is posted.

Compute `next_labels` from the findings you just wrote —
you already know every label assigned. Take the highest-numbered label per severity tier
(e.g. if `[C2]` and `[M1]` appear, C→3, M→2). Use 1 for any tier with no findings.

`reviewed_sha` is the commit that passed the SHA check at the start of the review. `followup` uses it to see what changed
since.

Write a session manifest file to `<session_file>` (create parent directories with `mkdir -p` if needed):

```
---
load:
  - <spec_file — path relative to CWD>
  - <report_file — path relative to CWD>
reviewed_sha: <full SHA of the reviewed commit>
next_labels:
  C: <computed next Critical number>
  M: <computed next Major number>
  m: <computed next minor number>
---

# Session Notes

<!--
  `load:` paths are relative to CWD, not to this file.
  The last entry in `load:` is always the report file. All entries before it are spec or
  spec-like files. The user may manually add more spec-like files between sessions, but
  the last entry is always the report file.
  Record prior session conclusions, open questions, and constraints here.
  Write it as a future-you artifact.
-->
```

Then print: `Session manifest written: <session_file>`
