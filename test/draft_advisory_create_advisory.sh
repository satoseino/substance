#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2154

load "test_helper/common"
load "test_helper/git_repo"

POST_KEY='api_POST_repos_o_r_security-advisories'
CREATED_URL='https://github.com/o/r/security/advisories/GHSA-8888-9999-cccc'

setup() {
  common_setup
  use_fake_gh
  SCRIPT="$SKILLS_DIR/draft-advisory/scripts/create-advisory"
  FIXTURES="$BATS_TEST_DIRNAME/fixtures/draft-advisory"

  repo_init
  text_lines 3 >f.txt
  commit_all root
  git remote add origin https://github.com/o/r.git

  INPUT="$BATS_TEST_TMPDIR/input"
  mkdir "$INPUT"
  cp "$FIXTURES/description.md" "$FIXTURES/fields.json" "$INPUT/"
}

gh_ok() {
  fake_gh_respond auth '{"hosts":{"github.com":[{"login":"test-user","active":true}]}}'
  fake_gh_respond repo-view '{"nameWithOwner":"o/r","defaultBranchRef":{"name":"main"}}'
  fake_gh_respond "$POST_KEY" "$(<"$FIXTURES/created.json")"
}

run_script() {
  run --separate-stderr "$SCRIPT" "$@"
}

# expect_fail PATTERN: a FAIL whose details match the extended regex PATTERN,
# with no gh call and the input files kept.
expect_fail() {
  run_script "$INPUT"

  assert_success
  assert_output --regexp "^DRAFT-ADVISORY: FAIL — $1"
  [[ ! -e $FAKE_GH_DIR/calls.log ]] || fail "gh was called: $(<"$FAKE_GH_DIR/calls.log")"
  assert_inputs_kept
}

assert_inputs_kept() {
  [[ -f $INPUT/description.md && -f $INPUT/fields.json ]] || fail "input files were removed"
}

# set_description TEXT: replace description.md with TEXT plus a newline.
set_description() {
  printf '%s\n' "$1" >"$INPUT/description.md"
}

# set_fields JQ_FILTER: rewrite fields.json with JQ_FILTER applied.
set_fields() {
  jq "$1" "$FIXTURES/fields.json" >"$INPUT/fields.json"
}

posted() {
  cat "$FAKE_GH_DIR/$POST_KEY.input"
}

VALID_DESCRIPTION='### Summary
S.

### Details
D.

### Proof of concept
P.

### Impact
I.'

help_flag() { #@test
  run_script -h

  assert_success
  assert_output --partial 'Usage: create-advisory [-h] <input_dir>'
}

wrong_arg_count() { #@test
  local msg='ERROR: create-advisory takes exactly one positional argument: <input_dir>'

  run_script
  assert_success
  assert_output "$msg"

  run_script "$INPUT" extra
  assert_success
  assert_output "$msg"
  [[ ! -e $FAKE_GH_DIR/calls.log ]]
}

missing_folder() { #@test
  run_script "$BATS_TEST_TMPDIR/nope"

  assert_success
  assert_output "DRAFT-ADVISORY: FAIL — $BATS_TEST_TMPDIR/nope is not a readable folder"
  [[ ! -e $FAKE_GH_DIR/calls.log ]]
}

missing_description() { #@test
  rm "$INPUT/description.md"

  run_script "$INPUT"

  assert_success
  assert_output "DRAFT-ADVISORY: FAIL — $INPUT/description.md is not a readable regular file"
}

missing_fields() { #@test
  rm "$INPUT/fields.json"

  run_script "$INPUT"

  assert_success
  assert_output "DRAFT-ADVISORY: FAIL — $INPUT/fields.json is not a readable regular file"
}

double_hash_headings() { #@test
  set_description "${VALID_DESCRIPTION//\#\#\# /## }"

  expect_fail 'description.md is missing the `### Summary` heading; .*`## Summary`-style headings do not'
}

missing_heading() { #@test
  set_description '### Summary
S.
### Details
D.
#### Proof of concept
P.
### Impact
I.'

  expect_fail 'description.md is missing the `### Proof of concept` heading'
}

duplicated_heading() { #@test
  set_description "$VALID_DESCRIPTION
### Details
More."

  expect_fail 'description.md has the `### Details` heading more than once'
}

out_of_order_heading() { #@test
  set_description '### Summary
S.
### Proof of concept
P.
### Details
D.
### Impact
I.'

  expect_fail 'description.md has the `### Details` heading out of order; .*`## Summary`-style headings do not'
}

text_before_summary() { #@test
  set_description "Intro.

$VALID_DESCRIPTION"

  expect_fail 'description.md has text before `### Summary`'
}

empty_section() { #@test
  set_description "${VALID_DESCRIPTION/D./   }"

  expect_fail 'the `### Details` section of description.md is empty'
}

oversize_description() { #@test
  local filler
  filler=$(head -c 65600 /dev/zero | tr '\0' 'x')
  set_description "${VALID_DESCRIPTION/I./$filler}"

  expect_fail 'description.md is [0-9]+ bytes after trimming trailing whitespace; the limit is 65535'
}

fields_invalid_json() { #@test
  printf '{"title": ' >"$INPUT/fields.json"

  expect_fail 'fields.json is not valid JSON: '
}

fields_unknown_key() { #@test
  set_fields '.cve_id = "CVE-2026-0001"'

  expect_fail 'fields.json: unknown key `cve_id`'
}

fields_both_severity_and_cvss() { #@test
  set_fields '.severity = "high"'

  expect_fail 'fields.json: exactly one of `cvss_vector_string` and `severity` must be non-null'
}

fields_neither_severity_nor_cvss() { #@test
  set_fields '.cvss_vector_string = null'

  expect_fail 'fields.json: exactly one of `cvss_vector_string` and `severity` must be non-null'
}

fields_bad_ecosystem() { #@test
  set_fields '.vulnerabilities[0].package.ecosystem = ""'

  expect_fail 'fields.json: `vulnerabilities\[0\]\.package\.ecosystem` must be one of '
}

fields_empty_vulnerabilities() { #@test
  set_fields '.vulnerabilities = []'

  expect_fail 'fields.json: `vulnerabilities` must not be empty'
}

fields_bad_cwe() { #@test
  set_fields '.cwe_ids = ["22"]'

  expect_fail 'fields.json: `cwe_ids\[0\]` must look like CWE-<digits>'
}

fields_bad_credit_type() { #@test
  set_fields '.credits[0].type = "hero"'

  expect_fail 'fields.json: `credits\[0\]\.type` must be one of '
}

fields_multiline_title() { #@test
  set_fields '.title = "one\ntwo"'

  expect_fail 'fields.json: `title` must be a single line'
}

happy_path() { #@test
  gh_ok

  run_script "$INPUT"

  assert_success
  assert_output "DRAFT-ADVISORY: CREATED $CREATED_URL"
  [[ ! -e $INPUT ]] || fail "input folder still exists"

  run jq -r '.summary' < <(posted)
  assert_output 'Path traversal in the proxy lets users read admin routes'
  run jq -c '[has("title"), has("severity"), .cvss_vector_string, .cwe_ids, .credits, .vulnerabilities[0].package]' < <(posted)
  assert_output '[false,false,"CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:N/A:N",["CWE-22"],[{"login":"finder-1","type":"finder"}],{"ecosystem":"other","name":"r"}]'

  local want
  want=$(<"$FIXTURES/description.md")
  run jq -j '.description' < <(posted)
  assert_output "$want"

  run grep -F 'api repos/o/r/security-advisories --method POST --input ' "$FAKE_GH_DIR/calls.log"
  assert_success
}

severity_instead_of_cvss() { #@test
  gh_ok
  set_fields '.severity = "medium" | .cvss_vector_string = null'

  run_script "$INPUT"

  assert_output "DRAFT-ADVISORY: CREATED $CREATED_URL"
  run jq -c '[.severity, has("cvss_vector_string")]' < <(posted)
  assert_output '["medium",false]'
}

root_cause_subheading_accepted() { #@test
  gh_ok
  grep -q '^### Root cause$' "$INPUT/description.md"

  run_script "$INPUT"

  assert_output "DRAFT-ADVISORY: CREATED $CREATED_URL"
}

crlf_description_accepted() { #@test
  gh_ok
  sed 's/$/\r/' "$FIXTURES/description.md" >"$INPUT/description.md"
  printf '  \r\n\r\n' >>"$INPUT/description.md"

  run_script "$INPUT"

  assert_output "DRAFT-ADVISORY: CREATED $CREATED_URL"
  run jq -r '.description | test("\r")' < <(posted)
  assert_output false
  local want
  want=$(<"$FIXTURES/description.md")
  run jq -j '.description' < <(posted)
  assert_output "$want"
}

github_rejects() { #@test
  gh_ok
  fake_gh_respond "$POST_KEY" '' 1 $'gh: Validation Failed (HTTP 422)\nsummary is too long'

  run_script "$INPUT"

  assert_success
  assert_output 'DRAFT-ADVISORY: FAIL — GitHub rejected the advisory: gh: Validation Failed (HTTP 422) summary is too long'
  assert_inputs_kept
}

github_other_failure() { #@test
  gh_ok
  fake_gh_respond "$POST_KEY" '' 1 'gh: Forbidden (HTTP 403)'

  run_script "$INPUT"

  assert_success
  assert_output "ERROR: gh: Forbidden (HTTP 403); the advisory may have been created anyway; check the repository's advisories before retrying"
  assert_inputs_kept
}

gh_not_logged_in() { #@test
  gh_ok
  fake_gh_respond auth '{"hosts":{}}'

  run_script "$INPUT"

  assert_success
  assert_output 'ERROR: not logged into GitHub via gh. Run: gh auth login'
  assert_inputs_kept
}

two_remotes() { #@test
  gh_ok
  git remote add upstream https://github.com/up/r.git

  run_script "$INPUT"

  assert_success
  assert_output 'ERROR: more than one git remote (origin, upstream); only a single remote is supported'
  assert_inputs_kept
}

unexpected_html_url() { #@test
  gh_ok
  fake_gh_respond "$POST_KEY" '{"html_url":"https://github.com/x/y/security/advisories/GHSA-8888-9999-cccc","state":"draft"}'

  run_script "$INPUT"

  assert_success
  assert_output --regexp '^ERROR: unexpected response from GitHub'
  assert_inputs_kept
}

unexpected_state() { #@test
  gh_ok
  fake_gh_respond "$POST_KEY" "{\"html_url\":\"$CREATED_URL\",\"state\":\"published\"}"

  run_script "$INPUT"

  assert_success
  assert_output --regexp '^ERROR: unexpected response from GitHub'
  assert_inputs_kept
}

foreign_file_survives() { #@test
  gh_ok
  echo keep >"$INPUT/notes.txt"

  run_script "$INPUT"

  assert_output "DRAFT-ADVISORY: CREATED $CREATED_URL"
  [[ ! -e $INPUT/description.md && ! -e $INPUT/fields.json ]]
  run cat "$INPUT/notes.txt"
  assert_output keep
}
