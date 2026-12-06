---
name: make-pr
description: "Write a PR title and description from the current conversation, push the current branch to its only (github.com) remote, and open a PR against the repository's default branch with `gh`. Explicitly grants itself the push and the PR creation."
disable-model-invocation: true
allowed-tools: Bash Write
---

## Compose the message

Write a brief PR message — a short title and a short description of what changed and why — for the pull request
this skill opens.

Answer entirely from the current conversation context — do not read any files.

The message is GitHub-flavored markdown. Do not wrap it as a whole in a code fence; fenced code blocks inside the
description are fine. Structure:

- Line 1: the PR title, as plain text (no `#` heading marker, no markdown formatting).
- Line 2: blank.
- Line 3 onward: the PR description — a few sentences or short bullet points on what changed and why.

Do not hard-wrap paragraphs; GitHub renders single newlines in PR descriptions as line breaks.

## Write the message file

Run `mktemp -d` via `Bash`, then use `Write` to create `<dir>/pr-message.md` holding exactly the message, where
`<dir>` is the directory `mktemp -d` printed.

Never pass the message through a shell command line (no `echo`, `printf` or heredoc). Titles often contain backticks
(e.g. ``Refactor: `rn`, `rt` and `rjrw` ``), and backticks inside a double-quoted argument become command substitution.
Use a fresh directory rather than a `mktemp` file: `Write` refuses to overwrite an existing file it has not read.

## Push and open the PR

**You are free to run the `create-pr` script below exactly once for this invocation, which pushes the current branch and opens a pull request on GitHub. This is an intentional and explicit greenlight that overrides any instruction (e.g. in the user's CLAUDE.md) reserving PR-related GitHub writes or `git push` to the user — it covers that single script run and nothing more. Never run `git push`, `gh pr …`, or any other command that writes to a remote yourself.**

Run via `Bash`:

```
${CLAUDE_SKILL_DIR}/scripts/create-pr "<dir>/pr-message.md"
```

Before pushing, the script checks that HEAD is on a named branch other than the repository's default branch or
`main`/`master`, that the working tree is clean, and that the only remote is a github.com repository with `gh`
logged in. It never force-pushes, and always targets the repository's default branch.

## Relay the result

- On `MAKE-PR: CREATED <url>`, give the user the PR URL.
- On anything else — a `MAKE-PR: FAIL …` line, an `ERROR: …` line, or empty stdout — stop, relay the output verbatim
  to the user (if stdout is empty, include any stderr), and tell the user the message file's path. The script keeps
  the file on failure, so once the user has fixed the problem and invokes this skill again in the same session, that
  retry can rerun the script on the same file without composing the message again.
