#!/usr/bin/env bash

# Feeds sample bats output to the formatter. Never run bats or `make test` from a
# test here: a nested bats inherits the outer run's BATS_* variables.

load "test_helper/common"

setup() {
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  FORMATTER="$SUBSTANCE_DIR/test/test_helper/format-quiet"
}

# format INPUT [ARG...]
format() {
  local input=$1
  shift
  printf '%s' "$input" | "$FORMATTER" "$@"
}

passing_tests_print_only_the_count() { #@test
  run format '1..2
suite /repo/test/a.sh
begin 1 first
ok 1 first
begin 2 second
ok 2 second
'
  assert_success
  assert_output '2 passed, 0 failed, 0 skipped'
}

failed_test_is_printed_with_its_details() { #@test
  run format '1..3
ok 1 before
not ok 2 broken
# (in test file test/a.sh, line 3)
#   `false'\'' failed
# some output
ok 3 after
'
  # The exit code for failures is left to bats.
  assert_success
  assert_output 'not ok 2 broken
# (in test file test/a.sh, line 3)
#   `false'\'' failed
# some output
2 passed, 1 failed, 0 skipped'
}

skipped_test_is_printed_with_its_reason() { #@test
  run format '1..2
ok 1 runs
ok 2 needs parallel # skip no parallel on PATH
'
  assert_success
  assert_output 'ok 2 needs parallel # skip no parallel on PATH
1 passed, 0 failed, 1 skipped'
}

bats_warning_after_a_passing_test_is_printed() { #@test
  run format '1..2
ok 1 first
# bats warning: Executed 1 instead of expected 2 tests
'
  assert_success
  assert_output '# bats warning: Executed 1 instead of expected 2 tests
1 passed, 0 failed, 0 skipped'
}

empty_input_reports_no_results_and_fails() { #@test
  run format ''
  assert_failure 1
  assert_output 'No test results'
}

arguments_from_bats_are_ignored() { #@test
  run format 'ok 1 first
' --dummy-flag
  assert_success
  assert_output '1 passed, 0 failed, 0 skipped'
}
