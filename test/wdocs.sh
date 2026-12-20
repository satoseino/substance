#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # bin/ scripts target Bash 5.1, so never run them on the Bash 3.2 that
  # SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  WDOCS="$(readlink -f "$BATS_TEST_DIRNAME/..")/bin/wdocs"

  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  mkdir -p "$HOME"
  # The developer's shell may export these.
  unset REX_BLOCK BROWSER TOOLKIT_SERVE_MD_PORT TOOLKIT_SERVE_MD_ROOTS
  unset FAKE_SERVER_MODE

  LOG="$XDG_STATE_HOME/wdocs/server-18091.log"
  FAKE_BIN="$BATS_TEST_TMPDIR/fake-wdocs-bin"
  export FAKE_SERVERS="$BATS_TEST_TMPDIR/servers" OPENED="$BATS_TEST_TMPDIR/opened"
  mkdir -p "$FAKE_BIN" "$FAKE_SERVERS"

  _install_fake_server
  _install_fake_lsof
  _install_fake_openers rex open xdg-open my-browser
  export PATH="$FAKE_BIN:$PATH"
}

teardown() {
  local record
  for record in "$FAKE_SERVERS"/*; do
    if [[ -e $record ]]; then
      # SIGKILL, because the "stubborn" server ignores SIGTERM.
      kill -KILL "${record##*/}" 2>/dev/null || true
    fi
  done
}

# Each fake server records itself in $FAKE_SERVERS/<pid>, which holds its port,
# or nothing if it never listens. It then becomes a `sleep` with the same PID,
# which ends by itself if teardown never runs. FAKE_SERVER_MODE is one of:
# - fail: log an error and exit at startup.
# - lose: exit at startup because another server, started meanwhile, has the port.
# - silent: stay alive, but never listen.
# - stubborn: ignore SIGTERM.
_install_fake_server() {
  cat >"$FAKE_BIN/toolkit-serve-md" <<'EOF'
#!/usr/bin/env bash
echo "fake server log, args: $*"
for fd in 0 1 2; do
  if [[ -p /dev/fd/$fd ]]; then
    echo "$fd" >>"$FAKE_SERVERS/../inherited-pipes"
  fi
done
case "${FAKE_SERVER_MODE:-}" in
fail)
  echo "fake server error" >&2
  exit 1
  ;;
lose)
  FAKE_SERVER_MODE="" "$0" "$@" &
  while [[ ! -s "$FAKE_SERVERS/$!" ]]; do
    sleep 0.05
  done
  echo "address already in use" >&2
  exit 1
  ;;
silent)
  : >"$FAKE_SERVERS/$$"
  ;;
stubborn)
  trap '' TERM
  echo "$2" >"$FAKE_SERVERS/$$"
  ;;
*)
  echo "$2" >"$FAKE_SERVERS/$$"
  ;;
esac
exec sleep 60
EOF
  chmod +x "$FAKE_BIN/toolkit-serve-md"
}

# Print the live fake servers like `lsof -Fpn`, and exit with 1 if there is none.
_install_fake_lsof() {
  cat >"$FAKE_BIN/lsof" <<'EOF'
#!/usr/bin/env bash
found=1
for record in "$FAKE_SERVERS"/*; do
  if [[ -s $record ]] && kill -0 "${record##*/}" 2>/dev/null; then
    printf 'p%s\nf3\nn127.0.0.1:%s\n' "${record##*/}" "$(<"$record")"
    found=0
  fi
done
exit "$found"
EOF
  chmod +x "$FAKE_BIN/lsof"
}

# _install_fake_openers NAME...: commands that append their name and arguments to $OPENED.
_install_fake_openers() {
  local name
  for name in "$@"; do
    # shellcheck disable=SC2016
    printf '#!/usr/bin/env bash\necho "%s $*" >>"$OPENED"\n' "$name" >"$FAKE_BIN/$name"
    chmod +x "$FAKE_BIN/$name"
  done
}

# Run wdocs without bats's fd 3, which a background server would keep open.
run_wdocs() {
  run "$WDOCS" "$@" 3>&-
}

# start_server PORT: start a fake server by hand and set SERVER_PID.
start_server() {
  toolkit-serve-md -port "$1" </dev/null >/dev/null 2>&1 3>&- &
  SERVER_PID=$!
  # Keep bash from reporting the job when the server is killed.
  disown "$SERVER_PID"
  local i
  for ((i = 0; i < 100; i++)); do
    if [[ -s "$FAKE_SERVERS/$SERVER_PID" ]]; then
      return 0
    fi
    sleep 0.05
  done
  fail "fake server on port $1 did not start"
}

assert_alive() {
  kill -0 "$1" 2>/dev/null || fail "expected process $1 to be running"
}

assert_dead() {
  if kill -0 "$1" 2>/dev/null; then
    fail "expected process $1 to be gone"
  fi
}

# assert_server_count N: N fake servers were started in this test.
assert_server_count() {
  local -a records
  mapfile -t records < <(compgen -G "$FAKE_SERVERS/*")
  assert_equal "${#records[@]}" "$1"
}

# Install an fzf that selects the given items, or exits like a cancelled one if there are none.
_install_fake_fzf() {
  {
    echo '#!/usr/bin/env bash'
    echo 'cat >/dev/null'
    if (($# > 0)); then
      printf 'echo %q\n' "$@"
    else
      echo 'exit 130'
    fi
  } >"$FAKE_BIN/fzf"
  chmod +x "$FAKE_BIN/fzf"
}

new_adds_gitkeep_to_default_and_selected_folders() { #@test
  _install_fake_fzf research investigation
  mkdir "$BATS_TEST_TMPDIR/docs"

  run "$WDOCS" new "$BATS_TEST_TMPDIR/docs"

  [ "$status" -eq 0 ]
  cd "$BATS_TEST_TMPDIR/docs" || return 1
  [ "$(find . -name .gitkeep -type f -empty | sort)" = "$(printf './%s/.gitkeep\n' investigation research review session spec)" ]
  [ ! -e note ]
}

new_adds_gitkeep_to_default_folders_without_selection() { #@test
  _install_fake_fzf
  mkdir "$BATS_TEST_TMPDIR/project"
  cd "$BATS_TEST_TMPDIR/project" || return 1

  run "$WDOCS" new

  [ "$status" -eq 0 ]
  [ "$(find . -name .gitkeep -type f -empty | sort)" = "$(printf './%s/.gitkeep\n' review session spec)" ]
  # Also proves that no .working-docs folder is created.
  [ "$(find . -mindepth 1 -type d | wc -l)" -eq 3 ]
  [ -s README.md ]
  [ -s spec/no-spec-pr.md ]
}

new_keeps_existing_no_spec_file() { #@test
  _install_fake_fzf
  mkdir -p "$BATS_TEST_TMPDIR/docs/spec"
  echo "mine" >"$BATS_TEST_TMPDIR/docs/spec/no-spec-pr.md"

  run "$WDOCS" new "$BATS_TEST_TMPDIR/docs"

  assert_success
  assert_equal "$(<"$BATS_TEST_TMPDIR/docs/spec/no-spec-pr.md")" "mine"
}

up_starts_one_server() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091

  run_wdocs server up
  assert_success
  assert_output ""
  assert_server_count 1
  local record
  record=$(compgen -G "$FAKE_SERVERS/*")
  assert_alive "${record##*/}"
  assert_equal "$(<"$LOG")" "fake server log, args: -port 18091"

  run_wdocs server up
  assert_success
  assert_output ""
  assert_server_count 1
}

up_ignores_server_on_another_port() { #@test
  start_server 18092
  export TOOLKIT_SERVE_MD_PORT=18091

  run_wdocs server up

  assert_success
  assert_server_count 2
}

up_defaults_to_home_state_folder_and_overwrites_log() { #@test
  unset XDG_STATE_HOME
  export TOOLKIT_SERVE_MD_PORT=18091
  local log="$HOME/.local/state/wdocs/server-18091.log"
  mkdir -p "${log%/*}"
  echo "old log" >"$log"

  run_wdocs server up

  assert_success
  assert_equal "$(<"$log")" "fake server log, args: -port 18091"
}

up_holds_no_caller_pipes() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091

  # shellcheck disable=SC2016
  run bash -c 'echo | "$1" server up 2>&1 | cat' _ "$WDOCS" 3>&-

  assert_success
  assert_server_count 1
  [[ ! -e "$BATS_TEST_TMPDIR/inherited-pipes" ]] || fail "the server inherited a pipe"
}

up_fails_without_toolkit_serve_md() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091
  use_path_without_gh lsof id nohup sleep

  run_wdocs server up

  assert_failure 1
  assert_output --partial "toolkit-serve-md is not on PATH"
}

up_fails_without_port() { #@test
  run_wdocs server up

  assert_failure 1
  assert_output "TOOLKIT_SERVE_MD_PORT is not set"
  assert_server_count 0
}

all_subcommands_fail_without_lsof() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091
  use_path_without_gh toolkit-serve-md id nohup sleep

  local subcommand
  for subcommand in up down status; do
    run_wdocs server "$subcommand"
    assert_failure 1
    assert_output --partial "lsof is not installed"
  done
  assert_server_count 0
}

up_shows_log_when_server_exits() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 FAKE_SERVER_MODE=fail

  run_wdocs server up

  assert_failure 1
  assert_output --partial "exited at startup"
  assert_output --partial "fake server error"
}

up_succeeds_when_simultaneous_call_wins() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 FAKE_SERVER_MODE=lose

  run_wdocs server up

  assert_success
  assert_output ""
  assert_server_count 1
}

up_stops_server_that_never_listens() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 FAKE_SERVER_MODE=silent

  run_wdocs server up

  assert_failure 1
  assert_output --partial "did not listen on port 18091"
  assert_output --partial "fake server log"
  assert_server_count 1
  local record
  record=$(compgen -G "$FAKE_SERVERS/*")
  assert_dead "${record##*/}"
}

status_lists_all_servers() { #@test
  start_server 18091
  local first=$SERVER_PID
  start_server 19000

  run_wdocs server status

  assert_success
  assert_equal "${#lines[@]}" 2
  assert_line "PID $first, port 18091"
  assert_line "PID $SERVER_PID, port 19000"
}

status_fails_without_server() { #@test
  run_wdocs server status

  assert_failure 1
  assert_output "No server is running"
}

down_stops_all_servers() { #@test
  start_server 18091
  local first=$SERVER_PID
  start_server 19000

  run_wdocs server down

  assert_success
  assert_dead "$first"
  assert_dead "$SERVER_PID"
}

down_stops_only_given_port() { #@test
  start_server 18091
  local first=$SERVER_PID
  start_server 19000

  run_wdocs server down -p 19000

  assert_success
  assert_alive "$first"
  assert_dead "$SERVER_PID"
}

down_succeeds_with_nothing_to_stop() { #@test
  run_wdocs server down
  assert_success
  assert_output "No server to stop"

  start_server 18091
  run_wdocs server down -p 19000
  assert_success
  assert_output "No server to stop on port 19000"
  assert_alive "$SERVER_PID"
}

down_fails_when_server_remains() { #@test
  export FAKE_SERVER_MODE=stubborn
  start_server 18091

  run_wdocs server down

  assert_failure 1
  assert_output --partial "PID: $SERVER_PID"
}

down_rejects_bad_options() { #@test
  start_server 18091

  local args
  for args in "-p" "-p abc" "-x" "18091"; do
    # shellcheck disable=SC2086
    run_wdocs server down $args
    assert_failure 1
  done
  assert_alive "$SERVER_PID"
}

open_encodes_real_path() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 BROWSER=my-browser
  local real
  real="$(readlink -f "$BATS_TEST_TMPDIR")/real docs"
  mkdir -p "$real/spec" "$BATS_TEST_TMPDIR/project"
  touch "$real/spec/a b#c?.md"
  ln -s "$real" "$BATS_TEST_TMPDIR/project/.working-docs"

  run_wdocs open "$BATS_TEST_TMPDIR/project/.working-docs/spec/a b#c?.md"

  assert_success
  assert_server_count 1
  assert_equal "$(<"$OPENED")" "my-browser http://localhost:18091${real// /%20}/spec/a%20b%23c%3F.md"
}

open_prefers_rex_over_browser() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 REX_BLOCK=1 BROWSER=my-browser
  touch "$BATS_TEST_TMPDIR/a.md"

  run_wdocs open "$BATS_TEST_TMPDIR/a.md"

  assert_success
  assert_equal "$(<"$OPENED")" "rex open http://localhost:18091$(readlink -f "$BATS_TEST_TMPDIR")/a.md"
}

open_falls_back_to_system_opener() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091
  touch "$BATS_TEST_TMPDIR/a.md"
  local url
  url="http://localhost:18091$(readlink -f "$BATS_TEST_TMPDIR")/a.md"

  local system opener
  for system in Darwin:open Linux:xdg-open; do
    opener=${system#*:}
    printf '#!/usr/bin/env bash\necho %s\n' "${system%:*}" >"$FAKE_BIN/uname"
    chmod +x "$FAKE_BIN/uname"
    rm -f "$OPENED"

    run_wdocs open "$BATS_TEST_TMPDIR/a.md"

    assert_success
    assert_equal "$(<"$OPENED")" "$opener $url"
  done
}

open_fails_on_missing_file() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 BROWSER=my-browser

  local path
  for path in "$BATS_TEST_TMPDIR/missing.md" "$BATS_TEST_TMPDIR"; do
    run_wdocs open "$path"
    assert_failure 1
    assert_output --partial "is not an existing regular file"
  done
  assert_server_count 0
}

open_stops_when_server_fails() { #@test
  export TOOLKIT_SERVE_MD_PORT=18091 BROWSER=my-browser FAKE_SERVER_MODE=fail
  touch "$BATS_TEST_TMPDIR/a.md"

  run_wdocs open "$BATS_TEST_TMPDIR/a.md"

  assert_failure 1
  assert_output --partial "fake server error"
  [[ ! -e $OPENED ]] || fail "a browser was opened: $(<"$OPENED")"
}

every_level_has_help() { #@test
  local args
  for args in "" "server" "server up" "server down" "server status" "open"; do
    # shellcheck disable=SC2086
    run_wdocs $args -h
    assert_success
    assert_output --partial "Usage: wdocs${args:+ $args} [-h]"
  done
}
