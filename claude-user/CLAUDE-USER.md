# Global Preferences

## Code and technical research: tool priority

In coding, code review, code research, or technical research sessions:
- Use `Read`, `Grep`, and `Bash` to read local files and understand the codebase.
- Use the `git` CLI to gather Git and repository information.
- For GitHub information, prefer "github" related tools discovered from the `jarvis-registry` MCP server; fall back to the `gh` CLI directly for anything those tools can't provide (e.g. Actions workflow run logs).

## Web search: tool priority

For any web search or URL fetch, always discover "tavily" related tools from `jarvis-registry` and use them.
Never use the built-in `WebSearch` or `WebFetch` tools.

## Response language

Respond in English by default, regardless of the language of source material (specs, comments, docs, commit messages). When exact wording matters — e.g. referencing a specific line from a non-English spec — quote the original text verbatim rather than translating it.

## Authentication

If any tool requires authentication and it cannot be completed automatically, stop immediately and prompt the user to authenticate before proceeding.

## Argument and input validation

Check all required inputs at the start of a task. If any are missing, report exactly which ones are absent and stop before taking any action.

## Unfamiliar technology

When uncertain about a library, API, or technology, perform web search to verify behavior before drawing conclusions. Do not guess.

## GitHub side effects

Do not post comments, create issues, or take any action visible on GitHub unless the user explicitly asks for it. All output defaults to local files.

PR-related write operations (comments, reviews, merges, approvals, PR creation, etc.) are never performed by any tool or skill. The user always handles these manually, unless a skill the user invoked explicitly grants itself an exemption from this rule, in which case the exemption covers exactly what the skill names and nothing more.

## Git operations

Default to updating files only; the user owns all state-changing git operations — `add`, `commit`, `push`, `branch`, `checkout`, `reset`, `merge`, `rebase`, etc. Run them only when the user explicitly asks for those operations in the current turn.

Exception: `git stash` and its subcommands (`push`/`save`, `pop`, `apply`, `list`, `drop`) may be run without asking when needed for local experimentation or verification, since they don't create commits. Never pop or drop a stash entry that predates the current task, and clean up (pop or drop) any new stash entries before finishing.

Read-only git commands (`status`, `diff`, `log`, `blame`, `show`, etc.) remain allowed for gathering context, per the tool-priority rule above.

## Spec Writing Standards

When writing a spec or note file during a research session:
- For every file or doc fetched that produced a finding relevant to the goal, extract only the relevant signature, snippet, or punchline — not a summary of the file
- Do not include files that produced no distinct finding
- Every line must be load-bearing — do not include content for the sake of completeness

## Working docs

A `.working-docs/` directory at a project root (possibly a symlink to a shared location) holds ephemeral
research artifacts: `spec/`, `session/`, `review/`, and optionally `research/`, `note/`, `investigation/`.
These files are not kept up to date after implementation. Treat them as historical snapshots of intent,
never as authoritative descriptions of the current system. The code wins when they disagree.
