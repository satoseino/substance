#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # bin/ scripts target Bash 5.1, so never run them on the Bash 3.2 that
  # SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR="$(readlink -f "$BATS_TEST_DIRNAME/..")"
  JARVIS_DC="$SUBSTANCE_DIR/bin/jarvis-dc"

  export HOME="$BATS_TEST_TMPDIR/home"
  export FAKES="$BATS_TEST_TMPDIR/fakes"
  export CALLS="$FAKES/calls"
  mkdir -p "$HOME/.local/bin" "$FAKES/bin"
  : >"$CALLS"

  # The developer's shell may export these.
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE

  _install_fakes
  export PATH="$FAKES/bin:$PATH"
}

# Every fake appends "<tool> <arguments>" to $CALLS. A call fails if its line contains a line of $FAKES/fail (see
# fail_on).
#
# sei::export_role_env puts $HOME/.local/bin:/usr/local/bin ahead of PATH, so the fake aws must be in $HOME/.local/bin:
# a real /usr/local/bin/aws would win over a fake that is only on PATH.
_install_fakes() {
  cat >"$FAKES/record" <<'EOF'
call="${0##*/} $*"
echo "$call" >>"$CALLS"
if [[ -e $FAKES/fail ]] && grep -qF -f "$FAKES/fail" <<<"$call"; then
  exit 1
fi
EOF

  # Credentials can be exported unless $FAKES/sso-expired exists. A successful login removes it.
  cat >"$HOME/.local/bin/aws" <<'EOF'
#!/usr/bin/env bash
source "$FAKES/record"
case "$*" in
"configure export-credentials "*)
  [[ ! -e $FAKES/sso-expired ]] || exit 1
  echo "export AWS_ACCESS_KEY_ID=fake-id"
  echo "export AWS_SECRET_ACCESS_KEY=fake-key"
  echo "export AWS_SESSION_TOKEN=fake-token"
  ;;
"sso login "*) rm -f "$FAKES/sso-expired" ;;
esac
EOF

  # Also writes the AWS variables each call sees to $FAKES/docker-env.
  cat >"$FAKES/bin/docker" <<'EOF'
#!/usr/bin/env bash
echo "${AWS_ACCESS_KEY_ID-unset}|${AWS_SECRET_ACCESS_KEY-unset}|${AWS_SESSION_TOKEN-unset}" >>"$FAKES/docker-env"
source "$FAKES/record"
case "$*" in
*" config "*) echo '{"services": {"registry": {"build": {}}, "registry-frontend": {"build": {}}, "redis": {}}}' ;;
"ps "*) printf '%s\n' registry redis ;;
esac
EOF

  cat >"$FAKES/bin/uv" <<'EOF'
#!/usr/bin/env bash
source "$FAKES/record"
EOF

  # Prints $FAKES/answer, or fails like a cancelled fzf if there is none.
  cat >"$FAKES/bin/fzf" <<'EOF'
#!/usr/bin/env bash
cat >"$FAKES/fzf-input"
source "$FAKES/record"
[[ -e $FAKES/answer ]] || exit 130
cat "$FAKES/answer"
EOF

  chmod +x "$FAKES/bin"/* "$HOME/.local/bin/aws"
}

# fail_on TEXT: make every call containing TEXT fail.
fail_on() {
  echo "$1" >>"$FAKES/fail"
}

# answer LINE...: what the user picks in fzf.
answer() {
  printf '%s\n' "$@" >"$FAKES/answer"
}

assert_called() {
  run grep -F -- "$1" "$CALLS"
  assert_success
}

refute_called() {
  run grep -F -- "$1" "$CALLS"
  assert_failure 1
}

NO_DB="docker compose -f docker-compose.no-db.yml --env-file .env.no-db --profile full"
LOCAL_DB="docker compose -f docker-compose.sei.yml --profile full"

up_builds_then_starts_with_credentials() { #@test
  run "$JARVIS_DC" up

  assert_success
  assert_equal "$(<"$CALLS")" "uv run poe -q cleanup-artifacts
aws configure export-credentials --format env --profile ascending-saas-admin
uv run poe build-artifacts
$NO_DB up -d --remove-orphans --build"
  assert_equal "$(<"$FAKES/docker-env")" "fake-id|fake-key|fake-token"
}

up_local_db_no_build_only_starts() { #@test
  run "$JARVIS_DC" up --local-db -n

  assert_success
  refute_called "uv "
  assert_called "$LOCAL_DB up -d --remove-orphans --no-build"
}

up_logs_in_and_retries_when_sso_expired() { #@test
  touch "$FAKES/sso-expired"

  run "$JARVIS_DC" up

  assert_success
  assert_called "aws sso login --profile ascending-saas-admin"
  assert_called "$NO_DB up "
  assert_equal "$(<"$FAKES/docker-env")" "fake-id|fake-key|fake-token"
}

up_stops_when_login_fails() { #@test
  touch "$FAKES/sso-expired"
  fail_on "aws sso login"

  run "$JARVIS_DC" up

  assert_failure
  assert_output --partial "Failed to export AWS credentials for ascending-saas-admin"
  assert_called "aws sso login"
  refute_called "docker "
}

up_stops_when_cleanup_artifacts_fails() { #@test
  fail_on "cleanup-artifacts"

  run "$JARVIS_DC" up

  assert_failure
  assert_called "cleanup-artifacts"
  refute_called "docker "
}

up_stops_when_build_artifacts_fails() { #@test
  fail_on "build-artifacts"

  run "$JARVIS_DC" up

  assert_failure
  assert_called "build-artifacts"
  refute_called "docker "
}

up_selective_builds_only_picked_services() { #@test
  answer registry

  run "$JARVIS_DC" up -s

  assert_success
  assert_equal "$(<"$FAKES/fzf-input")" "registry
registry-frontend"
  assert_called "uv run poe build-artifacts"
  assert_called "$NO_DB build registry"
  assert_called "$NO_DB up -d --remove-orphans --no-build"
  # The first call is the `config` that feeds the picker.
  assert_equal "$(tail -n +2 "$FAKES/docker-env")" "fake-id|fake-key|fake-token
fake-id|fake-key|fake-token"
}

up_selective_stops_when_build_fails() { #@test
  answer registry
  fail_on "--profile full build"

  run "$JARVIS_DC" up -s

  assert_failure
  assert_called "$NO_DB build registry"
  refute_called "$NO_DB up"
}

up_selective_cancelled_starts_nothing() { #@test
  run "$JARVIS_DC" up -s

  assert_success
  assert_output "No service selected. Exit"
  assert_called "fzf "
  refute_called "$NO_DB build"
  refute_called "$NO_DB up"
  refute_called "uv "
  refute_called "aws "
}

down_passes_empty_credentials_and_never_calls_aws() { #@test
  export AWS_ACCESS_KEY_ID=caller-id AWS_SECRET_ACCESS_KEY=caller-key AWS_SESSION_TOKEN=caller-token

  run "$JARVIS_DC" down

  assert_success
  assert_equal "$(<"$CALLS")" "$NO_DB down --remove-orphans
$LOCAL_DB down --remove-orphans"
  assert_equal "$(<"$FAKES/docker-env")" "||
||"
}

down_runs_both_and_fails_when_first_fails() { #@test
  fail_on "docker-compose.no-db.yml"

  run "$JARVIS_DC" down

  assert_failure
  assert_called "$NO_DB down"
  assert_called "$LOCAL_DB down"
}

down_fails_when_second_fails() { #@test
  fail_on "docker-compose.sei.yml"

  run "$JARVIS_DC" down

  assert_failure
  assert_called "$NO_DB down"
  assert_called "$LOCAL_DB down"
}

logs_follows_picked_container() { #@test
  answer redis

  run "$JARVIS_DC" logs

  assert_success
  assert_called "docker logs -f redis"
}

logs_cancelled_exits_cleanly() { #@test
  run "$JARVIS_DC" logs

  assert_success
  assert_output "No container selected. Exit"
  refute_called "docker logs"
}
