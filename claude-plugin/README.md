# Claude Code skills for PR-based development

Claude Code skills that cover a pull request's life, from the design conversation to the follow-up review
after the author pushes fixes. They are in daily use, and their bundled scripts are tested with bats in CI.

## The workflow

```text
 /sei:design-spec
   (design, no writes)
        │
        ▼
 /sei:write-specs ───► /sei:specs-review-loop ───► /sei:implement-spec ───► /sei:pr-message
   (spec files)         (fix specs in rounds)       (code + commits)        (PR title + body)
                                                                             or /sei:make-pr
                                                                             (push + open PR)

 reviewing someone's PR
        │
        ▼
 /sei:pr-review start ───► triage findings ───► /sei:pr-comment ───► /sei:pr-review followup
   (report + session)       (accept/dismiss)     (post on GitHub)     (did the fixes land?)
        or                                                                     ▲
 /sei:pr-review auto ───────────────────────────────────────────────────────────┘
   (triages and posts itself, asks only about judgment calls)

 triaging a private security report
        │
        ▼
 /sei:security-triage ───► accept on GitHub ───► /branch to /sei:write-specs ───► /sei:triage-followup ───► ...
   (verdict + report)       (web UI, by hand)      (fix spec)                   (reply + advisory text)

 security issue found outside a report
        │
        ▼
 /sei:draft-advisory
   (new draft advisory on GitHub)

 any time
   /sei:fetch-single-comment   pull one PR comment into context and act on it
   /sei:session-file           save and reload the context for a multi-session task
   /sei:resolve-squash-conflicts   clean up a stacked branch after its base PR was squash-merged
```

Specs are the thread that ties the steps together. The spec written after a design discussion is what gets reviewed,
implemented, and later used as the yardstick in the PR review.

## Skills

| Skill | What it does | Invocation |
|---|---|---|
| [`design-spec`](skills/design-spec/SKILL.md) | Designs a change with you from the code, writes nothing, and when every decision is final, lists the specs in implementation order as a `/sei:write-specs` invocation with `TODO-path` placeholders. | `/sei:design-spec ["<context>"]` |
| [`write-specs`](skills/write-specs/SKILL.md) | Turns the decisions in the current conversation into one or more Markdown specs with file:line-cited changes, acceptance criteria and a files-to-change table. Never overwrites an existing file. | `/sei:write-specs "<path> :: <topic> ;; ..." ["<shared instructions>"]` |
| [`specs-review-loop`](skills/specs-review-loop/SKILL.md) | Reviews specs against themselves, each other, the current code and the session's decisions; fixes what has a clear fix, and stops on a clean round, a question for you, or the round cap. | `/sei:specs-review-loop <rounds> "<spec> ;; ..." [focus]` |
| [`implement-spec`](skills/implement-spec/SKILL.md) | Implements a spec on the current branch, committing as it goes. Refuses to run on the default branch (or `main`/`master`), on a detached HEAD, or with a dirty tree. | `/sei:implement-spec <spec> [focus]` |
| [`pr-message`](skills/pr-message/SKILL.md) | Writes a PR title and description from the conversation, ready for `/copy`. | `/sei:pr-message` |
| [`make-pr`](skills/make-pr/SKILL.md) | Writes the PR title and description from the conversation, pushes the current branch to its only github.com remote, and opens the PR against the default branch with `gh`. Use it instead of `pr-message` when `/copy` cannot reach your clipboard, e.g. over SSH. | `/sei:make-pr` |
| [`pr-review`](skills/pr-review/SKILL.md) | `start` checks that the local checkout matches the PR head, reviews the diff against a spec, writes a report with labelled findings (`[C1]`, `[M2]`, `[m3]`) and walks you through accepting or dismissing each. `auto` does the same review but triages the findings itself: it dismisses the ones it disproves, posts the clear ones of every severity as PR comments, asks you only about those that need judgment, and ends with a closing comment or an approve recommendation. `followup` finds your posted comments by label, rates whether each was addressed, and looks for new problems. | `/sei:pr-review start <pr_url> <spec> <report> <session> [focus]`<br>`/sei:pr-review auto <pr_url> <spec> <report> <session> [focus]`<br>`/sei:pr-review followup <session> [focus]` |
| [`pr-comment`](skills/pr-comment/SKILL.md) | Writes the GitHub comment for an accepted finding, opening with the `This is change request [Xn].` line that `followup` matches on. | `/sei:pr-comment <label>` |
| [`fetch-single-comment`](skills/fetch-single-comment/SKILL.md) | Fetches one conversation or inline review comment by URL and acts on it, by default judging whether it raises a real concern. The only skill Claude may invoke on its own. | `/sei:fetch-single-comment <url> [instructions]` |
| [`security-triage`](skills/security-triage/SKILL.md) | Triages a privately reported GitHub security advisory (state `triage`) from a clone of the repository that received it: checks each claim against the code, compares it with the repository's other advisories, derives a CVSS vector, and reports a verdict, the affected versions, the fix surface and the advisory field corrections to make after accepting. Treats the report as untrusted and never runs its PoC. | `/sei:security-triage <advisory_url> <report_file> [focus_prompt]` |
| [`draft-advisory`](skills/draft-advisory/SKILL.md) | Writes a security advisory for a vulnerability established in the session (an internal finding, an emailed report, or a new issue raised in another report's discussion): re-verifies it in the code, derives the affected range, CVSS vector, CWEs and package from the repository's tags and other advisories, and creates it as a new draft with `gh`. Never asks questions; ends with a list of what is left to fill in. Never touches an existing advisory. | `/sei:draft-advisory [instructions]` |
| [`triage-followup`](skills/triage-followup/SKILL.md) | After a `security-triage` report with a `Valid` verdict and the fix specs are written (or, with `no-fix-spec`, when the default branch already fixes the flaw), drafts the reply to the reporter and the advisory title and description (Summary, Details, Impact, Patches; no proof of concept), with permalinks checked against the local tags and CVSS scored by script. Reads local files only and prints both texts for `/copy`. | `/sei:triage-followup <triage_report> "<spec> ;; ..."\|no-fix-spec [focus]` |
| [`session-file`](skills/session-file/SKILL.md) | `new` scaffolds a manifest listing the files to load and a goal; `load` reads them all and waits for your first message. | `/sei:session-file new\|load <path>` |
| [`resolve-squash-conflicts`](skills/resolve-squash-conflicts/SKILL.md) | During `git merge <target>` on a stacked branch whose base PR was squash-merged, re-merges each path against the right ancestor, verifies that the branch's own changes survived, runs the project's checks and stages the result. It leaves the merge for you to conclude. | `/sei:resolve-squash-conflicts <old_pr_number>` |

## Design choices

- **GitHub writes are opt-in.** Reviews, comments and PR messages are written to local files or printed for `/copy`;
  you decide what to post. `pr-review auto` is the one review command that posts: change requests and one closing
  comment, only when you invoke it, and it never approves or merges. `make-pr` is the one skill that pushes a branch and
  opens a PR, and only when you invoke it. `security-triage` never writes to GitHub: you accept, close or comment on the
  advisory yourself. `draft-advisory` is the one skill that creates a security advisory, only as a draft, and only when
  you invoke it. `triage-followup` only prints text: you post the reply and paste the advisory text yourself.
- **Git writes are opt-in.** Only `implement-spec` commits, and only on a clean feature branch, never the default branch.
  Only `make-pr` pushes, from a clean feature branch and never with `--force`. `resolve-squash-conflicts` runs `git add`
  and nothing more.
- **Facts come from scripts, not the model.** GitHub API calls, SHA checks and merge bookkeeping live in bash scripts
  that print a fixed `PASS` / `FAIL` / `ERROR:` protocol, which the skill relays verbatim on failure.
- **State lives in files.** Review reports carry their triage state in front matter, and session manifests list what to
  reload, so a review can resume days later in a new conversation.

## Install

**Marketplace (recommended).** In Claude Code:

```text
/plugin marketplace add satoseino/substance
/plugin install sei@substance
```

Skills are then invoked as `/sei:<skill>`, e.g. `/sei:pr-review start ...`.

Auto-update is off by default for third-party marketplaces such as this one, and refreshing the marketplace alone leaves
the installed plugin where it was. To update, run:

```bash
claude plugin marketplace update substance
claude plugin update sei@substance
```

Then restart Claude Code, or run `/reload-plugins` in a session. To get updates automatically instead, turn on
auto-update for `substance` in the Marketplaces tab of `/plugin`.

**From a clone, for hacking on the skills.** From the repo root:

```bash
ln -s "$PWD/claude-plugin" ~/.claude/skills/sei
```

Claude Code loads it in place as `sei@skills-dir`; run `claude plugin list` to confirm. Link the whole plugin folder,
never single skill folders: cross-skill calls such as `pr-review`'s use of `sei:fetch-single-comment` rely on the `sei:`
namespace, which a lone skill folder does not get.

- A marketplace-installed `sei` takes precedence over a `sei@skills-dir` copy. Use one or the other on a machine.
- This repo's [`set-up.sh`](../set-up.sh) is the author's personal installer. It also links dotfiles and needs Bash 5.1,
  so do not run it to get the skills.

## Requirements

| Skill | External tools | Assumptions |
|---|---|---|
| `pr-review` | `git`; `gh` >= 2.81.0 (for `gh auth status --json`), authenticated to github.com; `jq` | PRs on github.com only (`scripts/lib/gh-preflight.sh` reads the `github.com` host); invokes `sei:fetch-single-comment` when a focus prompt names a comment URL; uses any available web search tool, else reviews without one; `origin` must be the PR's base repository: `fetch-pr-data` reads the base commit from GitHub and, if it isn't local, fetches objects only from `origin`'s base branch (no refs written); `auto` also needs permission to comment on the PR |
| `fetch-single-comment` | `gh` (authenticated), `jq` | github.com comment URLs |
| `resolve-squash-conflicts` | `git` (`merge-file`, `ls-remote`, `fetch`) | `origin` serves `refs/pull/<n>/head`, as GitHub does |
| `implement-spec` | `git` (`symbolic-ref`, `ls-remote`) | Refuses `origin`'s default branch (from `origin/HEAD`, else `git ls-remote`), `main`, `master` and a detached HEAD; fails closed when `origin` exists but its default branch can't be determined; grants itself commits and other state-changing local git commands for the rest of the session, but never `push` |
| `make-pr` | `git`; `gh` >= 2.81.0, authenticated to github.com | Exactly one remote, on github.com (no GitHub Enterprise or SSH host aliases); the PR always targets the repository's default branch, read from the GitHub API; no forks; refuses the default branch, `main`, `master`, a detached HEAD and a dirty tree (untracked files included); never force-pushes |
| `security-triage` | `git`; `gh` >= 2.81.0, authenticated to github.com; `jq` | Must run from a clone with a remote on the advisory's github.com repository; the advisory must be in state `triage`; reads only (GitHub GETs, no git ref changes) |
| `draft-advisory` | `git`; `gh` >= 2.81.0, authenticated to github.com, with permission to create advisories on the repo; `jq` | Exactly one remote, on github.com; the latest release tag fetched locally (`git fetch --tags`); never accepts or edits an existing advisory, and makes one `POST` per invocation |
| `triage-followup` | `git`; no `gh` | Run from a clone of the advisory's repository, for the permalink checks against local tags; reads local files only (the triage report and the specs, or the fixing commit with `no-fix-spec`) and writes nothing |
| `design-spec`, `write-specs`, `specs-review-loop`, `pr-message`, `pr-comment`, `session-file` | none | — |

- Bundled scripts run with the first `bash` on `PATH` and are tested on Bash 3.2 (stock macOS `/bin/bash`) and Bash 5.
  They also use `cat`, `sed`, `tr`, `awk`, `grep`, `sort`, `head`, `mktemp`, `rm`, `sleep`, `dirname` and `readlink -f`.
  `readlink -f` needs macOS 12.3+ or GNU coreutils.
- Tested with Claude Code 2.1.332. No minimum version is claimed.
- Where specs, reports and sessions go is up to you; every path is an argument. This repo keeps them in a
  docs tree that [`wdocs`](../bin/wdocs) scaffolds and symlinks as `.working-docs`.

## Tests

The scripts under `skills/*/scripts/` have [bats](https://github.com/bats-core/bats-core) tests in [`test/`](../test)
with `gh` stubbed out, and CI runs them on every push and PR to `main`. See [CLAUDE.md](../CLAUDE.md#testing) for how to run them.
