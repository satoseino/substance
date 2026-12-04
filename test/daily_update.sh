#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # lib/daily-update.sh targets Bash 5.1 and is not a skill script, so never
  # run it on the Bash 3.2 that SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  LIB="$SUBSTANCE_DIR/lib/daily-update.sh"

  # The stamp lives under SEI_SUBSTANCE_DIR, so point it at the per-test dir.
  export FAKE_SUBSTANCE_DIR="$BATS_TEST_TMPDIR/substance"
  STAMP="$FAKE_SUBSTANCE_DIR/_cache/daily-update.stamp"
  mkdir -p "$FAKE_SUBSTANCE_DIR"

  export FAKE_LOG="$BATS_TEST_TMPDIR/calls.log"
  : >"$FAKE_LOG"

  # Start like a plain shell outside any quick terminal.
  unset GHOSTTY_QUICK_TERMINAL REX_BLOCK FAKE_REX_LABEL FAKE_REX_FAIL
  export TERM_PROGRAM=test

  _install_fakes
}

# Stand-ins for the commands the update runs. Each logs its arguments.
# `rex session inspect --json` prints a session labelled $FAKE_REX_LABEL, or
# fails without output when FAKE_REX_FAIL is set.
_install_fakes() {
  local bin="$BATS_TEST_TMPDIR/fake-bin"
  mkdir -p "$bin"

  cat >"$bin/rex" <<'EOF'
#!/usr/bin/env bash
echo "rex $*" >>"$FAKE_LOG"
[[ -z "${FAKE_REX_FAIL:-}" ]] || exit 1
printf '{"session_id":"s-1","label":"%s"}\n' "${FAKE_REX_LABEL:-dawn-steppe}"
EOF

  cat >"$bin/git" <<'EOF'
#!/usr/bin/env bash
echo "git $*" >>"$FAKE_LOG"
case "$*" in
*symbolic-ref*) echo main ;;
*rev-parse*) echo abc123 ;;
esac
EOF

  local tool
  for tool in claude brew; do
    # shellcheck disable=SC2016
    printf '#!/usr/bin/env bash\necho "%s $*" >>"$FAKE_LOG"\n' "$tool" >"$bin/$tool"
  done

  chmod +x "$bin"/*
  export PATH="$bin:$PATH"
}

# in_quick_terminal: run the predicate in a fresh bash.
in_quick_terminal() {
  run bash -c "source '$LIB'; _sei_daily_update::in_quick_terminal"
}

# run_top_level_shell: run the daily update in a top-level interactive shell
# (SHLVL becomes 1), answering "n" to the brew upgrade prompt.
run_top_level_shell() {
  run --separate-stderr env SHLVL=0 bash --norc --noprofile -i -c \
    "SEI_SUBSTANCE_DIR='$FAKE_SUBSTANCE_DIR'; source '$LIB'; _sei_daily_update::run" <<<"n"
}

ghostty_quick_terminal_skips_rex() { #@test
  export GHOSTTY_QUICK_TERMINAL=1

  in_quick_terminal

  assert_success
  assert_equal "$(cat "$FAKE_LOG")" ""
}

other_terminal_skips_rex() { #@test
  export REX_BLOCK=block:1

  in_quick_terminal

  assert_failure
  assert_equal "$(cat "$FAKE_LOG")" ""
}

rex_without_block_skips_rex() { #@test
  export TERM_PROGRAM=rex

  in_quick_terminal

  assert_failure
  assert_equal "$(cat "$FAKE_LOG")" ""
}

rex_quick_terminal_session() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1 FAKE_REX_LABEL=quick-terminal

  in_quick_terminal

  assert_success
  assert_equal "$(cat "$FAKE_LOG")" "rex session inspect --json"
}

rex_other_session() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1

  in_quick_terminal

  assert_failure
}

rex_failure_is_not_quick_terminal() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1 FAKE_REX_FAIL=1

  in_quick_terminal

  assert_failure
  assert_output ""
}

non_interactive_shell_skips_rex() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1 FAKE_REX_LABEL=quick-terminal

  run bash -c "SEI_SUBSTANCE_DIR='$FAKE_SUBSTANCE_DIR'; source '$LIB'; _sei_daily_update::run"

  assert_success
  assert_equal "$(cat "$FAKE_LOG")" ""
  assert [ ! -e "$STAMP" ]
}

rex_quick_terminal_runs_update() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1 FAKE_REX_LABEL=quick-terminal

  run_top_level_shell

  assert_success
  run cat "$FAKE_LOG"
  assert_line --index 0 "rex session inspect --json"
  assert_line "git -C $FAKE_SUBSTANCE_DIR pull --ff-only origin main"
  assert_line "claude update"
  assert_line "brew update"
  refute_line "brew upgrade"
  assert [ -e "$STAMP" ]
}

rex_other_session_skips_update() { #@test
  export TERM_PROGRAM=rex REX_BLOCK=block:1

  run_top_level_shell

  assert_success
  assert_equal "$(cat "$FAKE_LOG")" "rex session inspect --json"
  assert [ ! -e "$STAMP" ]
}

stamp_is_shared_with_ghostty() { #@test
  # A run from Ghostty's quick terminal leaves the stamp; Rex's then skips.
  export GHOSTTY_QUICK_TERMINAL=1
  run_top_level_shell
  assert_success
  assert [ -e "$STAMP" ]

  unset GHOSTTY_QUICK_TERMINAL
  export TERM_PROGRAM=rex REX_BLOCK=block:1 FAKE_REX_LABEL=quick-terminal
  : >"$FAKE_LOG"

  run_top_level_shell

  assert_success
  assert_equal "$(cat "$FAKE_LOG")" "rex session inspect --json"
}
