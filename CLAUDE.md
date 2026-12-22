# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles and Claude Code skills for AI-assisted work.

- Everything except `claude-plugin/` is the author's own (shell config, NeoVim, `bin/`, `lib/`, `profile/`,
  `claude-user/`) and is not designed for reuse by others.
- `claude-plugin/` is the public `sei` plugin. It is published through the repo-root `.claude-plugin/marketplace.json`.
  Changes there must not depend on anything outside `claude-plugin/`: marketplace installs copy only the plugin folder.
  Its scripts must stay Bash 3.2-compatible (see "Shell version").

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

`pre-commit` is configured in `.pre-commit-config.yaml` with six hooks:
- **gelato** — secret scanning on every commit.
- **shellcheck** and **shfmt** (`shfmt -w -i 2`) — lint and format the shell files on every commit.
- **check-no-rex-hook** — runs `bin/check-no-rex-hook` when `claude-user/settings.json` changes, so Rex's SessionStart
  hook is never committed.
- **shell-cmd-on-change** `set-up` — automatically re-runs `set-up.sh` on `post-merge` when `.keep` changes.
- **shell-cmd-on-change** `nvim-lazy-restore` — runs `nvim --headless '+Lazy! restore' +qa` on `post-merge` when
  `nvim/lazy-lock.json` changes.

### Resolving gelato findings

When `gelato` flags a string that is not a secret (typically a long path in a test), do not rewrite the code to dodge it.
Add the finding's signature to `exclude-signatures` in `gelato.toml`, with a `reason`:

```toml
{signature = "<signature from the report>", reason = "file path in set-up.sh test is not credential"},
```

Prefer this narrowest entry. Reach for `exclude-entropy-patterns` only when one pattern recurs across many lines, as with the
`$SEI_SUBSTANCE_DIR/lib/*.sh` source paths. Never put the matched string itself in the file. If it is a real secret,
remove it and rotate it instead. `gelato pre-commit --help` covers the options.

## Shell version

All shell code targets **Bash 5.1+**. Features unavailable in older Bash (e.g. `mapfile`, `compgen -V`, extended globs, `@(...)` patterns) are fair game.

The exception is `claude-plugin/skills/*/scripts/`. These ship to other users and must run on Bash 3.2 (stock macOS
`/bin/bash`), so they avoid `mapfile`/`readarray`, associative arrays, namerefs (`local -n`), `${var,,}`/`${var^^}`,
negative array indices, and empty-array expansion under `set -u`. Verify on macOS with
`SEI_TEST_SCRIPT_BASH=/bin/bash make test`.

## Shell init architecture

`dotfiles/.bashrc` is the entry point. It sets `$SEI_SUBSTANCE_DIR` first, then sources `lib/it-shell.sh` and immediately calls `sei::bash_init` (which sets up PATH, fnm, completion, and man pager). It then sources the remaining interactive lib files and, as its very last line, calls `sei::bash_post_init`, which resolves the current environment prefix (via `hostname`) and sources the matching `profile/<prefix>.bashrc`. That call must stay last, so the profile runs after, and may override, everything `dotfiles/.bashrc` loads.

`$SEI_SUBSTANCE_DIR` is the canonical env var pointing to the repo root; use it instead of hard-coding the path anywhere.

## Shell utility conventions

### Double-loading guard

Every sourced `.sh` module in `lib/` must open with a guard that prevents re-sourcing:

```bash
if [[ -n "${_sei_module_set_<name>+x}" ]]; then
  return
fi
_sei_module_set_<name>=1
```

`<name>` is the module's filename stem with hyphens replaced by underscores (e.g. `it-shell.sh` → `it_shell`). The `+x` form tests for the variable being set without treating an empty value as unset.

`profile/` files do not use this guard — they are sourced for their side effects, and idempotency is provided by the guards in the lib files they source.

### Function namespacing

| Scope | Convention | Example |
|---|---|---|
| User-facing interactive commands | Plain hyphenated name | `acmd`, `subp` |
| Shared internal helpers (cross-module) | `sei::` prefix | `sei::log_info`, `sei::bash_post_init` |
| Module-private helpers | `_sei_<module>::` prefix | `_sei_it_shell::prompt` |

The `_sei_<module>::` prefix applies to all bash functions that must not leak into the global namespace — including completion handlers and their helpers in `completions/` files, not just private helpers inside sourced `.sh` modules. `<module>` is always the filename stem with hyphens replaced by underscores. Local names after `::` also use underscores (e.g. `_sei_keyring_aws::only_missing_arg`, not `only-missing-arg`).

Never define bare helper functions without a namespace for the interactive shell — they pollute its function namespace.

### Environment variable naming

All exported env vars use the `SEI_` prefix (e.g. `SEI_SUBSTANCE_DIR`, `SEI_SHELL_INIT`). Guard vars use the `_sei_module_set_` prefix and are intentionally not exported.

## lib/ and profile/ file rules

### lib/ files

- Must have a module-load guard.
- Declare lib-to-lib dependencies by sourcing directly, using a path relative to the file's own disk location (the `readlink -f "${BASH_SOURCE[0]}"` pattern). Never rely on load order.
- May not access env vars set by other lib functions _at source time_. `$SEI_SUBSTANCE_DIR` is the one exception — it is a bootstrap var set by `dotfiles/.bashrc` before any lib is sourced.
- For platform, host, and user detection, call `$(uname -s)`, `$(hostname)`, `$(whoami)` inline. Do not introduce cached `SEI_*` vars for these. (`SEI_SHELL_INIT` is a session-state flag, not a cache — do not confuse the two.)
- Non-`utils.sh` lib files are for interactive shell use only and may be sourced only by `dotfiles/.bashrc` or `profile/` files — never by scripts.
- Bash keeps one `EXIT` trap per shell. In the interactive shell it is `_sei_it_shell::on_exit` (in `lib/it-shell.sh`),
  which `sei::bash_init` registers and which removes that shell's fnm multishell symlink. Never set another
  `trap … EXIT` in code the interactive shell runs (`lib/`, `profile/`, `dotfiles/`): it silently replaces that one. To
  add exit-time work, call it from `_sei_it_shell::on_exit`. `bin/` scripts run in their own process and may set their
  own `EXIT` traps.

### profile/ files

- No module-load guard — idempotency comes from the guards inside the lib files they source.
- Source lib files using `$SEI_SUBSTANCE_DIR`-relative paths (`$SEI_SUBSTANCE_DIR` is guaranteed present by the time any profile file is sourced).
- May source any lib file from `lib/`.

## Adding a complex interactive shell function

When an interactive shell function is non-trivial (needs its own completion, keybindings, or private helpers), give it its own `lib/<name>.sh` module instead of putting it in `lib/commands.sh`:

1. Create `lib/<name>.sh` with the standard double-loading guard at the top.
2. Source `lib/utils.sh` using the `readlink -f "${BASH_SOURCE[0]}"` relative path pattern. If the module depends on another lib file (e.g., `lib/it-shell.sh`), source it the same way — explicit, never implicit.
3. Define the public function, any `_sei_<name>::` private helpers, and the bash completion function + `complete` registration inline in the file.
4. The public function's help text **must** use a quoted heredoc (`cat <<'EOF'`), never unquoted (`cat <<EOF`). The `acmd` preview system locates the help range by searching for the literal string `<<'EOF'`; an unquoted heredoc will not be detected and the preview falls back to a 5-line stub.
5. Append the function name to `_sei_commands_list` so it appears in `acmd -l`.
6. Add `source "$SEI_SUBSTANCE_DIR/lib/<name>.sh"` to `dotfiles/.bashrc` if the function is needed in all environments, or to the relevant `profile/<prefix>.bashrc` if it is env-specific.
7. Run `acmd -d` to invalidate the cache; the next `acmd -l` or `acmd -p` invocation will rebuild it.

## Adding a new script to `bin/`

Every `bin/` script must follow this standard structure (required for `acmd` preview to work):

```bash
#!/usr/bin/env bash

set -eu -o pipefail

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/../lib/utils.sh"

main() {
  if (($# > 0)) && [[ $1 == "-h" ]]; then
    cat <<'EOF'
Usage: <name> [-h] ...
...
EOF

    return 0
  fi

  # implementation
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
```

Key rules:
- Scripts may only source `lib/utils.sh` — no other lib file.
- The `-h` help block **must** use `cat <<'EOF'` (quoted), for the same `acmd` preview reason as above.
- The entry-point guard must call `main "$@"`, not bare `main`.

Steps to add a new script:

1. Create the executable in `bin/<name>` using the structure above.
2. Add a matching bash completion file in `completions/<name>`. Skip it for scripts that only run as pre-commit hooks
   (`check-no-rex-hook`).
3. Run `./set-up.sh` — it symlinks everything in `bin/` into `~/.local/bin` automatically.
4. Run `date > .keep` and commit the result. The `shell-cmd-on-change` pre-commit hook watches `.keep`; when other clones pull this commit, their `post-merge` hook will detect the change and automatically run `./set-up.sh` to pick up the new script.
5. Run `acmd -d` to invalidate the cache.

## Claude Code configuration

`claude-user/` holds user-scoped Claude Code config, symlinked into `~/.claude/` by `set-up.sh`:

- `claude-user/CLAUDE-USER.md` → `~/.claude/CLAUDE.md`
- `claude-user/settings.json` → `~/.claude/settings.json`

It is deliberately not named `.claude/`, so Claude Code does not also load these files as project-scoped config when working in this repo. For the same reason the global instructions file is not named `CLAUDE.md`, which Claude Code would auto-load from subfolders.

`claude-plugin/` is the `sei` Claude Code plugin (`.claude-plugin/plugin.json` + `skills/<skill-name>/SKILL.md`), and `set-up.sh` symlinks `~/.claude/skills/sei` → `claude-plugin/`. Claude Code loads it as `sei@skills-dir`, and skills are invoked as `/sei:<skill-name>`. It is kept apart from `claude-user/` so that `settings.json` never sits at a plugin root.

`.claude-plugin/marketplace.json` at the repo root lists the plugin. Its entry `name` must match `claude-plugin/.claude-plugin/plugin.json`'s `name`, and neither file sets `version`.

Skills live in `claude-plugin/skills/<skill-name>/SKILL.md`. Skill folder names and frontmatter `name` carry no prefix; the plugin supplies `sei:`. One skill refers to another by its qualified `sei:<skill-name>`. Each `SKILL.md` begins with YAML front matter (`name`, `description`, `allowed-tools`, etc.) followed by the instruction body.

A skill that declares `arguments` refers to them by bare name in its body (`` `focus_prompt` ``), never as `$name`.
Claude Code replaces every declared `$name` anywhere in the body with its value, and an omitted argument becomes an
empty string, so an optional argument would leave empty backticks in the instructions. Each declared argument appears
as `$name` exactly once, in a list right after the arguments table (as in `specs-review-loop/SKILL.md`):

```markdown
Values received for this invocation (an empty value means the argument was not given):

- focus_prompt: $focus_prompt
```

Commands and templates use a `<name>` placeholder plus an instruction to replace it with the value (e.g.
`preflight "<spec_path>"`). `test/plugin_manifest.sh` enforces this.

A long skill may move procedures into `references/<file>.md` next to its `SKILL.md`, which lists each file as
`${CLAUDE_SKILL_DIR}/references/<file>.md` (as in `pr-review/SKILL.md`). Claude Code substitutes nothing in those files:
`${CLAUDE_SKILL_DIR}` and `$ARGUMENTS` stay literal, and `CLAUDE_SKILL_DIR` is not set in the `Bash` tool's environment.
Script commands therefore stay in `SKILL.md`, and a reference file names a script without its path.
`test/plugin_manifest.sh` enforces this too.

## Testing

The repo's shell code is tested with [bats-core](https://github.com/bats-core/bats-core),
vendored as git submodules under `test/`. Initialize them once per clone:

```bash
git submodule update --init --recursive
```

Run the suite from the repo root with `make test`. It runs bats with `-j` when GNU `parallel` is on `PATH`, and
serially otherwise. `make test TESTS=test/<file>.sh` runs one file.

`-j` also runs the tests within each file in parallel. That is safe because every test keeps its state in its own
`$BATS_TEST_TMPDIR` (repos, fake `gh`, `TMPDIR`, and `HOME` where a test needs one). New tests must keep it that way:
no fixed paths, no state shared across tests, no `setup_file`. CI runs the suite serially and needs no `parallel`.

Conventions:

- Test files live flat in `test/*.sh`. Never run bats with `-r`: with `BATS_FILE_EXTENSION=sh` it would pick up `*.sh`
  files inside the bats submodule. Helper files use the `.bash` extension so they are never collected as tests.
- A skill script's tests go in `<skill-prefix>_<script>.sh` (e.g. `pr_review_verify_sha.sh`) and build script paths from
  `$SKILLS_DIR` (set by `test/setup_suite.bash`), e.g. `"$SKILLS_DIR/pr-review/scripts/verify-sha"`.
- Every other test file is named after what it tests and builds any repo paths from `$SUBSTANCE_DIR`:
  - `set_up.sh`: `set-up.sh`. It pins the prefix with a fake `hostname` and must keep `pre-commit` off `PATH` via
    `use_path_without_gh`, so it never touches `.git/hooks`.
  - `plugin_manifest.sh`: the marketplace and plugin manifests (with `jq`), that each skill's frontmatter `name`
    matches its folder, that each declared skill argument appears as `$name` only in its "Values received" list, that
    no `references/*.md` file contains `CLAUDE_SKILL_DIR`, `$ARGUMENTS` or `scripts/`, and that each skill's reference
    files and the links to them in its `SKILL.md` match.
  - `harness.sh`: the test helpers themselves (e.g. the fake `gh`).
  - `it_shell_fnm.sh`: the fnm symlink cleanup in `lib/it-shell.sh`, with a fake `fnm`.
  - `wdocs.sh`: `wdocs new`, `wdocs server` and `wdocs open`, with fake `fzf`, `toolkit-serve-md`, `lsof`, `rex` and
    browser commands. Close fd 3 (`3>&-`) for any command that starts a fake server, or bats waits for the server to exit.
  - `rex_tree.sh`: `bin/rex-tree`, with a fake `rex` that serves JSON files.
  - `nvim_rex.sh`: the Rex clipboard forwarding in `nvim/lua/configs/rex.lua`, run as headless `nvim --clean -l` cases from
    `test/nvim/rex_cases.lua` (one `#@test` per case). Skips without Neovim 0.12+, or fails instead when
    `SEI_REQUIRE_NVIM=1`. CI installs Neovim and sets `SEI_REQUIRE_NVIM=1` in `bats-test` only.
- Mark each test with the inline marker: `name() { #@test`.
- Every test file runs `load "test_helper/common"`, and its `setup()` calls `common_setup` first (points `TMPDIR` at the
  per-test temp dir).
- Stub `gh` with `use_fake_gh` and `fake_gh_respond KEY STDOUT [EXIT [STDERR]]`; use `use_path_without_gh [TOOL...]` to
  simulate `gh` not being installed. It leaves only the tools in `NO_GH_TOOLS` (in `test/test_helper/common.bash`) plus
  any `TOOL`s on `PATH`. When a skill script starts using a new external command, add it to `NO_GH_TOOLS`. Tests must
  never invoke the real `gh` or touch the network.
- Set `SEI_TEST_SCRIPT_BASH` to a bash binary (e.g. `/bin/bash`) to run the scripts under test on it; `common_setup`
  puts a `bash` symlink to it first on `PATH`, while bats and the helpers stay on the suite's Bash. The
  `bats-test-bash32` CI job runs the suite this way on macOS.
- Tests of code that targets Bash 5.1 (`set-up.sh`, `lib/`) unset `SEI_TEST_SCRIPT_BASH`. Tests of code that writes
  under `$HOME` point `HOME` at the per-test dir, so they never touch the real one.

New or changed skill scripts, and changes to `set-up.sh` or to any other code that already has tests in `test/`, must
come with tests in `test/`.

Agents may run the suite without asking — it is local-only (`gh` is stubbed, no network) — and should do so after
changing any code that has tests, or a test, reporting failures verbatim. Use `make test`. If `test/bats/` is empty,
run `git submodule update --init --recursive` first.
