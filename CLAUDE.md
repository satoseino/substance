# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles and Claude Code skills for AI-assisted work.

- Everything except `claude-plugin/` is the author's own (shell config, NeoVim, `bin/`, `lib/`, `profile/`,
  `claude-user/`) and is not designed for reuse by others.
- `claude-plugin/` is the public `sei` plugin. It is published through the repo-root `.claude-plugin/marketplace.json`.
  Changes there must not depend on anything outside `claude-plugin/`: marketplace installs copy only the plugin folder.
  Its scripts must stay Bash 3.2-compatible (see `.claude/rules/skills.md`).

`set-up.sh` creates symlinks from `$HOME` (and `~/.config/nvim`) pointing into this repo,
so edits here take effect immediately for the running shell (after re-sourcing the relevant file).

`BOOTSTRAP.md` documents the macOS + Homebrew dependency installation that must be done before
`./set-up.sh` is run for the first time on a new machine. Consult it when in doubt about what tools,
languages, and CLIs are assumed to be present.

`BOOTSTRAP-WSL.md` is the counterpart for the `fedora` host: a Fedora distro on WSL2 (Windows 11), with
dnf as the primary package manager and Homebrew on Linux (`/home/linuxbrew/.linuxbrew`) for the rest.

## Common commands

```bash
# Re-run the installer (idempotent — safe to re-run after any structural change)
./set-up.sh

# Run the bats suite (in parallel when GNU parallel is on PATH)
make test
```

### Resolving gelato findings

When `gelato` flags a string that is not a secret, do not rewrite the code to dodge it. Follow
`gelato pre-commit --help` and add the narrowest exclusion, with a `reason`, to `gelato.toml`.

## Shell version

All shell code targets **Bash 5.1+**, except `claude-plugin/skills/*/scripts/`, which must run on Bash 3.2.

## Path-scoped rules

| File | Area |
|---|---|
| `.claude/rules/shell.md` | `lib/`, `profile/`, `bin/`, `completions/`, `dotfiles/`, `set-up.sh` |
| `.claude/rules/skills.md` | `claude-plugin/`, `.claude-plugin/` |
| `.claude/rules/testing.md` | `test/`, `claude-plugin/skills/*/scripts/` |

A rules file loads only when a matching file is opened with the `Read` tool. Reading or changing files through Bash
(`cat`, `sed`, `grep`) does not load it. Before reading or changing files in an area, including before creating a new
file there and after `/compact`, check that its rules file is in context, and read it if not.

Put guidance for one area in its rules file, not in `CLAUDE.md`.

## Claude Code configuration

`claude-user/` holds user-scoped Claude Code config, symlinked into `~/.claude/` by `set-up.sh`:

- `claude-user/CLAUDE-USER.md` → `~/.claude/CLAUDE.md`
- `claude-user/settings.json` → `~/.claude/settings.json`

It is deliberately not named `.claude/`, so Claude Code does not also load these files as project-scoped config when working in this repo. For the same reason the global instructions file is not named `CLAUDE.md`, which Claude Code would auto-load from subfolders. The repo's `.claude/` holds project rules only (plus the untracked `settings.local.json`); user-scoped config stays in `claude-user/`.

`claude-plugin/` is the `sei` Claude Code plugin (`.claude-plugin/plugin.json` + `skills/<skill-name>/SKILL.md`), and `set-up.sh` symlinks `~/.claude/skills/sei` → `claude-plugin/`. Claude Code loads it as `sei@skills-dir`, and skills are invoked as `/sei:<skill-name>`. It is kept apart from `claude-user/` so that `settings.json` never sits at a plugin root.

## Testing

The repo's shell code is tested with [bats-core](https://github.com/bats-core/bats-core),
vendored as git submodules under `test/`. Initialize them once per clone:

```bash
git submodule update --init --recursive
```

Run the suite from the repo root with `make test`. It runs bats with `-j` when GNU `parallel` is on `PATH`, and
serially otherwise. `make test TESTS=test/<file>.sh` runs one file. It prints only failures, skips and a final count;
`make test VERBOSE=1` lists every test.

New or changed skill scripts, and changes to `set-up.sh` or to any other code that already has tests in `test/`, must
come with tests in `test/`.

Agents may run the suite without asking — it is local-only (`gh` is stubbed, no network) — and should do so after
changing any code that has tests, or a test, reporting failures verbatim. Use `make test`. Do not pipe it through `tail`,
`grep` or similar: the output is already short, and a pipe hides the exit code. If `test/bats/` is empty, run
`git submodule update --init --recursive` first.

### Interactive checks

The bats suite fakes `fzf` and other interactive tools. When a change affects real terminal behavior (key bindings, `fzf`
pickers, prompts, completion), also check it in a real terminal with the `rex` skill, not a hand-written pseudo-terminal
script. Use an unfocused tab and a throwaway folder, and close the tab afterwards. `rex send` passes raw bytes through,
so it can also send mouse clicks as escape sequences. Never use Rex in the bats suite: CI does not have it. If Rex is
unavailable, list the checks for the user to run.
