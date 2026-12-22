#!/usr/bin/env bash
# The backticks in expected messages are literal.
# shellcheck disable=SC2016,SC2154

load "test_helper/common"
load "test_helper/git_repo"

PR_URL=https://github.com/o/r/pull/7
INLINE=api_POST_repos_o_r_pulls_7_comments
PLAIN=api_POST_repos_o_r_issues_7_comments

setup() {
  common_setup
  use_fake_gh
  printf '#!/usr/bin/env bash\necho "$@" >>"$FAKE_GH_DIR/sleeps.log"\n' >"$BATS_TEST_TMPDIR/fake-bin/sleep"
  chmod +x "$BATS_TEST_TMPDIR/fake-bin/sleep"
  SCRIPT="$SKILLS_DIR/pr-review/scripts/post-change-requests"
  INPUT="$BATS_TEST_TMPDIR/input"
  mkdir "$INPUT"

  # The state at HEAD that fixtures/pr-review/pr_files.json describes.
  repo_init
  mkdir src "my docs"
  {
    text_lines 4
    printf 'five\nextra\n'
    text_lines 20 | sed -e '1,5d' -e '16d'
  } >src/a.py
  text_lines 3 >big.bin
  text_lines 3 2='  indented' >"new name.py"
  text_lines 3 >"my docs/b#1.md"
  text_lines 3 >same.py
  commit_all head
  HEAD_SHA=$(git rev-parse HEAD)

  fake_gh_respond auth '{"hosts":{"github.com":[{"login":"reviewer","active":true}]}}'
  fake_gh_respond pr-view "{\"headRefOid\":\"$HEAD_SHA\"}"
  fake_gh_respond api_repos_o_r_pulls_7_files \
    "$(<"$BATS_TEST_DIRNAME/fixtures/pr-review/pr_files.json")"
  fake_gh_respond api_repos_o_r_pulls_7_comments '[[]]'
  fake_gh_respond api_repos_o_r_issues_7_comments '[[]]'
  fake_gh_respond "$INLINE" "{\"html_url\":\"$PR_URL#discussion_r1\"}"
  fake_gh_respond "$PLAIN" "{\"html_url\":\"$PR_URL#issuecomment-1\"}"
}

# finding LABEL [LOCATION_JSON] — add a finding to the input folder, with a
# numbered body file.
finding() {
  local label=$1 location=${2:-'{}'} n entries='[]'
  if [[ -e $INPUT/comments.json ]]; then
    entries=$(<"$INPUT/comments.json")
  fi
  n=$(jq length <<<"$entries")
  printf 'This is change request [%s].\n\nProblem %s with `code`.\n' "$label" "$label" >"$INPUT/0$n-$label.md"
  jq --arg label "$label" --arg file "0$n-$label.md" --argjson location "$location" \
    '. + [{label: $label, body_file: $file} + $location]' <<<"$entries" >"$INPUT/comments.json"
}

# at PATH LINE SIDE TEXT — print location JSON.
at() {
  jq -n --arg path "$1" --argjson line "$2" --arg side "$3" --arg text "$4" \
    '{path: $path, line: $line, side: $side, line_text: $text}'
}

run_script() {
  run --separate-stderr "$SCRIPT" "$@"
  assert_success
  assert_equal "$stderr" ""
}

# assert_request KEY N JSON — compare the Nth request body sent to KEY.
assert_request() {
  diff -u <(jq -S . <<<"$3") <(jq -S . <"$FAKE_GH_DIR/$1.$2.input")
}

# Leaves $output alone. calls.log is absent when no gh call was made.
assert_no_post() {
  if [[ -e $FAKE_GH_DIR/calls.log && $(<"$FAKE_GH_DIR/calls.log") == *"--method POST"* ]]; then
    echo "unexpected POST:" >&2
    cat "$FAKE_GH_DIR/calls.log" >&2
    return 1
  fi
}

# assert_fails_with TEXT — the run prints a single FAIL line containing TEXT,
# and posts nothing.
assert_fails_with() {
  run_script "$PR_URL" "$INPUT"
  assert_equal "${#lines[@]}" 1
  assert_output --regexp '^POST-CHANGE-REQUESTS: FAIL — '
  assert_output --partial "$1"
  assert_no_post
}

# comment LABEL URL [BODY] — print an existing comment by the current user.
comment() {
  # Not inside "${3:-...}": $'...' does not quote there, so Bash would run `code`.
  local default_body=$'This is change request ['"$1"$'].\n\nProblem '"$1"$' with `code`.'
  jq -n --arg body "${3:-$default_body}" --arg url "$2" \
    '{user: {login: "reviewer"}, html_url: $url, body: $body}'
}

# --- Arguments and environment ---

help_flag() { #@test
  run_script -h

  assert_output --partial 'Usage: post-change-requests [-h] [--plain] PR_URL INPUT_DIR'
}

wrong_arg_count() { #@test
  run_script "$PR_URL"

  assert_output 'ERROR: post-change-requests takes exactly two positional arguments: PR_URL INPUT_DIR'
}

invalid_pr_url() { #@test
  run_script https://github.com/o/r/issues/7 "$INPUT"

  assert_output 'ERROR: not a GitHub PR URL: https://github.com/o/r/issues/7'
}

preflight_failure_relayed() { #@test
  finding C1
  use_path_without_gh

  run_script "$PR_URL" "$INPUT"

  assert_output 'ERROR: gh CLI not found. Install it: https://cli.github.com/'
}

api_errors() { #@test
  finding C1
  local key
  for key in api_repos_o_r_issues_7_comments api_repos_o_r_pulls_7_comments api_repos_o_r_pulls_7_files pr-view; do
    fake_gh_respond "$key" '' 1 "HTTP 500 $key"

    run_script "$PR_URL" "$INPUT"

    assert_output "ERROR: HTTP 500 $key"
  done
  assert_no_post
}

# --- Comment types ---

inline_comments() { #@test
  finding C1 "$(at src/a.py 5 RIGHT five)"
  finding M1 "$(at src/a.py 17 RIGHT ' 17 ')"
  finding M2 "$(at src/a.py 16 LEFT 16)"
  finding m1 "$(at gone.py 2 LEFT 'old two')"
  fake_gh_respond_nth "$INLINE" 2 "{\"html_url\":\"$PR_URL#discussion_r2\"}"

  run_script "$PR_URL" "$INPUT"

  assert_output "POSTED [C1] inline $PR_URL#discussion_r1
POSTED [M1] inline $PR_URL#discussion_r2
POSTED [M2] inline $PR_URL#discussion_r1
POSTED [m1] inline $PR_URL#discussion_r1
POST-CHANGE-REQUESTS: DONE — 4 posted, 0 skipped"
  assert_request "$INLINE" 1 "{\"body\":\"This is change request [C1].\n\nProblem C1 with \`code\`.\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"line\":5,\"side\":\"RIGHT\"}"
  assert_request "$INLINE" 2 "{\"body\":\"This is change request [M1].\n\nProblem M1 with \`code\`.\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"line\":17,\"side\":\"RIGHT\"}"
  assert_request "$INLINE" 3 "{\"body\":\"This is change request [M2].\n\nProblem M2 with \`code\`.\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"line\":16,\"side\":\"LEFT\"}"
  assert_request "$INLINE" 4 "{\"body\":\"This is change request [m1].\n\nProblem m1 with \`code\`.\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"gone.py\",\"line\":2,\"side\":\"LEFT\"}"

  # One second between POSTs, none before the first.
  run cat "$FAKE_GH_DIR/sleeps.log"
  assert_output "$(printf '1\n1\n1')"
}

file_comments() { #@test
  finding C1 "$(at src/a.py 1 RIGHT 1)"
  finding C2 "$(at big.bin 2 RIGHT 2)"
  finding M1 '{"path":"src/a.py"}'
  finding M2 "$(at big.bin 9 LEFT 'cannot be checked')"

  run_script "$PR_URL" "$INPUT"

  assert_line --index 0 "POSTED [C1] file $PR_URL#discussion_r1"
  assert_line --index 4 'POST-CHANGE-REQUESTS: DONE — 4 posted, 0 skipped'
  local blob="https://github.com/o/r/blob/$HEAD_SHA"
  assert_request "$INLINE" 1 "{\"body\":\"This is change request [C1].\n\nProblem C1 with \`code\`.\n\nLocation: $blob/src/a.py#L1\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"subject_type\":\"file\"}"
  assert_request "$INLINE" 2 "{\"body\":\"This is change request [C2].\n\nProblem C2 with \`code\`.\n\nLocation: $blob/big.bin#L2\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"big.bin\",\"subject_type\":\"file\"}"
  assert_request "$INLINE" 3 "{\"body\":\"This is change request [M1].\n\nProblem M1 with \`code\`.\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"subject_type\":\"file\"}"
  assert_request "$INLINE" 4 "{\"body\":\"This is change request [M2].\n\nProblem M2 with \`code\`.\n\nLocation: \`big.bin\`\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"big.bin\",\"subject_type\":\"file\"}"
}

plain_comments() { #@test
  finding C1 "$(at 'my docs/b#1.md' 2 RIGHT 2)"
  finding C2 '{"path":"same.py"}'
  finding M1
  finding M2 '{"path":"never/existed.py"}'

  run_script "$PR_URL" "$INPUT"

  assert_line --index 0 "POSTED [C1] plain $PR_URL#issuecomment-1"
  local blob="https://github.com/o/r/blob/$HEAD_SHA"
  assert_request "$PLAIN" 1 "{\"body\":\"This is change request [C1].\n\nProblem C1 with \`code\`.\n\nLocation: $blob/my%20docs/b%231.md#L2\"}"
  assert_request "$PLAIN" 2 "{\"body\":\"This is change request [C2].\n\nProblem C2 with \`code\`.\n\nLocation: $blob/same.py\"}"
  assert_request "$PLAIN" 3 "{\"body\":\"This is change request [M1].\n\nProblem M1 with \`code\`.\"}"
  assert_request "$PLAIN" 4 "{\"body\":\"This is change request [M2].\n\nProblem M2 with \`code\`.\n\nLocation: \`never/existed.py\`\"}"
}

works_from_a_subfolder() { #@test
  finding C1 "$(at src/a.py 5 RIGHT five)"
  cd src || return

  run_script "$PR_URL" "$INPUT"

  assert_line "POSTED [C1] inline $PR_URL#discussion_r1"
}

patches_over_one_mebibyte() { #@test
  jq -n '[[
    {filename: "huge.txt", patch: ("@@ -0,0 +1,20000 @@\n" + ([range(20000) | "+" + ("x" * 80)] | join("\n")))},
    {filename: "src/a.py", patch: "@@ -5 +5 @@\n-5\n+five"}
  ]]' >"$FAKE_GH_DIR/api_repos_o_r_pulls_7_files.stdout"
  (($(wc -c <"$FAKE_GH_DIR/api_repos_o_r_pulls_7_files.stdout") > 1048576))
  finding C1 "$(at src/a.py 5 RIGHT five)"

  run_script "$PR_URL" "$INPUT"

  assert_line "POSTED [C1] inline $PR_URL#discussion_r1"
}

# --- Validation ---

rejects_bad_comments_json() { #@test
  assert_fails_with 'comments.json is not a readable file'

  local json
  for json in '[]' '{}' '' '[] []'; do
    printf '%s' "$json" >"$INPUT/comments.json"
    assert_fails_with 'comments.json must hold one non-empty JSON array'
  done

  echo '[{' >"$INPUT/comments.json"
  assert_fails_with 'comments.json is not valid JSON'

  echo '["x"]' >"$INPUT/comments.json"
  assert_fails_with 'entry 1 is not an object'
}

# rejects_location JSON TEXT
rejects_location() {
  rm -f "${INPUT:?}"/*
  finding C1 "$1"
  assert_fails_with "$2"
}

rejects_bad_fields() { #@test
  rejects_location '{"label":"X1"}' 'entry 1 has an invalid `label` ("X1")'
  rejects_location '{"label":"C"}' 'entry 1 has an invalid `label` ("C")'
  rejects_location '{"start_line":1}' '[C1] has unknown fields: "start_line"'
  rejects_location '{"body_file":null}' '[C1] needs a `body_file`'
  rejects_location '{"body_file":"../C1.md"}' '[C1] needs a `body_file`'
  rejects_location '{"body_file":"missing.md"}' '[C1] has a `body_file` that is not a readable regular file'
  rejects_location '{"path":"/src/a.py"}' '[C1] has an invalid `path`'
  rejects_location '{"path":"../a.py"}' '[C1] has an invalid `path`'
  rejects_location '{"path":"src/a.py","line":5}' 'together or not at all'
  rejects_location '{"line":5,"side":"RIGHT","line_text":"five"}' '[C1] has a `line` but no `path`'
  rejects_location "$(at src/a.py 0 RIGHT five)" 'not a positive integer'
  rejects_location "$(at src/a.py '"5"' RIGHT five)" 'not a positive integer'
  rejects_location "$(at src/a.py 5 right five)" '`side` other than RIGHT or LEFT'
  rejects_location "$(at src/a.py 5 RIGHT '  ')" '`line_text` that is blank'
}

rejects_repeated_label() { #@test
  finding C1
  finding C1

  assert_fails_with '[C1] is used more than once'
}

rejects_bad_bodies() { #@test
  finding C1
  finding M1
  finding M2
  finding m1
  printf 'This is change request [C1]. More.\n\nText.\n' >"$INPUT/00-C1.md"
  printf 'This is change request [M1].\n\n  \n' >"$INPUT/01-M1.md"
  printf 'This is change request [m2].\n\nText.\n' >"$INPUT/02-M2.md"
  : >"$INPUT/03-m1.md"

  assert_fails_with '[C1] has a body whose first paragraph'
  assert_output --partial '[M1] has nothing after the first paragraph'
  assert_output --partial '[M2] has a body whose first paragraph'
  assert_output --partial '[m1] has a body whose first paragraph'
}

rejects_line_text_mismatch() { #@test
  finding C1 "$(at src/a.py 6 RIGHT five)"
  finding C2 "$(at src/a.py 999 RIGHT five)"
  finding C3 "$(at gone.py 1 RIGHT 'old one')"
  finding C4 "$(at src 1 RIGHT a.py)"
  finding M1 "$(at src/a.py 5 LEFT five)"
  finding M2 "$(at src/a.py 4 LEFT 4)"
  finding M3 "$(at src/a.py 5 RIGHT five)"
  # The old name of a renamed file, and a file the PR does not touch.
  finding M4 "$(at old.py 3 LEFT 3)"
  finding M5 "$(at same.py 3 LEFT 3)"

  assert_fails_with '[C1] `line_text` does not match src/a.py:6 (RIGHT), which is "extra"'
  assert_output --partial '[C2] `line_text` does not match src/a.py:999 (RIGHT)'
  assert_output --partial '[C3] `line_text` cannot match: gone.py is not a file at HEAD'
  assert_output --partial '[C4] `line_text` cannot match: src is not a file at HEAD'
  assert_output --partial '[M1] `line_text` does not match src/a.py:5 (LEFT), which is "5"'
  assert_output --partial '[M2] `line_text` does not match: the PR does not delete line 4 of src/a.py (LEFT)'
  refute_output --partial '[M3]'
  assert_output --partial '[M4] `line_text` cannot match: old.py is not a file in the PR (LEFT)'
  assert_output --partial '[M5] `line_text` cannot match: same.py is not a file in the PR (LEFT)'
}

rejects_reused_label() { #@test
  finding C1
  finding M1
  fake_gh_respond api_repos_o_r_pulls_7_comments \
    "[[$(comment M1 "$PR_URL#discussion_r5" $'This is change request [M1].\n\nSomething else.')]]"

  assert_fails_with "[M1] already has a comment with a different body: $PR_URL#discussion_r5"
  refute_output --partial '[C1]'
}

# --- Moved head and --plain ---

moved_head() { #@test
  local other=0000000000000000000000000000000000000001
  fake_gh_respond pr-view "{\"headRefOid\":\"$other\"}"
  finding C1 "$(at src/a.py 5 RIGHT five)"
  finding M1 "$(at src/a.py 4 LEFT 'not checked')"
  finding M2

  run_script "$PR_URL" "$INPUT"

  assert_output "POST-CHANGE-REQUESTS: FAIL — head moved: local HEAD $HEAD_SHA ≠ PR head $other"
  assert_no_post

  run_script --plain "$PR_URL" "$INPUT"

  assert_output "POSTED [C1] plain $PR_URL#issuecomment-1
POSTED [M1] plain $PR_URL#issuecomment-1
POSTED [M2] plain $PR_URL#issuecomment-1
POST-CHANGE-REQUESTS: DONE — 3 posted, 0 skipped"
  assert_request "$PLAIN" 1 "{\"body\":\"This is change request [C1].\n\nProblem C1 with \`code\`.\n\nLocation: https://github.com/o/r/blob/$HEAD_SHA/src/a.py#L5\"}"
  assert_request "$PLAIN" 2 "{\"body\":\"This is change request [M1].\n\nProblem M1 with \`code\`.\n\nLocation: \`src/a.py\`\"}"
}

plain_still_checks_right_lines() { #@test
  finding C1 "$(at src/a.py 6 RIGHT five)"

  run_script --plain "$PR_URL" "$INPUT"

  assert_output --partial 'FAIL — [C1] `line_text` does not match'
  assert_no_post
}

# --- Failures while posting, and reruns ---

falls_back_on_422() { #@test
  finding C1 "$(at src/a.py 5 RIGHT five)"
  finding M1 "$(at src/a.py 5 RIGHT five)"
  fake_gh_respond_nth "$INLINE" 1 '' 1 'gh: Validation Failed (HTTP 422)'
  fake_gh_respond_nth "$INLINE" 3 '' 1 'gh: Validation Failed (HTTP 422)'
  fake_gh_respond_nth "$INLINE" 4 '' 1 'gh: Validation Failed (HTTP 422)'

  run_script "$PR_URL" "$INPUT"

  assert_output "POSTED [C1] file $PR_URL#discussion_r1
POSTED [M1] plain $PR_URL#issuecomment-1
POST-CHANGE-REQUESTS: DONE — 2 posted, 0 skipped"
  local location="Location: https://github.com/o/r/blob/$HEAD_SHA/src/a.py#L5"
  assert_request "$INLINE" 2 "{\"body\":\"This is change request [C1].\n\nProblem C1 with \`code\`.\n\n$location\",
    \"commit_id\":\"$HEAD_SHA\",\"path\":\"src/a.py\",\"subject_type\":\"file\"}"
  assert_request "$PLAIN" 1 "{\"body\":\"This is change request [M1].\n\nProblem M1 with \`code\`.\n\n$location\"}"
}

stops_on_422_for_plain() { #@test
  finding C1
  finding M1
  fake_gh_respond "$PLAIN" '' 1 'gh: Validation Failed (HTTP 422)'

  run_script "$PR_URL" "$INPUT"

  assert_output 'ERROR: GitHub rejected [C1]: gh: Validation Failed (HTTP 422)'
  run grep -c -e '--method POST' "$FAKE_GH_DIR/calls.log"
  assert_output 1
}

stops_on_500_and_rerun_resumes() { #@test
  finding C1 "$(at src/a.py 5 RIGHT five)"
  finding M1 "$(at src/a.py 1 RIGHT 1)"
  finding M2
  fake_gh_respond_nth "$INLINE" 2 '' 1 'gh: Server Error (HTTP 500)'

  run_script "$PR_URL" "$INPUT"

  assert_equal "${#lines[@]}" 2
  assert_line --index 0 "POSTED [C1] inline $PR_URL#discussion_r1"
  assert_line --index 1 --partial 'ERROR: posting [M1] failed: gh: Server Error (HTTP 500)'
  [[ ! -e $FAKE_GH_DIR/$PLAIN.input ]]

  # What GitHub has now: [C1], with the line endings and spacing it may return.
  fake_gh_respond api_repos_o_r_pulls_7_comments \
    "[[$(comment C1 "$PR_URL#discussion_r1" $'This is change request [C1].\r\n\r\nProblem C1 with `code`.\r\n')]]"

  run_script "$PR_URL" "$INPUT"

  assert_output "SKIPPED [C1] already posted $PR_URL#discussion_r1
POSTED [M1] file $PR_URL#discussion_r1
POSTED [M2] plain $PR_URL#issuecomment-1
POST-CHANGE-REQUESTS: DONE — 2 posted, 1 skipped"
}

rerun_ignores_location_and_other_users() { #@test
  finding C1 "$(at src/a.py 5 RIGHT five)"
  finding M1
  fake_gh_respond api_repos_o_r_issues_7_comments "[[
    $(comment C1 "$PR_URL#issuecomment-3" $'This is change request [C1].\n\nProblem C1 with `code`.\n\nLocation: `src/a.py`'),
    $(comment M1 "$PR_URL#issuecomment-4" | jq '.user.login = "someone-else"')
  ]]"

  run_script "$PR_URL" "$INPUT"

  assert_output "SKIPPED [C1] already posted $PR_URL#issuecomment-3
POSTED [M1] plain $PR_URL#issuecomment-1
POST-CHANGE-REQUESTS: DONE — 1 posted, 1 skipped"
}

stops_on_unexpected_response() { #@test
  finding C1
  fake_gh_respond "$PLAIN" 'null'

  run_script "$PR_URL" "$INPUT"

  assert_output --partial 'ERROR: unexpected response from GitHub for [C1]'
}

input_folder_is_kept() { #@test
  finding C1
  local before
  before=$(cat "$INPUT"/*)

  run_script "$PR_URL" "$INPUT"

  assert_line 'POST-CHANGE-REQUESTS: DONE — 1 posted, 0 skipped'
  assert_equal "$(cat "$INPUT"/*)" "$before"
}
