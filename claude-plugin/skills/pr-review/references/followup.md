# Follow-Up Review

## Step 1 — Load Session Context

1. Read the session manifest at `<session_file>`. Parse its YAML front matter to extract:
   - `load:` — list of file paths relative to CWD
   - `reviewed_sha:` — the commit the previous session reviewed. Manifests written by earlier versions of this skill
     don't have it.

   Manifests written by earlier versions of this skill may also have a `base_branch:` key; ignore
   it. The base is fetched fresh in Step 2.
2. Read every file listed under `load:`, in order.
   - If any file is missing, **stop immediately** and report which path was not found.
3. Read the markdown body of the session manifest to absorb any prior session notes.
4. The **last entry** in the `load:` list is the **report file** — the single report file used
   throughout all sessions for this PR. All other entries before it are spec or spec-like files.
   Note its `pr_url` front-matter field — needed in Step 2 to verify the SHA and fetch the PR base, and in Step 3 to
   fetch reviewer comments.

## Step 2 — Verify SHA and fetch PR base

Run `verify-sha` (see Scripts in `SKILL.md`) with the `pr_url` from Step 1. If it fails,
**stop immediately and report the failure** to the user before proceeding further.
Otherwise note the output of `git rev-parse HEAD`, needed in Step 4.

Then run `fetch-pr-data` (see Scripts in `SKILL.md`) with the same `pr_url`. From the file it reports,
parse `BASE_SHA` and `PR_MESSAGE`.

## Step 3 — Follow-Up Review

Use the loaded spec files and report file to understand the PR's intent, acceptance criteria,
and all findings from previous sessions. If you need to read additional source files, run
`git` commands, or fetch docs to conduct the review, do so freely.

### Pre-review preparation — link reviewer comments to findings

If `changes_requested` is empty, skip the rest of this preparation and the comment resolution track: there is nothing
to look up, and `fetch-pr-comments` answers with an error when it gets no labels.

Extract all finding labels from the `changes_requested` field of the report file's front
matter (e.g. `changes_requested: [C1, M2]` parses to `["C1", "M2"]`) and join with spaces (e.g. `C1 M2`).
Run `fetch-pr-comments` (see Scripts in `SKILL.md`) with the same `pr_url` and that label list.

Parse the content of the file it reports: `LABEL_MAP` entries show which labels have matching
reviewer comments (`FOUND`) and which do not (`NOT_FOUND`). Each
`## Thread: [Xn]` section is a reviewer comment thread for that label; multiple sections with
the same label are separate threads for the same finding. The thread label matches the finding
label because the reviewer (the current `gh`-authenticated GitHub user) opens each GitHub
comment with a first paragraph of exactly `This is change request [Xn].`, echoing back the
finding label assigned during triage.

The file may end with a `## Comments by the PR author (not linked to a label):` section. It holds the author's plain PR
comments, which have no threads. Work out from their text which finding, if any, each one answers.

If no such comment is found for a label (i.e. `NOT_FOUND` in `LABEL_MAP`), treat that finding
as **fully unaddressed** — there is no reviewer comment to resolve. Record this internally —
you will issue a warning in the Step 4 brief report (do not record it in the report file).

### Pre-review preparation — collect untriaged findings

An untriaged finding has its label in the report body but in neither `changes_requested` nor `findings_dismissed`. A
session that ended before its triage was finished leaves such findings, e.g. ones with a `Needs judgment:` line from
`auto`. Note them for the walk-through in Step 4.

### Obtain the PR diff

Run `git diff <BASE_SHA>...HEAD` with the `BASE_SHA` from Step 2.

Use this diff as the primary source of changes for both review tracks below.

If the manifest has a `reviewed_sha` and `git merge-base --is-ancestor <reviewed_sha> HEAD` succeeds, first run
`git diff <reviewed_sha>..HEAD`. It shows what changed since the previous session, including anything merged in from the
base branch. Otherwise (no `reviewed_sha`, or the branch was rebased or force-pushed), use only the full diff.

### Perform the review tracks

Perform the following two review tracks **in order, completing the first before starting the second**:

1. **Comment resolution:** The reviewer's posted comments carry higher weight than the finding
   summary written by Claude Code — when assessing whether a concern is addressed, prioritize
   what the reviewer actually asked for in their comment over the original finding description.
   For each label in `changes_requested` with a matching reviewer comment (per pre-review
   preparation), rate how well the new code changes address it:
   - **Addressed:** the reviewer's concern is fully resolved.
   - **Partially addressed:** some but not all of the concern is resolved.
   - **Not addressed:** no substantive changes were made to address the concern.

   Some findings ask for something other than a code change, e.g. a manual check or an updated PR message. Rate those
   against what the comment asks for, using `PR_MESSAGE` and the author's replies as evidence. Never count a check as
   done only because the code looks right.

   Use the author's replies, in the threads and in the section of plain comments, when rating. If the author disputes a
   finding instead of changing the code, the ratings above still apply; also note the author's reason and check whether
   it holds, for the Step 4 brief report.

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

## Step 4 — Update

**Make a brief report to the user** covering the two review tracks:
- How well are the requested changes addressed? Include a warning for any label in
  `changes_requested` that had no matching reviewer comment ("`[Xn]` had no matching reviewer
  comment — treated as fully unaddressed").
- For each finding the author disputes: quote the author's reason and say whether it holds, so the user can decide.
- Any untriaged findings left from an earlier session?
- Any new findings?

**If everything is fully addressed, no untriaged findings are left, and no new findings were surfaced:**

The review is complete. **Do not update the report file or session manifest.** Ask the user
something like "Is there anything else I can do for you?"

**If some findings are not fully addressed, untriaged findings are left, or new findings were surfaced:**

Update the report file and session manifest in place (they are the same files used since the
`start` or `auto` session). Apply the following changes to the report file:

- **Fully addressed findings:** Remove their label from `changes_requested` and remove their
  finding summary from the report body.
- **Partially addressed findings:** Keep their label in `changes_requested`; rewrite their
  finding summary to reflect the partial progress.
- **Unaddressed findings:** Keep their label in `changes_requested` and keep their finding
  summary unchanged.
- **Untriaged findings:** Keep their finding summary and label; the walk-through below settles them.
- **New findings:** Use `next_labels` from the session manifest's front
  matter to assign a new, distinct label; never reuse a label that appears anywhere in the report
  file. Insert the finding summary into the appropriate tier section of the report body, with the
  label in its bold heading (e.g. `**[M1] N+1 query in loop** — …`). **Do not add the label
  to `changes_requested` yet** — that happens during the interactive walk-through (`triage.md`) below.

Then make the rest of the report match its findings: the summary, the spec compliance ratings and evidence, and the
recommendation. Leave no reference to a label whose finding was removed. Recommend "Approve" only if `changes_requested`
is empty and no finding is untriaged.

Update the session manifest file's front matter:
- Set `reviewed_sha` to the commit noted in Step 2, adding the key if it is missing.
- Update `next_labels`: for each tier where new findings were assigned, set the value to
  (highest label assigned for that tier) + 1. For tiers where no new findings were assigned,
  carry forward the existing value unchanged.

**Interactive walk-through for untriaged and new findings:**

If there are neither untriaged nor new findings, skip the walk-through and print a summary of what was updated.

Otherwise, follow `triage.md`. The findings in scope are the **untriaged** ones first, then the **new** ones. If an
untriaged finding has a `Needs judgment:` line, ask its question, and remove the line once the finding is settled. If
the latest changes already resolve the finding, say so when presenting it.

After the walk-through completes, update the report's recommendation if it no longer matches the front matter, and print
a summary of what was updated.
