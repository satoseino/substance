#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"
load "test_helper/git_repo"

setup() {
  common_setup
  use_fake_gh
  fake_gh_respond auth '{"hosts":{"github.com":[{"login":"test-user","active":true}]}}'
  SCRIPT="$SKILLS_DIR/draft-advisory/scripts/fetch-repo-context"
  FIXTURES="$BATS_TEST_DIRNAME/fixtures/draft-advisory"

  repo_init
  text_lines 3 >f.txt
  commit_all root
  git remote add origin https://github.com/o/r.git
  HEAD_SHA=$(git rev-parse HEAD)
}

# respond_all [BRANCH_SHA]
# Register a response for every gh call of a successful run. The default
# branch tip is BRANCH_SHA, by default the local HEAD.
respond_all() {
  fake_gh_respond repo-view '{"nameWithOwner":"o/r","defaultBranchRef":{"name":"main"}}'
  fake_gh_respond api_repos_o_r_branches_main "{\"commit\":{\"sha\":\"${1:-$HEAD_SHA}\"}}"
  fake_gh_respond api_repos_o_r_releases_latest '{"tag_name":"v1.2.3"}'
  fake_gh_respond 'api_repos_o_r_security-advisories?per_page=100' "$(<"$FIXTURES/advisories.json")"
}

# run_ok: run the script, expect a path on stdout, and set CONTEXT to it.
run_ok() {
  run --separate-stderr "$SCRIPT"

  assert_success
  [[ $output == /* && -f $output ]] || fail "expected a context file path, got: $output"
  CONTEXT=$output
}

no_api_calls() {
  run ! grep -q '^api ' "$FAKE_GH_DIR/calls.log" 2>/dev/null
}

help_flag() { #@test
  run --separate-stderr "$SCRIPT" -h

  assert_success
  assert_output --partial 'Usage: fetch-repo-context [-h]'
}

rejects_arguments() { #@test
  run --separate-stderr "$SCRIPT" extra

  assert_success
  assert_output 'ERROR: fetch-repo-context takes no arguments'
  [[ ! -e $FAKE_GH_DIR/calls.log ]]
}

gh_missing() { #@test
  use_path_without_gh

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: gh CLI not found. Install it: https://cli.github.com/'
}

gh_too_old() { #@test
  fake_gh_respond auth '' 1 'unknown flag: --json'

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output --partial 'ERROR: gh CLI is too old (needs >= 2.81.0'
}

gh_not_logged_in() { #@test
  fake_gh_respond auth '{"hosts":{}}'

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: not logged into GitHub via gh. Run: gh auth login'
  no_api_calls
}

outside_work_tree() { #@test
  respond_all
  mkdir "$BATS_TEST_TMPDIR/plain"
  cd "$BATS_TEST_TMPDIR/plain" || return 1
  export GIT_CEILING_DIRECTORIES=$BATS_TEST_TMPDIR

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output --regexp '^ERROR: .*not a git repository'
  no_api_calls
}

no_remote() { #@test
  respond_all
  git remote remove origin

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: no git remote is configured'
  no_api_calls
}

two_remotes() { #@test
  respond_all
  git remote add upstream https://github.com/up/r.git

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: more than one git remote (origin, upstream); only a single remote is supported'
  no_api_calls
}

non_github_remote() { #@test
  respond_all
  git remote set-url origin https://gitlab.com/o/r.git

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output "ERROR: remote 'origin' (https://gitlab.com/o/r.git) is not a github.com repository; GitHub Enterprise and SSH host aliases are not supported"
  no_api_calls
}

repo_view_fails() { #@test
  respond_all
  fake_gh_respond repo-view '' 1 'GraphQL: Could not resolve to a Repository'

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: GraphQL: Could not resolve to a Repository'
  no_api_calls
}

happy_path_format() { #@test
  respond_all

  run_ok

  run cat "$CONTEXT"
  assert_output "REPOSITORY: o/r
DEFAULT_BRANCH: main
DEFAULT_BRANCH_SHA: $HEAD_SHA
LOCAL_HEAD: $HEAD_SHA
HEAD_MATCHES_DEFAULT: yes
LATEST_RELEASE: v1.2.3
LATEST_RELEASE_LOCAL: no

ADVISORIES:
- GHSA-3jm5-vwf4-pjwv | draft | high | CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:L/A:N | -/r | >= asc0.3.0, <=asc0.5.24 | - | CWE-22, CWE-918 | finder-1:finder, dev-2:remediation_developer | Path traversal in the proxy
- GHSA-5555-6666-7777 | triage | - | - | - | - | - | - | - | Header | leak"
}

uses_canonical_repo_name() { #@test
  respond_all
  git remote set-url origin git@github.com:O/R.git

  run_ok

  run grep -c '^REPOSITORY: o/r$' "$CONTEXT"
  assert_output 1
}

head_differs_from_default() { #@test
  respond_all 0123456789abcdef0123456789abcdef01234567

  run_ok

  run grep '^HEAD_MATCHES_DEFAULT:' "$CONTEXT"
  assert_output 'HEAD_MATCHES_DEFAULT: no'
}

no_release() { #@test
  respond_all
  fake_gh_respond api_repos_o_r_releases_latest '' 1 'gh: Not Found (HTTP 404)'

  run_ok

  run grep '^LATEST_RELEASE' "$CONTEXT"
  assert_output 'LATEST_RELEASE: none
LATEST_RELEASE_LOCAL: n/a'
}

release_error_other_than_404() { #@test
  respond_all
  fake_gh_respond api_repos_o_r_releases_latest '' 1 'gh: Server Error (HTTP 500)'

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: gh: Server Error (HTTP 500)'
}

local_release_tag() { #@test
  respond_all
  git tag v1.2.3

  run_ok

  run grep '^LATEST_RELEASE_LOCAL:' "$CONTEXT"
  assert_output 'LATEST_RELEASE_LOCAL: yes'
}

no_advisories() { #@test
  respond_all
  fake_gh_respond 'api_repos_o_r_security-advisories?per_page=100' '[]'

  run_ok

  run sed -n '/^ADVISORIES:$/,$p' "$CONTEXT"
  assert_output 'ADVISORIES:
- none'
}

strips_carriage_returns() { #@test
  respond_all

  run_ok

  run grep -c $'\r' "$CONTEXT"
  assert_output 0
}

summary_with_separator_stays_last() { #@test
  respond_all
  fake_gh_respond 'api_repos_o_r_security-advisories?per_page=100' \
    '[{"ghsa_id":"GHSA-2222-3333-4444","state":"draft","severity":"low","summary":"A | B | C","vulnerabilities":[],"cwe_ids":[],"credits":[]}]'

  run_ok

  run grep '^- GHSA-2222-3333-4444 ' "$CONTEXT"
  assert_output '- GHSA-2222-3333-4444 | draft | low | - | - | - | - | - | - | A | B | C'
}

advisory_list_fails() { #@test
  respond_all
  fake_gh_respond 'api_repos_o_r_security-advisories?per_page=100' '' 1 'gh: Forbidden (HTTP 403)'

  run --separate-stderr "$SCRIPT"

  assert_success
  assert_output 'ERROR: gh: Forbidden (HTTP 403)'
}

only_gets() { #@test
  respond_all

  run_ok

  run grep -cE -- '--method|-X' "$FAKE_GH_DIR/calls.log"
  assert_output 0
}
