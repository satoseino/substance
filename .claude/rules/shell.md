---
paths:
  - "lib/**"
  - "profile/**"
  - "bin/**"
  - "completions/**"
  - "dotfiles/**"
  - "set-up.sh"
---

# Shell code rules

Bash features that older versions lack (e.g. `mapfile`, `compgen -V`, extended globs, `@(...)` patterns) are fair game
in the files these rules cover.

## Shell init architecture

`dotfiles/.bashrc` is the entry point. It sets `$SEI_SUBSTANCE_DIR` first, then sources `lib/it-shell.sh` and immediately calls `sei::bash_init` (which sets up PATH, completion, and man pager). It then sources the remaining interactive lib files and, as its very last line, calls `sei::bash_post_init`, which resolves the current environment prefix (via `hostname`) and sources the matching `profile/<prefix>.bashrc`. That call must stay last, so the profile runs after, and may override, everything `dotfiles/.bashrc` loads.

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

- Declare lib-to-lib dependencies by sourcing directly, using a path relative to the file's own disk location (the `readlink -f "${BASH_SOURCE[0]}"` pattern). Never rely on load order.
- May not access env vars set by other lib functions _at source time_. `$SEI_SUBSTANCE_DIR` is the one exception — it is a bootstrap var set by `dotfiles/.bashrc` before any lib is sourced.
- For platform, host, and user detection, call `$(uname -s)`, `$(hostname)`, `$(whoami)` inline. Do not introduce cached `SEI_*` vars for these. (`SEI_SHELL_INIT` is a session-state flag, not a cache — do not confuse the two.)
- Non-`utils.sh` lib files are for interactive shell use only and may be sourced only by `dotfiles/.bashrc` or `profile/` files — never by scripts.

### profile/ files

- Source lib files using `$SEI_SUBSTANCE_DIR`-relative paths (`$SEI_SUBSTANCE_DIR` is guaranteed present by the time any profile file is sourced).
- May source any lib file from `lib/`.

## Help text

The help text of every `bin/` script (`-h`) and every public function in a `lib/` module **must** use a quoted heredoc
(`cat <<'EOF'`), never an unquoted one (`cat <<EOF`). The `acmd` preview finds the help range with
`_sei_acmd::find_eof_range` (`lib/acmd.sh`), which searches for the literal `<<'EOF'`. An unquoted heredoc is not
detected, and the preview falls back to a 5-line stub.

## Adding a complex interactive shell function

When an interactive shell function is non-trivial (needs its own completion, keybindings, or private helpers), give it its own `lib/<name>.sh` module instead of putting it in `lib/commands.sh`:

1. Create `lib/<name>.sh`, starting with the double-loading guard.
2. Source `lib/utils.sh` using the `readlink -f "${BASH_SOURCE[0]}"` relative path pattern. If the module depends on another lib file (e.g., `lib/it-shell.sh`), source it the same way — explicit, never implicit.
3. Define the public function, any `_sei_<name>::` private helpers, and the bash completion function + `complete` registration inline in the file.
4. Write the public function's help text as described in "Help text".
5. Append the function name to `_sei_commands_list` so it appears in `acmd -l`.
6. Add `source "$SEI_SUBSTANCE_DIR/lib/<name>.sh"` to `dotfiles/.bashrc` if the function is needed in all environments, or to the relevant `profile/<prefix>.bashrc` if it is env-specific.
7. Run `acmd -d` to invalidate the cache; the next `acmd -l` or `acmd -p` invocation will rebuild it.

## Adding a new script to `bin/`

Every `bin/` script must follow this standard structure (required for `acmd` preview to work; see also "Help text"):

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
- The entry-point guard must call `main "$@"`, not bare `main`.

Steps to add a new script:

1. Create the executable in `bin/<name>` using the structure above.
2. Add a matching bash completion file in `completions/<name>`. Skip it for scripts that only run as pre-commit hooks
   (`check-no-rex-hook`).
3. Run `./set-up.sh` — it symlinks everything in `bin/` into `~/.local/bin` automatically.
4. Run `date > .keep` and commit the result. The `shell-cmd-on-change` pre-commit hook watches `.keep`; when other clones pull this commit, their `post-merge` hook will detect the change and automatically run `./set-up.sh` to pick up the new script.
5. Run `acmd -d` to invalidate the cache.
