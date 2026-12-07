#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"
load "test_helper/git_repo"

setup() {
  # bin/ scripts target Bash 5.1 and are not skill scripts.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  SCRIPT="$SUBSTANCE_DIR/bin/nvim-claudecode-osc-check"

  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/data"
  unset NVIM_APPNAME
  CHECKOUT="$XDG_DATA_HOME/nvim/lazy/claudecode.nvim"
  export SEI_NVIM_LOCK_FILE="$BATS_TEST_TMPDIR/lazy-lock.json"

  repo_init "$CHECKOUT"
  mkdir -p lua/claudecode
  echo 'vim.fn.chansend(job, data)' >lua/claudecode/x.lua
  commit_all clean
}

# _add_file PATH CONTENT
# Commit PATH in the checkout and pin the new HEAD in the lock file.
_add_file() {
  mkdir -p "$(dirname "$CHECKOUT/$1")"
  printf '%s\n' "$2" >"$CHECKOUT/$1"
  (cd "$CHECKOUT" && commit_all "add $1")
  _pin "$(git -C "$CHECKOUT" rev-parse HEAD)"
}

_pin() {
  jq -n --arg c "$1" '{"claudecode.nvim": {branch: "main", commit: $c}}' >"$SEI_NVIM_LOCK_FILE"
}

_pin_head() {
  _pin "$(git -C "$CHECKOUT" rev-parse HEAD)"
}

# _assert_flags LINE: a checkout whose lua/ file holds LINE fails, naming file:line.
_assert_flags() {
  _add_file lua/claudecode/y.lua "$1"

  run "$SCRIPT"
  assert_failure
  assert_output --partial "$CHECKOUT/lua/claudecode/y.lua:1:"
}

passes_on_clean_checkout() { #@test
  _pin_head

  run "$SCRIPT"
  assert_success
  assert_output "claudecode.nvim $(git -C "$CHECKOUT" rev-parse --short=7 HEAD): no terminal-sequence handling found."
}

fails_on_term_request() { #@test
  _add_file lua/claudecode/y.lua 'vim.api.nvim_create_autocmd("TermRequest", {})'

  run "$SCRIPT"
  assert_failure
  assert_output --partial "$CHECKOUT/lua/claudecode/y.lua:1:"
  assert_output --partial "$(git -C "$CHECKOUT" rev-parse HEAD)"
}

fails_on_nvim_ui_send() { #@test
  _assert_flags 'vim.api.nvim_ui_send(seq)'
}

fails_on_osc52_provider() { #@test
  _assert_flags 'vim.g.clipboard = vim.ui.clipboard.osc52'
}

fails_on_osc52_literal() { #@test
  _assert_flags 'local prefix = "\027]52;c;"'
}

fails_on_osc7501_literal() { #@test
  _assert_flags "local prefix = '\\x1b]7501;'"
}

fails_on_plugin_folder() { #@test
  _add_file plugin/claudecode.lua 'vim.api.nvim_create_autocmd("TermRequest", {})'

  run "$SCRIPT"
  assert_failure
  assert_output --partial "$CHECKOUT/plugin/claudecode.lua:1:"
}

ignores_readme() { #@test
  _add_file README.md 'Handles TermRequest and nvim_ui_send.'

  run "$SCRIPT"
  assert_success
}

ignores_tests_folder() { #@test
  _add_file tests/x_spec.lua 'vim.api.nvim_create_autocmd("TermRequest", {})'

  run "$SCRIPT"
  assert_success
}

fails_when_nothing_to_scan() { #@test
  (cd "$CHECKOUT" && git rm -rq lua && commit_all "drop lua")
  _pin_head

  run "$SCRIPT"
  assert_failure
  assert_output --partial "$CHECKOUT has neither lua/ nor plugin/, so nothing was scanned."
  refute_output --partial "no terminal-sequence handling found"
}

fails_when_head_differs_from_lock() { #@test
  local pinned=0123456789abcdef0123456789abcdef01234567
  _pin "$pinned"

  run "$SCRIPT"
  assert_failure
  assert_output --partial "$pinned"
  assert_output --partial "$(git -C "$CHECKOUT" rev-parse HEAD)"
  assert_output --partial "Lazy! restore"
}

fails_when_checkout_missing() { #@test
  _pin_head
  rm -rf "$CHECKOUT"

  run "$SCRIPT"
  assert_failure
  assert_output --partial "is not a git checkout"
  assert_output --partial "nvim --headless '+Lazy! restore' +qa"
}

fails_without_lock_entry() { #@test
  echo '{"lazy.nvim": {"branch": "main", "commit": "abc"}}' >"$SEI_NVIM_LOCK_FILE"

  run "$SCRIPT"
  assert_failure
  assert_output --partial "has no claudecode.nvim commit"
}

fails_on_unreadable_lock() { #@test
  rm -f "$SEI_NVIM_LOCK_FILE"

  run "$SCRIPT"
  assert_failure
  assert_output --partial "Failed to read $SEI_NVIM_LOCK_FILE"
}

prints_help() { #@test
  run "$SCRIPT" -h
  assert_success
  assert_line --index 0 "Usage: nvim-claudecode-osc-check [-h]"
}
