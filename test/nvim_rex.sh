#!/usr/bin/env bash
# shellcheck disable=SC2154

# The Rex clipboard forwarding in nvim/lua/configs/rex.lua, run as headless
# `nvim --clean -l` cases from test/nvim/rex_cases.lua.

load "test_helper/common"

setup() {
  # Neovim config is not a skill script.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  CASES="$SUBSTANCE_DIR/test/nvim/rex_cases.lua"

  # Keep Neovim's shada, logs and swap files per test.
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config"
  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/data"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

  # nvim_ui_send is 0.12+. stderr stays out of the comparison, so a warning does not count as
  # "not 0.12+", but is reported if the probe goes wrong.
  local reason="" has_012 probe_err="$BATS_TEST_TMPDIR/nvim-probe.err"
  if ! command -v nvim >/dev/null; then
    reason="nvim is not on PATH"
  elif ! has_012=$(nvim --clean -l <(echo 'io.write(vim.fn.has("nvim-0.12"))') 2>"$probe_err"); then
    reason="the Neovim version probe failed: $(<"$probe_err")"
  elif [[ $has_012 != 1 ]]; then
    local err
    err=$(<"$probe_err")
    reason="needs Neovim 0.12+ (probe printed ${has_012@Q}, stderr ${err@Q})"
  fi
  if [[ -n $reason ]]; then
    # CI's bats-test job installs Neovim to catch releases that break the Rex handler, so a
    # skip there would silently turn that check off.
    if [[ ${SEI_REQUIRE_NVIM:-} == 1 ]]; then
      fail "SEI_REQUIRE_NVIM=1, but $reason"
    fi
    skip "$reason"
  fi
}

_run_case() {
  run nvim --clean -l "$CASES" "$1"
  assert_success
}

yank_word() { #@test
  _run_case yank_word
}

yank_line() { #@test
  _run_case yank_line
}

yank_named_register_ignored() { #@test
  _run_case yank_named_register_ignored
}

delete_line() { #@test
  _run_case delete_line
}

change_word() { #@test
  _run_case change_word
}

delete_char() { #@test
  _run_case delete_char
}

copy_text() { #@test
  _run_case copy_text
}

terminal_osc52_write_forwarded() { #@test
  _run_case terminal_osc52_write_forwarded
}

terminal_osc52_read_not_forwarded() { #@test
  _run_case terminal_osc52_read_not_forwarded
}

setup_twice_one_handler() { #@test
  _run_case setup_twice_one_handler
}
