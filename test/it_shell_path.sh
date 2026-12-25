#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2154

load "test_helper/common"

setup() {
  # lib/it-shell.sh targets Bash 5.1 and is not a skill script, so never run it
  # on the Bash 3.2 that SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")

  # Never touch the developer's real home directory, and start like a top-level
  # shell: nothing inherited from the shell running bats.
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  unset SEI_SHELL_INIT FNM_MULTISHELL_PATH

  NODE_BIN="$HOME/.local/share/fnm/aliases/default/bin"
}

# run_shell SCRIPT: run SCRIPT in a new bash that has sourced lib/it-shell.sh.
# SEI_SUBSTANCE_DIR is exported for child shells, as dotfiles/.bashrc does.
run_shell() {
  run bash -c "export SEI_SUBSTANCE_DIR='$SUBSTANCE_DIR'; source \"\$SEI_SUBSTANCE_DIR/lib/it-shell.sh\"; $1"
}

default_node_is_first_on_path() { #@test
  run_shell '_sei_it_shell::set_path; echo "${PATH%%:*}"'

  assert_success
  assert_output "$NODE_BIN"
}

node_resolves_to_default_version() { #@test
  mkdir -p "$NODE_BIN"
  printf '#!/usr/bin/env bash\n' >"$NODE_BIN/node"
  chmod +x "$NODE_BIN/node"

  run_shell '_sei_it_shell::set_path; command -v node'

  assert_success
  assert_output "$NODE_BIN/node"
}

child_shell_does_not_duplicate_entry() { #@test
  local child='source "$SEI_SUBSTANCE_DIR/lib/it-shell.sh"; _sei_it_shell::set_path; tr ":" "\n" <<<"$PATH"'

  run_shell "_sei_it_shell::set_path; bash -c '$child'"

  assert_success
  assert_equal "$(grep -cxF "$NODE_BIN" <<<"$output")" 1
}

bash_init_does_not_activate_fnm() { #@test
  local calls="$BATS_TEST_TMPDIR/fnm-calls"

  # The fake fnm is a function, not an executable on PATH: set_path prepends
  # Homebrew's directory, so the real fnm would run instead of the executable.
  # The two overridden steps need tools that CI may not have. Without
  # expand_aliases, which is off in a non-interactive shell, `type -t` ignores
  # aliases and the cd check could never fail.
  run_shell "
    shopt -s expand_aliases
    fnm() { echo \"\$*\" >>'$calls'; }
    _sei_it_shell::enable_completion() { :; }
    _sei_it_shell::shell_integration() { :; }
    sei::bash_init
    echo \"cd=\$(type -t cd)\"
    echo \"trap=\$(trap -p EXIT)\"
    echo \"link=\${FNM_MULTISHELL_PATH-unset}\"
  "

  assert_success
  assert_line --index 0 'cd=builtin'
  assert_line --index 1 'trap='
  assert_line --index 2 'link=unset'
  [[ ! -e $calls ]] || fail "fnm was called: $(<"$calls")"
}
