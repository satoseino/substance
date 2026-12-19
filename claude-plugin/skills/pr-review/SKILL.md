---
name: pr-review
description: "Review a GitHub pull request and manage follow-up reviews. Subcommands: `start <pr_url> <spec_file> <report_file> <session_file> [focus_prompt]` runs the initial review and asks you about every finding; `auto` takes the same arguments, triages the findings itself, posts the clear ones to GitHub and asks only about those that need judgment; `followup <session_file> [focus_prompt]` validates and follows up on a previous review session."
disable-model-invocation: true
argument-hint: "start <pr_url> <spec_file> <report_file> <session_file> [focus_prompt] | auto <pr_url> <spec_file> <report_file> <session_file> [focus_prompt] | followup <session_file> [focus_prompt]"
arguments: [subcommand]
allowed-tools: Bash Read Write Edit Grep Skill
---

Values received for this invocation (an empty value means the argument was not given):

- subcommand: $subcommand
- all arguments: $ARGUMENTS

`all arguments` is the full argument string as typed. Split it with shell-style quoting (a quoted multi-word value is
one argument). The first argument is `subcommand`; the rest are positional, in the order the subcommand's Arguments
table below lists.

A placeholder named after an argument (e.g. `<spec_file>`), here and in the reference files, stands for that
argument's value. Replace it with the value.

## Web Search

If you are uncertain about a library, API, or technology referenced in the PR, look it up with
whatever web search or web fetch tool is available in this session, such as the built-in
`WebSearch`/`WebFetch` or one provided by an MCP server. If the user's instructions (e.g. their
CLAUDE.md) name a preferred search tool, use that one. If no web tool is available, continue the
review without it and say in the report which points could not be verified. Use the results to
inform your review rather than guessing at behavior.

## Rules for Every Subcommand

- **Do not post any comments to GitHub.** The user posts change requests manually. The only exception is `auto`, which
  posts within the permission stated in `auto.md`.
- Do not set `notes` in the report's front matter unless the user explicitly asks.
- "Relative to CWD" means relative to the directory the session started in. Resolve such paths against it,
  and do not `cd` into the skill folder.

---

## Scripts

The exact command for each bundled script. Run them via `Bash`, and use them instead of a GitHub MCP
tool. The reference files name a script without its path; always take the command from here.

In these commands, `<pr_url>` is the PR URL: the `start` or `auto` argument, or for `followup` the `pr_url` in the
report file's front matter.

### `verify-sha`

Used by `start` (`review.md`, Review Process step 1), `auto` (`auto.md`, Steps 1 and 7) and `followup` (`followup.md`,
Step 2) to confirm the local HEAD
matches the PR's current head commit before any review work begins. Works the same whether the
PR's head branch lives in this repo or in a fork, and whatever the local checkout looks like
(named branch, `pr/N` branch, or detached HEAD).

```
${CLAUDE_SKILL_DIR}/scripts/verify-sha "<pr_url>"
```

Continue only if its stdout is exactly `VERIFY-SHA: PASS`. The only exception is a `VERIFY-SHA: FAIL …` line in
`auto.md`, Step 7, which says how to finish in that case. On anything else — a `VERIFY-SHA: FAIL …` line, an
`ERROR: …` message, or empty stdout — stop immediately and relay the output verbatim to the user; if stdout is empty,
include any stderr. The output already reports the details needed to act on.

### `fetch-pr-data`

```
${CLAUDE_SKILL_DIR}/scripts/fetch-pr-data "<pr_url>"
```

If its stdout starts with `ERROR:`, stop immediately and relay the error reported by the script to
the user verbatim. Otherwise, its stdout is the absolute path to a file — `Read` it.

### `fetch-pr-comments`

```
${CLAUDE_SKILL_DIR}/scripts/fetch-pr-comments "<pr_url>" <labels>
```

Replace `<labels>` with the space-joined label list (e.g. `C1 M2`), passed **unquoted** — this matches
the CLI's own positional signature token-for-token; wrapping them in quotes would collapse everything
into a single argument and break label matching.

If its stdout starts with `ERROR:`, stop immediately and relay the error reported by the script to
the user verbatim — this covers GitHub API failures as well as the script's own `gh` CLI checks
(missing `gh`, an unsupported `gh` version, or not being logged in; the script resolves the current
GitHub login itself, nothing is hardcoded). Otherwise, its stdout is the absolute path to a file —
`Read` it.

### `post-change-requests`

Used only by `auto` (`auto.md`, Steps 5 and 6).

```
${CLAUDE_SKILL_DIR}/scripts/post-change-requests "<pr_url>" "<input_dir>"
```

Replace `<input_dir>` with the folder that holds `comments.json` and the comment files. Put `--plain` before
`"<pr_url>"` only where `auto.md` says so.

Its last stdout line is the result. `POST-CHANGE-REQUESTS: DONE …` means every finding in the folder is posted. On
anything else, follow "On a script failure" in `auto.md`.

### `post-review-summary`

Used only by `auto` (`auto.md`, Step 7).

```
${CLAUDE_SKILL_DIR}/scripts/post-review-summary "<pr_url>" <labels>
```

Replace `<labels>` as for `fetch-pr-comments`: space-joined and unquoted. `POST-REVIEW-SUMMARY: POSTED <url>` and
`POST-REVIEW-SUMMARY: SKIPPED <url>` (the comment was already there) are both success. On anything else, follow "On a
script failure" in `auto.md`.

---

## Reference Files

The procedures live in reference files, listed under each subcommand's steps:

- Check the subcommand's arguments first. Then `Read` in full each file its steps list, before its
  first step.
- Read only the files listed for that subcommand.
- `Read` a file again if its text is no longer in context, e.g. after compaction during a long triage.

---

## Subcommand: `start`

When `subcommand` is `start`:

### Arguments

| Variable | Description |
|----------|-------------|
| `<pr_url>` | Full URL to the GitHub pull request, e.g. `https://github.com/owner/repo/pull/123` |
| `<spec_file>` | Path relative to CWD of the spec file describing what the PR should implement and what areas to focus on |
| `<report_file>` | Path relative to CWD of the Markdown report file to write |
| `<session_file>` | Path relative to CWD of the session manifest file to generate after the review |
| `<focus_prompt>` | *(Optional)* Additional instructions for this review. Apply them throughout. Where they conflict with this skill's default review guidelines, follow them instead. They never override the argument checks or the SHA verification, and never authorize posting to GitHub. |

**The first four arguments are required.** If any are missing, stop and tell the user exactly
which are absent before doing anything else. `<focus_prompt>` is optional; if absent, proceed
with standard review behavior. If present and it asks you to look at a specific PR comment by
URL, invoke the `sei:fetch-single-comment` skill (Skill tool, `skill: "sei:fetch-single-comment"`) with that URL to obtain its content.

### Steps

1. Review the PR and write the report: `${CLAUDE_SKILL_DIR}/references/review.md`, "Review Process" and
   "Output Format".
2. Immediately after writing the report, triage it: `${CLAUDE_SKILL_DIR}/references/triage.md`. Every
   finding is in scope.
3. Write the session manifest: `${CLAUDE_SKILL_DIR}/references/review.md`, "Session Manifest Generation".

---

## Subcommand: `auto`

When `subcommand` is `auto`:

### Arguments

| Variable | Description |
|----------|-------------|
| `<pr_url>` | As for `start` |
| `<spec_file>` | As for `start` |
| `<report_file>` | As for `start` |
| `<session_file>` | As for `start` |
| `<focus_prompt>` | *(Optional)* Additional instructions for this review. Apply them throughout. They may narrow or widen what is reviewed and which severities are posted. They never override the argument checks or the SHA verification, and never widen the posting permission in `auto.md`. |

**The first four arguments are required.** If any are missing, stop and tell the user exactly
which are absent before doing anything else.

If `<focus_prompt>` asks you to look at a specific PR comment by URL, invoke the
`sei:fetch-single-comment` skill (Skill tool, `skill: "sei:fetch-single-comment"`) with that URL to obtain its content.

### Steps

Follow `${CLAUDE_SKILL_DIR}/references/auto.md`, Steps 1 to 7. It also uses:

- `${CLAUDE_SKILL_DIR}/references/review.md` for the review, the report and the session manifest.
- `${CLAUDE_SKILL_DIR}/references/triage.md` for the findings that need the user's judgment.

---

## Subcommand: `followup`

When `subcommand` is `followup`:

### Arguments

| Variable | Description |
|----------|-------------|
| `<session_file>` | Path relative to CWD of the session manifest file generated by a previous `/sei:pr-review start` or `/sei:pr-review auto` run |
| `<focus_prompt>` | *(Optional)* Additional instructions for this follow-up. Apply them throughout. Where they conflict with this skill's default review guidelines, follow them instead. They never override the argument checks or the SHA verification, and never authorize posting to GitHub. |

**`<session_file>` is required.** Before doing anything else:
- If the argument is absent, stop and tell the user it is missing.
- If the argument is provided but no file exists at that path, stop and tell the user the file was not found.
Do not proceed past this check in either case.

If `<focus_prompt>` asks you to look at a specific PR comment by URL, invoke the
`sei:fetch-single-comment` skill (Skill tool, `skill: "sei:fetch-single-comment"`) with that URL to obtain its content.

### Steps

1. Load the session, verify the SHA, review, and update the report and manifest:
   `${CLAUDE_SKILL_DIR}/references/followup.md`, Steps 1 to 4.
2. When Step 4 reaches the interactive walk-through, triage the untriaged and new findings:
   `${CLAUDE_SKILL_DIR}/references/triage.md`. Only those findings are in scope.
   Then finish Step 4.
