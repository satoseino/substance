#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  common_setup
  use_path_without_gh cmp
  SCRIPT="$SKILLS_DIR/triage-followup/scripts/cvss-score"
}

# The full cases live in security_triage_cvss_score.sh; this copy must stay
# byte-identical to that one.
is_identical_to_security_triage_copy() { #@test
  cmp "$SCRIPT" "$SKILLS_DIR/security-triage/scripts/cvss-score"
}

scores_a_vector() { #@test
  run --separate-stderr "$SCRIPT" 'CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:N/A:N'
  assert_success
  assert_output '7.7 High'
}
