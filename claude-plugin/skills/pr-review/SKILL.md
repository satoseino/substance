---
name: pr-review
description: "Review a GitHub pull request and manage follow-up reviews. Subcommands: `start <pr_url> <spec_file> <report_file> <session_file> [focus_prompt]` runs the initial review; `followup <session_file> [focus_prompt]` validates and follows up on a previous review session."
disable-model-invocation: true
argument-hint: "start <pr_url> <spec_file> <report_file> <session_file> [focus_prompt] | followup <session_file> [focus_prompt]"
arguments: [subcommand]
allowed-tools: Bash Read Write Edit Grep Skill
---

Values received for this invocation (an empty value means the argument was not given):

- subcommand: $subcommand
- all arguments: $ARGUMENTS

`all arguments` is the full argument string as typed. Split it with shell-style quoting (a quoted multi-word value is
one argument). The first argument is `subcommand`; the rest are positional, in the order the subcommand's Arguments
table below lists.

## Web Search

If you are uncertain about a library, API, or technology referenced in the PR, look it up with
whatever web search or web fetch tool is available in this session, such as the built-in
`WebSearch`/`WebFetch` or one provided by an MCP server. If the user's instructions (e.g. their
CLAUDE.md) name a preferred search tool, use that one. If no web tool is available, continue the
review without it and say in the report which points could not be verified. Use the results to
inform your review rather than guessing at behavior.

---

## Shared Procedure: Verify SHA

Used by both `start` (Review Process step 1) and `followup` (Step 2 — Verify SHA and fetch PR base) to confirm the local HEAD
matches the PR's current head commit before any review work begins. Works the same whether the
PR's head branch lives in this repo or in a fork, and whatever the local checkout looks like
(named branch, `pr/N` branch, or detached HEAD).

Run via `Bash`, substituting `$pr_url` with the PR URL:

```
${CLAUDE_SKILL_DIR}/scripts/verify-sha "$pr_url"
```

Continue only if its stdout is exactly `VERIFY-SHA: PASS`. On anything else — a
`VERIFY-SHA: FAIL …` line, an `ERROR: …` message, or empty stdout — stop immediately and relay
the output verbatim to the user; if stdout is empty, include any stderr. The output already
reports the details needed to act on.

---

## Subcommand: `start`

When `subcommand` is `start`:

### Arguments

| Variable | Description |
|----------|-------------|
| `$pr_url` | Full URL to the GitHub pull request, e.g. `https://github.com/owner/repo/pull/123` |
| `$spec_file` | Path relative to CWD of the spec file describing what the PR should implement and what areas to focus on |
| `$report_file` | Path relative to CWD of the Markdown report file to write |
| `$session_file` | Path relative to CWD of the session manifest file to generate after the review |
| `$focus_prompt` | *(Optional)* Additional instructions for this review. Apply them throughout. Where they conflict with this skill's default review guidelines, follow them instead. They never override the argument checks or the SHA verification, and never authorize posting to GitHub. |

**The first four arguments are required.** If any are missing, stop and tell the user exactly
which are absent before doing anything else. `$focus_prompt` is optional; if absent, proceed
with standard review behavior. If present and it asks you to look at a specific PR comment by
URL, invoke the `sei:fetch-single-comment` skill (Skill tool, `skill: "sei:fetch-single-comment"`) with that URL to obtain its content.

### Review Process

1. **Verify the local HEAD matches the PR's head commit.**
   Follow the Shared Procedure: Verify SHA above with `$pr_url`.

2. **Read the spec.** Open `$spec_file` with the `Read` tool. Extract the intended behavior,
   acceptance criteria, and any explicitly called-out focus areas. Keep these in mind throughout.

3. **Fetch PR data** with the bundled script (not a GitHub MCP tool). Run via `Bash`:

   ```
   result=$(${CLAUDE_SKILL_DIR}/scripts/fetch-pr-data "$pr_url")
   ```

   If `$result` starts with `ERROR:`, stop immediately and relay the error reported by the
   script to the user verbatim. Otherwise, `$result` is the absolute path to a file — `Read`
   it and parse `PR_TITLE`, `BASE_BRANCH`, `BASE_SHA`, and `PR_MESSAGE` (the content inside
   `<pr_message>…</pr_message>`) from its content.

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

7. **Do not post any comments to GitHub.** All output goes to `$report_file` only.

### Output Format

Write the following Markdown structure to `$report_file` (create or overwrite):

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

**PR:** $pr_url
**Spec:** $spec_file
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

Write the front matter in its **initial state** as shown above: `pr_url` filled with the actual
PR URL, `changes_requested: []`, `findings_dismissed: []`, and `notes` left empty.

### Post-Report Triage

Immediately after writing the report, walk through every finding with the user one at a time,
in order Critical → Major → Minor.

For each finding, the triage is **strictly binary** — the user must either accept or dismiss it,
no skip option:

1. Present its label and a brief summary.
2. Ask the user: accept (post as a change request) or dismiss?
3. Act on the answer:
   - **Accept:** The user will manually post a PR review comment whose **complete first paragraph**
     reads exactly `This is change request [Xn].` — where `[Xn]` is the finding label. This is
     how Claude links reviewer comments to findings in future `followup` sessions. Add the label
     to the `changes_requested` flow sequence in the report's front matter and save the file
     (e.g. `changes_requested: [C1, M2]`).
   - **Dismiss:** Add the label to the `findings_dismissed` flow sequence in the report's front
     matter and save the file. Rewrite the dismissed finding's body to remove any suggested
     remediation or fix options, keeping only the description of the problem itself. The trimmed
     finding summary **remains in the report body** so that future `followup` sessions can use
     the label and summary to know NOT to re-surface it.
4. Move to the next finding without re-litigating decided ones.

### Session Manifest Generation

After completing Post-Report Triage, compute `next_labels` from the findings you just wrote —
you already know every label assigned. Take the highest-numbered label per severity tier
(e.g. if `[C2]` and `[M1]` appear, C→3, M→2). Use 1 for any tier with no findings.

Write a session manifest file to `$session_file` (create parent directories with `mkdir -p` if needed):

```
---
load:
  - <$spec_file — path relative to CWD>
  - <$report_file — path relative to CWD>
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

Then print: `Session manifest written: $session_file`

Do not set `notes` in the report's front matter unless the user explicitly asks.

---

## Subcommand: `followup`

When `subcommand` is `followup`:

### Arguments

| Variable | Description |
|----------|-------------|
| `$session_file` | Path relative to CWD of the session manifest file generated by a previous `/sei:pr-review start` run |
| `$focus_prompt` | *(Optional)* Additional instructions for this follow-up. Apply them throughout. Where they conflict with this skill's default review guidelines, follow them instead. They never override the argument checks or the SHA verification, and never authorize posting to GitHub. |

**`$session_file` is required.** Before doing anything else:
- If the argument is absent, stop and tell the user it is missing.
- If the argument is provided but no file exists at that path, stop and tell the user the file was not found.
Do not proceed past this check in either case.

If `$focus_prompt` asks you to look at a specific PR comment by URL, invoke the
`sei:fetch-single-comment` skill (Skill tool, `skill: "sei:fetch-single-comment"`) with that URL to obtain its content.

### Step 1 — Load Session Context

1. Read the session manifest at `$session_file`. Parse its YAML front matter to extract:
   - `load:` — list of file paths relative to CWD

   Manifests written by earlier versions of this skill may also have a `base_branch:` key; ignore
   it. The base is fetched fresh in Step 2.
2. Read every file listed under `load:`, in order.
   - If any file is missing, **stop immediately** and report which path was not found.
3. Read the markdown body of the session manifest to absorb any prior session notes.
4. The **last entry** in the `load:` list is the **report file** — the single report file used
   throughout all sessions for this PR. All other entries before it are spec or spec-like files.
   Note its `pr_url` front-matter field — needed in Step 2 to verify the SHA and fetch the PR base, and in Step 3 to
   fetch reviewer comments.

### Step 2 — Verify SHA and fetch PR base

Follow the Shared Procedure: Verify SHA above with the `pr_url` from Step 1. If it fails,
**stop immediately and report the failure** to the user before proceeding further.

Then fetch the PR data with the bundled script (not a GitHub MCP tool). Run via `Bash`,
substituting `$pr_url` with the same `pr_url`:

```
result=$(${CLAUDE_SKILL_DIR}/scripts/fetch-pr-data "$pr_url")
```

If `$result` starts with `ERROR:`, stop immediately and relay the error reported by the script
to the user verbatim. Otherwise, `$result` is the absolute path to a file — `Read` it and parse
`BASE_SHA`.

### Step 3 — Follow-Up Review

Use the loaded spec files and report file to understand the PR's intent, acceptance criteria,
and all findings from previous sessions. If you need to read additional source files, run
`git` commands, or fetch docs to conduct the review, do so freely.

#### Pre-review preparation — link reviewer comments to findings

Extract all finding labels from the `changes_requested` field of the report file's front
matter (e.g. `changes_requested: [C1, M2]` parses to `["C1", "M2"]`) and join with spaces (e.g. `C1 M2`).
Run via `Bash` with the bundled script (not a GitHub MCP tool):

```
result=$(${CLAUDE_SKILL_DIR}/scripts/fetch-pr-comments $pr_url $labels)
```

substituting `$pr_url` with the PR URL and `$labels` with the space-joined label list from
above, passed **unquoted** — this matches the CLI's own positional signature token-for-token;
wrapping them in quotes would collapse everything into a single argument and break label
matching.

If `$result` starts with `ERROR:`, stop immediately and relay the error reported by the script
to the user verbatim — this covers GitHub API failures as well as the script's own `gh` CLI
checks (missing `gh`, an unsupported `gh` version, or not being logged in; the script resolves
the current GitHub login itself, nothing is hardcoded). Otherwise, `$result` is the absolute
path to a file — `Read` it. Parse the file's content: `LABEL_MAP`
entries show which labels have matching reviewer comments (`FOUND`) and which do not
(`NOT_FOUND`). Each
`## Thread: [Xn]` section is a reviewer comment thread for that label; multiple sections with
the same label are separate threads for the same finding. The thread label matches the finding
label because the reviewer (the current `gh`-authenticated GitHub user) opens each GitHub
comment with a first paragraph of exactly `This is change request [Xn].`, echoing back the
finding label assigned during triage.

If no such comment is found for a label (i.e. `NOT_FOUND` in `LABEL_MAP`), treat that finding
as **fully unaddressed** — there is no reviewer comment to resolve. Record this internally —
you will issue a warning in the Step 4 brief report (do not record it in the report file).

#### Obtain the PR diff

Run `git diff <BASE_SHA>...HEAD` with the `BASE_SHA` from Step 2.

Use this diff as the primary source of changes for both review tracks below.

#### Perform the review tracks

Perform the following two review tracks **in order, completing the first before starting the second**:

1. **Comment resolution:** The reviewer's posted comments carry higher weight than the finding
   summary written by Claude Code — when assessing whether a concern is addressed, prioritize
   what the reviewer actually asked for in their comment over the original finding description.
   For each label in `changes_requested` with a matching reviewer comment (per pre-review
   preparation), rate how well the new code changes address it:
   - **Addressed:** the reviewer's concern is fully resolved.
   - **Partially addressed:** some but not all of the concern is resolved.
   - **Not addressed:** no substantive changes were made to address the concern.

   Partially addressed counts as **unaddressed** in the session summary, but its finding summary
   should be **rewritten** to reflect the partial progress; fully unaddressed findings keep their
   summary unchanged. Labels with no matching comment were already classified fully unaddressed in
   pre-review preparation — skip rating them here. Do not revisit labels in `findings_dismissed` —
   they were deliberately excluded.

2. **New findings:** Examine the diff and surrounding code for any bug, regression, security
   issue, or quality problem not already covered by an existing finding label in the report.
   First reason through (internally, not shown to the user) one bullet per label in
   `changes_requested` with its comment-resolution rating, so you don't re-flag something already
   tracked as a comment-resolution finding. Then, with fresh eyes and the benefit of the loaded context,
   look for anything else — including areas not directly touched by the latest changes. Do
   not re-surface findings whose labels are in `findings_dismissed`.

### Step 4 — Update

**Make a brief report to the user** covering the two review tracks:
- How well are the requested changes addressed? Include a warning for any label in
  `changes_requested` that had no matching reviewer comment ("`[Xn]` had no matching reviewer
  comment — treated as fully unaddressed").
- Any new findings?

**If everything is fully addressed and no new findings were surfaced:**

The review is complete. **Do not update the report file or session manifest.** Ask the user
something like "Is there anything else I can do for you?"

**If some findings are not fully addressed, or new findings were surfaced:**

Update the report file and session manifest in place (they are the same files used since the
`start` session). Apply the following changes to the report file:

- **Fully addressed findings:** Remove their label from `changes_requested` and remove their
  finding summary from the report body.
- **Partially addressed findings:** Keep their label in `changes_requested`; rewrite their
  finding summary to reflect the partial progress.
- **Unaddressed findings:** Keep their label in `changes_requested` and keep their finding
  summary unchanged.
- **New findings:** Use `next_labels` from the session manifest's front
  matter to assign a new, distinct label. Insert the finding summary into the appropriate tier
  section of the report body. **Do not add the label to `changes_requested` yet** — that happens
  during the interactive walk-through below.

Update the session manifest file's front matter:
- Update `next_labels`: for each tier where new findings were assigned, set the value to
  (highest label assigned for that tier) + 1. For tiers where no new findings were assigned,
  carry forward the existing value unchanged.

**Interactive walk-through for new findings:**

If there are no new findings, skip the walk-through and print a summary of what was updated.

Otherwise, walk through every **new** finding one at a time (in order Critical → Major → Minor).
The triage is **strictly binary** — the user must accept or dismiss, no skip option:

1. Present its label and a brief summary.
2. Ask the user: accept (post as a change request) or dismiss?
3. Act on the answer:
   - **Accept:** The user will manually post a PR review comment whose **complete first paragraph**
     reads exactly `This is change request [Xn].`. Add the label to `changes_requested` in the
     report's front matter now and save.
   - **Dismiss:** Add the label to `findings_dismissed` in the report's front matter and save.
     Rewrite the dismissed finding's body to remove any suggested remediation or fix options,
     keeping only the description of the problem itself. The trimmed finding summary remains in
     the report body.
4. Move to the next finding without re-litigating decided ones.

After the walk-through completes, print a summary of what was updated.
