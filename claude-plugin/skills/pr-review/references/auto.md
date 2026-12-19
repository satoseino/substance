# Automatic Review

Review the PR, triage the findings yourself, post the clear ones, and ask the user only about those that need judgment.
Run the whole flow in the current session, without subagents: they would not have the session's context.

## Posting Permission

**You are free to run `post-change-requests` and `post-review-summary` for this invocation's `<pr_url>`, as the steps
below describe. They post PR comments under the user's name. This is an intentional and explicit greenlight that
overrides any instruction (e.g. in the user's CLAUDE.md) reserving GitHub comments to the user. It covers those two
scripts on that one PR and nothing else: no direct `gh` writes, no reviews, approvals or merges, and no `git push`.**

## Reviewed SHA

The user may switch or pull branches while Step 6 waits. Comments, permalinks and the approve recommendation must never
refer to code nobody reviewed. So before every later run of a posting script, and before recommending approval, check
that `git rev-parse HEAD` still prints the reviewed SHA noted in Step 1. If it doesn't, ask the user to check that commit
out again, and wait.

## Step 1 — Check for an Earlier Round

1. Run `verify-sha` (see Scripts in `SKILL.md`) with `<pr_url>`.
2. Note the output of `git rev-parse HEAD` as the **reviewed SHA**.
3. Run `fetch-pr-comments` with `<pr_url>` and the label `C1`. Its output file has every labelled thread of the current
   user, whichever label is requested.
4. If that file has any section starting with `## Thread:`, stop. Tell the user that this PR already has change requests
   from them, and to use `followup`. A second `auto` run would reuse labels such as `[C1]`, which must be unique per PR.

## Step 2 — Review

Follow "Review Process" in `review.md`. Its SHA check was just done in Step 1 and need not be repeated.

Back every requirement rated Partially Met or Not Met with at least one finding rated Major or Critical. Otherwise an
unmet spec could end in an approve recommendation when `<focus_prompt>` excludes Minor findings.

## Step 3 — Classify Each Finding

Do this before writing the report. Every problem you noticed or suspected during the review is a finding, however small:
label it and classify it here. Never leave one out because it seems too minor, since the user would not learn about it.

Try to disprove each finding first: reread the code involved, its callers and its tests, and look for a reason the
problem cannot occur. Then use the first row that applies:

| Class | When | Front matter | In the report body |
|---|---|---|---|
| Disproved | The code shows the finding is wrong | `findings_dismissed` | Trimmed as for "Dismiss" in `triage.md`, plus `Auto-dismissed: disproved — <reason>` |
| Excluded | `<focus_prompt>` asks not to post findings of this severity | `findings_dismissed` | Trimmed as for "Dismiss" in `triage.md`, plus `Auto-dismissed: excluded by focus prompt` |
| Needs judgment | No fix can be recommended, the choice of fix depends on a product, scope or spec decision, or the code neither confirms nor disproves the finding | Neither list | Full text, plus `Needs judgment: <question for the user>` |
| Accepted | Everything else: confirmed, with one recommended fix | `changes_requested` | Full text |

Severity alone is no reason to dismiss a finding: Minor findings are accepted like any other.

If you disprove a finding that backed a Partially Met or Not Met requirement, correct that requirement's rating too.

## Step 4 — Write the Report and the Session Manifest

Write both as `review.md` describes, with the front matter lists filled in from Step 3. Do it before any posting, so that
an interrupted run loses nothing: `followup` reports an accepted label that has no comment.

The report may recommend "Approve" only if no finding is accepted or needs judgment.

## Step 5 — Post the Accepted Findings

Skip this step if no finding is accepted. Otherwise prepare the input folder (see "Input Folder" below) and run
`post-change-requests` with it.

The script checks again that the local HEAD is the PR's head. If its last line starts with
`POST-CHANGE-REQUESTS: FAIL — head moved:`:

- If no comment has been posted yet, tell the user to check out the new head and run `auto` again, and stop.
- If an earlier, interrupted run of the script already posted some, offer `--plain` as in Step 6. A new `auto` run would
  stop at Step 1.

## Step 6 — Settle the Findings That Need Judgment

Skip this step if there are none. Otherwise first tell the user what was posted, with links. Then follow `triage.md` with
these findings as the scope, and ask each finding's question when presenting it. For each answer:

- **Accept:** agree on the fix with the user, update the finding, remove its `Needs judgment:` line, and add the label
  to `changes_requested`. Do not post it yet.
- **Dismiss:** as in `triage.md`, and remove the `Needs judgment:` line.

After the last finding, post all newly accepted ones with one `post-change-requests` run, from a new input folder that
holds only them.

The author can see the first comments by now and may have pushed. If the script reports `head moved`, ask the user
whether to post the remaining findings as plain comments on the reviewed commit:

- If yes, run it again on the same folder with `--plain`.
- If no, keep their labels in `changes_requested` and tell the user that they are not posted. `followup` will warn about
  them until the user posts them by hand.

Finally, update the report's recommendation if it no longer matches the front matter.

## Step 7 — Finish

**If `changes_requested` is not empty**, run `post-review-summary` with those of its labels that have been posted. It
posts the closing comment, which states their number. Never run it earlier: the count would be wrong, and the author
would be told too early that the round is finished. If none was posted, skip it. Do not recommend approval.

**If `changes_requested` is empty**, post nothing. Run `verify-sha` again:

- On `VERIFY-SHA: PASS`, recommend approval with one of these lines:
  - No findings at all: `no finding; I recommend approve. Reviewed at <short SHA>.`
  - Some were dismissed: `No finding to post; I recommend approve. Reviewed at <short SHA>. Dismissed: 2
    disproved, 1 excluded, 1 by you (see <report_file>).`, with the actual counts and without those that are zero.
- On `VERIFY-SHA: FAIL`, say that the author pushed after the review, and do not recommend approval.

Never approve the PR yourself.

Then print a short summary for the user. It is never posted. Cover the main findings with links to their comments, and what
was auto-dismissed and why. The approve recommendation, when there is one, is the last line of the message, after this
summary.

## On a Script Failure

Except for the `head moved` cases above, relay the script's output verbatim and stop; if stdout is empty, include any
stderr. Keep the input folder and tell the user its path. Running `post-change-requests` again on the same folder is
safe, because it skips what is already posted.

## Input Folder

Create a folder with `mktemp -d`, then use `Write` to add one Markdown file per finding and a `comments.json`. Never
pass comment text through a shell command line (no `echo`, `printf` or heredoc): backticks would be executed.

### Comment files

Each file holds one comment in GitHub-flavored markdown:

```
This is change request [<label>].

<the problem, its evidence and the recommended fix, addressed to the PR author in a constructive, direct tone>
```

- The first paragraph is exactly that sentence.
- Cover only this finding. Do not judge the PR as a whole or say what else the review did or did not find: a later
  finding could make that wrong, and you may not edit posted comments.
- Do not hard-wrap paragraphs; GitHub renders single newlines in PR comments as line breaks.
- Do not say where the finding itself is. The script attaches the comment to the line or adds a link. Mentioning other
  places in the code is fine.
- Start file names with a number, e.g. `01-C1.md`, `02-M1.md`, `03-m1.md`. `M1.md` and `m1.md` would be the same file on
  a case-insensitive file system, which is the default on macOS.

### `comments.json`

An array in posting order (Critical, Major, Minor):

```json
[
  {"label": "C1", "body_file": "01-C1.md", "path": "src/a.py", "line": 42, "side": "RIGHT", "line_text": "return x"},
  {"label": "M1", "body_file": "02-M1.md", "path": "src/b.py"},
  {"label": "M2", "body_file": "03-M2.md"}
]
```

- `path` is relative to the repository root. For a renamed file, it is the new name.
- Give `line`, `side` and `line_text` together or not at all; they need `path`. `side` is `RIGHT` for a line at the PR's
  head, with its line number there, or `LEFT` for a line the PR deletes, with its line number before the PR.
  `line_text` is the text of that line and must not be blank. The script compares it with the code to catch miscounted
  lines.
- One comment points at one line. For a multi-line problem, pick the most telling line.
