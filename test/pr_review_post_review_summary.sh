#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

PR_URL=https://github.com/o/r/pull/7
POST=api_POST_repos_o_r_issues_7_comments

setup() {
  common_setup
  use_fake_gh
  SCRIPT="$SKILLS_DIR/pr-review/scripts/post-review-summary"

  # The current user has comments for C1 (inline), M1 and M2 (plain).
  fake_gh_respond auth '{"hosts":{"github.com":[{"login":"reviewer","active":true}]}}'
  fake_gh_respond api_repos_o_r_pulls_7 '{"user":{"login":"author","type":"User"}}'
  fake_gh_respond api_repos_o_r_pulls_7_comments "[[$(comment reviewer C1)]]"
  fake_gh_respond api_repos_o_r_issues_7_comments \
    "[[$(comment reviewer M1)],[$(comment reviewer M2),$(comment author m1)]]"
  fake_gh_respond "$POST" "{\"html_url\":\"$PR_URL#issuecomment-9\"}"
}

# comment LOGIN LABEL — print a change request comment.
comment() {
  jq -n --arg login "$1" --arg body "This is change request [$2]."$'\n\nText.' '{user: {login: $login}, body: $body}'
}

run_script() {
  run --separate-stderr "$SCRIPT" "$@"
  assert_success
  assert_equal "$stderr" ""
}

assert_no_post() {
  run -1 grep -e '--method POST' "$FAKE_GH_DIR/calls.log"
}

# assert_posted BODY — the request holds exactly this body and nothing else.
assert_posted() {
  diff -u <(jq -n --arg body "$1" '{body: $body}') <(jq . <"$FAKE_GH_DIR/$POST.input")
}

help_flag() { #@test
  run_script -h

  assert_output --partial 'Usage: post-review-summary [-h] PR_URL LABEL [LABEL...]'
}

argument_errors() { #@test
  run_script "$PR_URL"
  assert_output 'ERROR: post-review-summary requires a PR_URL and at least one LABEL'

  run_script https://github.com/o/r/issues/7 C1
  assert_output 'ERROR: not a GitHub PR URL: https://github.com/o/r/issues/7'

  run_script "$PR_URL" '[C1]'
  assert_output "ERROR: not a finding label: '[C1]'"
}

preflight_failure_relayed() { #@test
  use_path_without_gh

  run_script "$PR_URL" C1

  assert_output 'ERROR: gh CLI not found. Install it: https://cli.github.com/'
}

one_label() { #@test
  run_script "$PR_URL" C1

  assert_output "POST-REVIEW-SUMMARY: POSTED $PR_URL#issuecomment-9"
  assert_posted $'@author\n\nThanks for the PR! I finished the first round of review and made 1 change request.'
}

three_labels_counted_once_each() { #@test
  run_script "$PR_URL" C1 M1 M2 M1

  assert_output "POST-REVIEW-SUMMARY: POSTED $PR_URL#issuecomment-9"
  assert_posted $'@author\n\nThanks for the PR! I finished the first round of review and made 3 change requests.'
}

bot_author_is_not_mentioned() { #@test
  fake_gh_respond api_repos_o_r_pulls_7 '{"user":{"login":"renovate[bot]","type":"Bot"}}'

  run_script "$PR_URL" C1 M1

  assert_posted 'Thanks for the PR! I finished the first round of review and made 2 change requests.'
}

missing_comments() { #@test
  # [m1] has a comment, but from someone else.
  run_script "$PR_URL" C1 M3 m1

  assert_output 'POST-REVIEW-SUMMARY: FAIL — no comment found for [M3], [m1]'
  assert_no_post
}

second_run_skips() { #@test
  run_script "$PR_URL" C1
  local body
  body=$(jq -r .body <"$FAKE_GH_DIR/$POST.input")
  fake_gh_respond api_repos_o_r_issues_7_comments "$(jq -n --arg body "$body" --arg url "$PR_URL#issuecomment-9" \
    '[[{user: {login: "reviewer"}, html_url: $url, body: $body}]]')"
  : >"$FAKE_GH_DIR/calls.log"

  run_script "$PR_URL" C1

  assert_output "POST-REVIEW-SUMMARY: SKIPPED $PR_URL#issuecomment-9"
  assert_no_post
}

api_errors() { #@test
  local key
  for key in "$POST" api_repos_o_r_pulls_7 api_repos_o_r_issues_7_comments api_repos_o_r_pulls_7_comments; do
    fake_gh_respond "$key" '' 1 "HTTP 500 $key"

    run_script "$PR_URL" C1

    assert_output "ERROR: HTTP 500 $key"
  done
}
