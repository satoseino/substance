#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # bin/ scripts target Bash 5.1, so never run them on the Bash 3.2 that
  # SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR="$(readlink -f "$BATS_TEST_DIRNAME/..")"
  JARVIS_PF="$SUBSTANCE_DIR/bin/jarvis-pf"

  export HOME="$BATS_TEST_TMPDIR/home"
  export FAKES="$BATS_TEST_TMPDIR/fakes"
  export CALLS="$FAKES/calls"
  mkdir -p "$HOME/.local/bin" "$FAKES/bin" "$FAKES/procs" "$FAKES/behavior"
  : >"$CALLS"

  _install_fakes
  export PATH="$FAKES/bin:$PATH"
}

teardown() {
  local proc
  for proc in "$FAKES/procs"/*; do
    [[ ! -e $proc ]] || kill "${proc##*/}" 2>/dev/null || true
  done
}

# pgrep must stay fake: the real one sees the developer's own port-forwarding and that of tests running in parallel, and
# jarvis-pf kills what it finds. lsof and dscacheutil are fake because the Linux CI job lacks them.
#
# A fake `kubectl port-forward` is a real process, so that `kill` works on it. It records its command line in
# $FAKES/procs/<pid>, and $FAKES/behavior/<local port> says what it does: "listen" (default), "stuck" or "exit".
_install_fakes() {
  cat >"$FAKES/bin/aws" <<'EOF'
#!/usr/bin/env bash
echo "aws $*" >>"$CALLS"
EOF

  cat >"$FAKES/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
echo "kubectl $*" >>"$CALLS"
case "$1" in
get)
  [[ -e $FAKES/unreachable ]] || exit 0
  echo "Unable to connect to the server" >&2
  exit 1
  ;;
config) echo "https://abc.eks.example.com" ;;
port-forward)
  port="${5%%:*}"
  behavior="$(cat "$FAKES/behavior/$port" 2>/dev/null || echo listen)"
  if [[ $behavior == exit ]]; then
    echo "error: unable to listen on port $port" >&2
    exit 1
  fi
  echo "kubectl $*" >"$FAKES/procs/$$"
  [[ $behavior == stuck ]] || touch "$FAKES/listening-$$-$port"
  # Bats waits for every process that holds its file descriptor 3.
  exec sleep 60 3>&-
  ;;
esac
EOF

  cat >"$FAKES/bin/pgrep" <<'EOF'
#!/usr/bin/env bash
pattern="${!#}"
found=1
for proc in "$FAKES/procs"/*; do
  [[ -e $proc ]] && kill -0 "${proc##*/}" 2>/dev/null && grep -qE -- "$pattern" "$proc" || continue
  found=0
  if [[ $1 == *l* ]]; then echo "${proc##*/} $(<"$proc")"; else echo "${proc##*/}"; fi
done
exit "$found"
EOF

  # Called as: lsof -nP -a -p PID -iTCP:PORT -sTCP:LISTEN
  cat >"$FAKES/bin/lsof" <<'EOF'
#!/usr/bin/env bash
[[ -e "$FAKES/listening-$4-${5#-iTCP:}" ]]
EOF

  cat >"$FAKES/bin/dscacheutil" <<'EOF'
#!/usr/bin/env bash
printf 'name: %s\nip_address: %s\n' "${!#}" "$(<"$FAKES/ip")"
EOF

  chmod +x "$FAKES/bin"/*
}

# start_forward NAMESPACE POD PORTS [BEHAVIOR]: start a fake forward that exists before jarvis-pf runs. Sets $forward_pid.
start_forward() {
  echo "${4:-listen}" >"$FAKES/behavior/${3%%:*}"
  kubectl port-forward -n "$1" "pod/$2" "$3" 3>&- &
  forward_pid=$!

  local i
  for ((i = 0; i < 100; i++)); do
    [[ ! -e $FAKES/procs/$forward_pid ]] || break
    sleep 0.05
  done

  # Wait for the listening marker too, then let later forwards on this port behave normally.
  [[ ${4:-listen} == stuck ]] || until [[ -e "$FAKES/listening-$forward_pid-${3%%:*}" ]]; do sleep 0.05; done
  rm "$FAKES/behavior/${3%%:*}"
}

running_forwards() {
  "$FAKES/bin/pgrep" -f "^kubectl port-forward" | wc -l | tr -d ' '
}

up_starts_all_forwards() { #@test
  run "$JARVIS_PF" up

  assert_success
  assert_output --partial "All port-forwarding for jarvis-demo is up:"
  assert_line "mongodb-0    27018  LISTENING"
  assert_line "redis-0      27019  LISTENING"
  assert_line "weaviate-0   27020  LISTENING"
  assert_line "weaviate-0   50051  LISTENING"
  assert_equal "$(running_forwards)" 4
}

up_twice_keeps_listening_forwards() { #@test
  "$JARVIS_PF" up

  run "$JARVIS_PF" up

  assert_success
  assert_output --partial "27018:27017 for jarvis-demo/mongodb-0 already exists."
  assert_equal "$(grep -c "kubectl port-forward" "$CALLS")" 4
}

up_replaces_stuck_forward() { #@test
  start_forward jarvis-demo redis-0 27019:6379 stuck

  run "$JARVIS_PF" up

  assert_success
  assert_output --partial "Replacing stuck port-forwarding 27019:6379 for jarvis-demo/redis-0 (pid $forward_pid)."
  assert_line "redis-0      27019  LISTENING"
  assert_equal "$(running_forwards)" 4
}

up_stops_when_cluster_is_unreachable() { #@test
  touch "$FAKES/unreachable"
  echo 10.0.128.28 >"$FAKES/ip"

  run "$JARVIS_PF" up

  assert_failure
  assert_output --partial "Unable to connect to the server"
  assert_output --partial "resolves to a private IP (10.0.128.28)"
  run grep "port-forward" "$CALLS"
  assert_failure 1
}

up_gives_no_endpoint_hint_for_public_ip() { #@test
  touch "$FAKES/unreachable"
  echo 172.32.0.1 >"$FAKES/ip"

  run "$JARVIS_PF" up

  assert_failure
  assert_output --partial "Unable to connect to the server"
  refute_output --partial "private IP"
}

up_shows_kubectl_error_and_stops_what_it_started() { #@test
  start_forward jarvis-demo mongodb-0 27018:27017
  echo exit >"$FAKES/behavior/27020"

  run "$JARVIS_PF" up

  assert_failure
  assert_output --partial "Port-forwarding 27020 for jarvis-demo/weaviate-0 failed: kubectl exited"
  assert_output --partial "error: unable to listen on port 27020"
  refute_output --partial "is up:"
  # Only the forward that was there before is left.
  assert_equal "$("$FAKES/bin/pgrep" -f "^kubectl port-forward")" "$forward_pid"
}

up_fails_when_forward_never_listens() { #@test
  echo stuck >"$FAKES/behavior/50051"

  run bash -c 'source "$1"; START_TIMEOUT=1; main up' _ "$JARVIS_PF"

  assert_failure
  assert_output --partial "Port-forwarding 50051 for jarvis-demo/weaviate-0 failed: not listening after 1s"
  assert_equal "$(running_forwards)" 0
}

# interrupt_up SIGNAL: run `up` with one stuck port, send SIGNAL to its process group as a terminal does for Ctrl-C, and
# set $up_status to its exit code.
interrupt_up() {
  echo stuck >"$FAKES/behavior/50051"

  # macOS mktemp ignores TMPDIR, so use a fake one to know where the logs are.
  cat >"$FAKES/bin/mktemp" <<'EOF'
#!/usr/bin/env bash
mkdir "$FAKES/logs" && echo "$FAKES/logs"
EOF
  chmod +x "$FAKES/bin/mktemp"

  # Bats runs tests with SIGINT ignored, and bash cannot trap a signal that was ignored when it started. So restore the
  # default first, and give `up` its own process group, as an interactive shell does.
  perl -e '$SIG{INT} = "DEFAULT"; setpgrp; exec @ARGV' "$JARVIS_PF" up >"$FAKES/output" 2>&1 3>&- &
  local up_pid=$! i

  for ((i = 0; i < 100; i++)); do
    (($(running_forwards) < 4)) || break
    sleep 0.05
  done
  assert_equal "$(running_forwards)" 4
  assert [ -d "$FAKES/logs" ]

  kill -s "$1" -- "-$up_pid"
  up_status=0
  wait "$up_pid" || up_status=$?
}

up_cleans_up_on_ctrl_c() { #@test
  interrupt_up INT

  assert_equal "$up_status" 130
  assert_equal "$(running_forwards)" 0
  assert [ ! -e "$FAKES/logs" ]
  assert_equal "$(<"$FAKES/output")" "Stopped the port-forwarding started by this command."
}

up_cleans_up_on_term() { #@test
  interrupt_up TERM

  assert_equal "$up_status" 143
  assert_equal "$(running_forwards)" 0
  assert [ ! -e "$FAKES/logs" ]
}

ls_reports_each_state_and_fails() { #@test
  start_forward jarvis-demo mongodb-0 27018:27017
  start_forward jarvis-demo redis-0 27019:6379 stuck

  run "$JARVIS_PF" ls

  assert_failure 1
  assert_output "Port-forwarding for jarvis-demo:
mongodb-0    27018  LISTENING
redis-0      27019  STUCK (pid $forward_pid, not listening)
weaviate-0   27020  NOT RUNNING
weaviate-0   50051  NOT RUNNING"
}

ls_succeeds_when_all_are_listening() { #@test
  "$JARVIS_PF" up jarvis

  run "$JARVIS_PF" ls jarvis

  assert_success
  refute_output --partial "NOT RUNNING"
}

ls_ignores_the_other_namespace() { #@test
  "$JARVIS_PF" up jarvis-demo

  run "$JARVIS_PF" ls jarvis

  assert_failure 1
  refute_output --partial "LISTENING"
}

down_stops_only_the_given_namespace() { #@test
  start_forward jarvis mongodb-0 27018:27017
  start_forward jarvis-demo redis-0 27019:6379 stuck

  run "$JARVIS_PF" down

  assert_success
  assert_equal "$("$FAKES/bin/pgrep" -lf "^kubectl port-forward" | cut -d' ' -f2-)" \
    "kubectl port-forward -n jarvis pod/mongodb-0 27018:27017"
}
