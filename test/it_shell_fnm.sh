#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # lib/it-shell.sh targets Bash 5.1 and is not a skill script, so never run it
  # on the Bash 3.2 that SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")

  # Never touch the developer's real home directory or fnm links, and start
  # like a top-level shell: nothing inherited from the shell running bats.
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  unset FNM_MULTISHELL_PATH SEI_SHELL_INIT XDG_RUNTIME_DIR FAKE_FNM_FAIL

  _install_fake_fnm
}

# A stand-in for `fnm env --use-on-cd --shell bash`. Like fnm, it creates a
# fresh <pid>_<n> symlink under $XDG_RUNTIME_DIR/fnm_multishells (or
# $HOME/.local/state/fnm_multishells) and prints the exports to eval. It fails
# without output when FAKE_FNM_FAIL is set.
_install_fake_fnm() {
  local bin="$BATS_TEST_TMPDIR/fake-fnm-bin"
  mkdir -p "$bin" "$BATS_TEST_TMPDIR/node"
  cat >"$bin/fnm" <<EOF
#!/usr/bin/env bash
if [[ -n "\${FAKE_FNM_FAIL:-}" ]]; then
  exit 1
fi
dir="\${XDG_RUNTIME_DIR:-\$HOME/.local/state}/fnm_multishells"
counter="$BATS_TEST_TMPDIR/fake-fnm-counter"
n=\$((\$(cat "\$counter" 2>/dev/null || echo 0) + 1))
echo "\$n" >"\$counter"
mkdir -p "\$dir"
ln -s "$BATS_TEST_TMPDIR/node" "\$dir/\$\$_\$n"
echo "export FNM_MULTISHELL_PATH=\"\$dir/\$\$_\$n\""
echo "export PATH=\"\$dir/\$\$_\$n/bin:\\\$PATH\""
EOF
  chmod +x "$bin/fnm"
  export PATH="$bin:$PATH"
}

# run_shell SCRIPT: run SCRIPT in a new bash that has sourced lib/it-shell.sh
# and registered its EXIT trap, as sei::bash_init does.
run_shell() {
  run bash -c "SEI_SUBSTANCE_DIR='$SUBSTANCE_DIR'; source \"\$SEI_SUBSTANCE_DIR/lib/it-shell.sh\"; _sei_it_shell::set_exit_trap; $1"
}

# assert_link_state LINK y|n
assert_link_state() {
  if [[ $2 == y && ! -L $1 ]]; then
    fail "expected symlink to exist: $1"
  elif [[ $2 == n && -L $1 ]]; then
    fail "expected symlink to be removed: $1"
  fi
}

# Print the symlink path and whether it exists, as "<path> <y|n>". The shell
# under test expands it, hence the single quotes.
# shellcheck disable=SC2016
LINK_STATE='printf "%s %s\n" "$FNM_MULTISHELL_PATH" "$([[ -L $FNM_MULTISHELL_PATH ]] && echo y || echo n)"'

remove_link_on_exit() { #@test
  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE"

  assert_success
  assert_output --regexp "^$HOME/.local/state/fnm_multishells/[0-9]+_1 y$"
  assert_link_state "${output% *}" n
}

remove_link_on_sighup() { #@test
  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE; kill -HUP \$\$"

  assert_output --regexp "_1 y$"
  assert_link_state "${output% *}" n
}

keep_link_on_sigkill() { #@test
  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE; kill -KILL \$\$"

  assert_output --regexp "_1 y$"
  # Nothing runs on SIGKILL; .bash_logout's age-based sweep is the backstop.
  assert_link_state "${output% *}" y
}

register_exit_trap() { #@test
  run_shell "_sei_it_shell::activate_fnm; trap -p EXIT"

  assert_success
  assert_output "trap -- '_sei_it_shell::on_exit' EXIT"
}

bash_init_registers_exit_trap_before_fnm() { #@test
  # Registering the trap must not depend on fnm succeeding, so sei::bash_init
  # does it before _sei_it_shell::activate_fnm.
  run bash -c "source '$SUBSTANCE_DIR/lib/it-shell.sh'; declare -f sei::bash_init"

  assert_success
  assert_output --regexp "_sei_it_shell::set_exit_trap;.*_sei_it_shell::activate_fnm;"
}

child_shell_removes_only_its_own_link() { #@test
  local child="bash -c 'source \"\$SEI_SUBSTANCE_DIR/lib/it-shell.sh\"; _sei_it_shell::set_exit_trap; _sei_it_shell::activate_fnm; $LINK_STATE'"

  # SEI_SUBSTANCE_DIR is exported for the child, as dotfiles/.bashrc does.
  run_shell "export SEI_SUBSTANCE_DIR; _sei_it_shell::activate_fnm; $LINK_STATE; $child; $LINK_STATE"

  assert_success
  assert_line --index 0 --regexp "_1 y$"
  assert_line --index 1 --regexp "_2 y$"
  # The parent's link survived the child's exit; the child's did not.
  assert_line --index 2 "${lines[0]}"
  assert_link_state "${lines[1]% *}" n
  assert_link_state "${lines[0]% *}" n
}

child_shell_keeps_inherited_link_when_fnm_fails() { #@test
  local child="FAKE_FNM_FAIL=1 bash -c 'source \"\$SEI_SUBSTANCE_DIR/lib/it-shell.sh\"; _sei_it_shell::set_exit_trap; _sei_it_shell::activate_fnm; $LINK_STATE'"

  run_shell "export SEI_SUBSTANCE_DIR; _sei_it_shell::activate_fnm; $LINK_STATE; $child; $LINK_STATE"

  assert_success
  assert_line --index 0 --regexp "_1 y$"
  # The child still points at the inherited link, and leaves it alone on exit.
  assert_line --index 1 "${lines[0]}"
  assert_line --index 2 "${lines[0]}"
}

no_link_recorded_when_fnm_fails() { #@test
  export FAKE_FNM_FAIL=1

  run_shell "_sei_it_shell::activate_fnm; echo \"link=\${_sei_it_shell_fnm_link-unset}\""

  # The EXIT trap still runs, as a no-op.
  assert_success
  assert_output "link=unset"
}

reinit_removes_previous_link() { #@test
  # The second call is a re-init, as when .bashrc is re-sourced in the same
  # shell; _sei_it_shell::set_path has exported SEI_SHELL_INIT by then.
  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE; SEI_SHELL_INIT=1; _sei_it_shell::activate_fnm; $LINK_STATE; echo \"\$PATH\""

  assert_success
  assert_line --index 0 --regexp "_1 y$"
  assert_line --index 1 --regexp "_2 y$"
  assert_link_state "${lines[0]% *}" n
  assert_link_state "${lines[1]% *}" n
  # Only the new link is left on PATH.
  refute_line --index 2 --partial "${lines[0]% *}"
  assert_line --index 2 --partial "${lines[1]% *}"
}

remove_only_fnm_multishell_symlinks() { #@test
  local other="$BATS_TEST_TMPDIR/elsewhere/1_2" not_link="$HOME/.local/state/fnm_multishells/3_4"
  mkdir -p "${other%/*}" "${not_link%/*}"
  ln -s "$BATS_TEST_TMPDIR/node" "$other"
  touch "$not_link"

  run_shell "_sei_it_shell_fnm_link='$other'; _sei_it_shell::remove_fnm_link; _sei_it_shell_fnm_link='$not_link'; _sei_it_shell::remove_fnm_link"

  assert_success
  assert_link_state "$other" y
  [[ -f $not_link ]] || fail "regular file was removed: $not_link"
}

use_writable_xdg_runtime_dir() { #@test
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
  mkdir -p "$XDG_RUNTIME_DIR"

  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE"

  assert_success
  assert_output --regexp "^$XDG_RUNTIME_DIR/fnm_multishells/[0-9]+_1 y$"
  assert_link_state "${output% *}" n
}

fall_back_to_home_when_xdg_runtime_dir_is_missing() { #@test
  # As on WSL when no login session was created: the var is set, the dir is not there.
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/missing"

  run_shell "_sei_it_shell::activate_fnm; $LINK_STATE"

  assert_success
  assert_output --regexp "^$HOME/.local/state/fnm_multishells/[0-9]+_1 y$"
  assert_link_state "${output% *}" n
}
