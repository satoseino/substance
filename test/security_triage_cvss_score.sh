#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  common_setup
  use_path_without_gh
  SCRIPT="$SKILLS_DIR/security-triage/scripts/cvss-score"
}

# expect_score VECTOR OUTPUT
expect_score() {
  run --separate-stderr "$SCRIPT" "$1"
  assert_success
  assert_output "$2"
  [[ -z $stderr ]]
}

# expect_error ARG...
expect_error() {
  run --separate-stderr "$SCRIPT" "$@"
  assert_failure 1
  assert_output --regexp '^ERROR: [^'$'\n'']+$'
}

scores_critical_all_high() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H' '9.8 Critical'
}

caps_scope_changed_at_ten() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:C/C:H/I:H/A:H' '10.0 Critical'
}

scores_confidentiality_only() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:N/A:N' '7.5 High'
}

uses_scope_changed_pr_low_weight() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:N/A:N' '7.7 High'
}

scores_user_interaction_required() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:L/UI:R/S:C/C:H/I:N/A:N' '6.8 Medium'
}

uses_scope_changed_pr_high_weight() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:H/UI:N/S:C/C:H/I:H/A:H' '9.1 Critical'
}

scores_reflected_xss_shape() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:N/UI:R/S:C/C:L/I:L/A:N' '6.1 Medium'
}

scores_high_attack_complexity() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:H/PR:N/UI:N/S:U/C:H/I:N/A:N' '5.9 Medium'
}

scores_low_severity() { #@test
  expect_score 'CVSS:3.1/AV:L/AC:H/PR:H/UI:R/S:U/C:L/I:N/A:N' '1.8 Low'
}

scores_zero_impact_as_none() { #@test
  expect_score 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:N/I:N/A:N' '0.0 None'
}

accepts_metrics_in_any_order() { #@test
  expect_score 'CVSS:3.1/A:N/S:C/I:N/C:H/UI:N/PR:L/AC:L/AV:N' '7.7 High'
}

rejects_cvss_3_0_prefix() { #@test
  expect_error 'CVSS:3.0/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H'
  assert_output --partial 'CVSS:3.1/'
}

rejects_missing_metric() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H'
  assert_output --partial 'missing'
}

rejects_duplicated_metric() { #@test
  expect_error 'CVSS:3.1/AV:N/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H'
  assert_output --partial 'duplicated'
}

rejects_unknown_value() { #@test
  expect_error 'CVSS:3.1/AV:X/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H'
  assert_output --partial "invalid value 'X'"
}

rejects_unknown_metric() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H/ZZ:H'
  assert_output --partial 'unknown metric'
}

rejects_temporal_metric() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H/E:H'
  assert_output --partial 'temporal'
}

rejects_environmental_metric() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H/MAV:N'
  assert_output --partial 'environmental'
}

rejects_trailing_slash() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H/'
}

rejects_text_after_a_newline() { #@test
  expect_error $'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H\nJUNK'
  assert_output --partial 'whitespace'
}

rejects_embedded_space() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H /AV:N'
  assert_output --partial 'whitespace'
}

prints_a_decimal_point_under_a_comma_locale() { #@test
  local loc
  for loc in de_DE.UTF-8 de_DE.utf8 fr_FR.UTF-8 fr_FR.utf8; do
    # Only a locale whose awk output uses a comma makes this test meaningful.
    if [[ $(LC_ALL=$loc awk 'BEGIN { printf "%.1f", 1.5 }' 2>/dev/null) == '1,5' ]]; then
      LC_ALL=$loc expect_score 'CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:N/A:N' '7.7 High'
      return
    fi
  done
  skip 'no installed locale makes awk print a decimal comma'
}

rejects_no_argument() { #@test
  expect_error
}

rejects_two_arguments() { #@test
  expect_error 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H' 'CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H'
}

prints_usage_with_h() { #@test
  run --separate-stderr "$SCRIPT" -h
  assert_success
  assert_output --partial 'Usage: cvss-score [-h] <vector>'
}
