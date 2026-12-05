#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # bin/ scripts target Bash 5.1 and are not skill scripts.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  SCRIPT="$SUBSTANCE_DIR/bin/check-no-rex-hook"
  SETTINGS="$BATS_TEST_TMPDIR/settings.json"
}

_session_start_hook() {
  jq -n --arg cmd "$1" '{hooks: {SessionStart: [{hooks: [{type: "command", command: $cmd}]}]}}' >"$SETTINGS"
}

passes_without_hooks() { #@test
  echo '{"model": "opus"}' >"$SETTINGS"

  run "$SCRIPT" "$SETTINGS"
  assert_success
  assert_output ""
}

fails_on_rex_session_start_hook() { #@test
  local cmd="/bin/sh -c 'rex __internal session-start --agent claude 2>/dev/null || true'"
  _session_start_hook "$cmd"

  run "$SCRIPT" "$SETTINGS"
  assert_failure
  assert_output --partial "$SETTINGS has a SessionStart hook that invokes rex"
  assert_output --partial "$cmd"
}

fails_on_rex_invoked_by_path() { #@test
  _session_start_hook "/opt/homebrew/bin/rex __internal session-start"

  run "$SCRIPT" "$SETTINGS"
  assert_failure
}

ignores_other_session_start_hooks() { #@test
  _session_start_hook "rexify --check; cat ~/.rex/notes"

  run "$SCRIPT" "$SETTINGS"
  assert_success
}

ignores_rex_in_other_events() { #@test
  jq -n '{hooks: {Stop: [{hooks: [{type: "command", command: "rex notify"}]}]}}' >"$SETTINGS"

  run "$SCRIPT" "$SETTINGS"
  assert_success
}

fails_on_invalid_json() { #@test
  echo '{' >"$SETTINGS"

  run "$SCRIPT" "$SETTINGS"
  assert_failure
  assert_output --partial "Failed to read $SETTINGS as JSON."
}
