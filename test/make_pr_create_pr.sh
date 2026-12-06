#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2154

load "test_helper/common"
load "test_helper/git_repo"

AUTH_OK='{"hosts":{"github.com":[{"login":"test-user","active":true}]}}'
REPO_VIEW_JQ='.nameWithOwner + " " + (.defaultBranchRef.name // "")'
PR_URL='https://github.com/o/r/pull/7'

setup() {
  common_setup
  # A fake `gh` with no responses: an unexpected call fails closed at
  # `_gh_preflight` instead of reaching the real, logged-in `gh`.
  use_fake_gh
  SCRIPT="$SKILLS_DIR/make-pr/scripts/create-pr"
  BARE="$BATS_TEST_TMPDIR/bare.git"
  MSG="$BATS_TEST_TMPDIR/msg/pr-message.md"

  git init -q --bare -b main "$BARE"
  repo_init
  echo a >a.txt
  commit_all root
  git remote add origin https://github.com/o/r.git
  # `git remote get-url` keeps reporting the GitHub URL; pushes land in $BARE.
  git config "url.$BARE.pushInsteadOf" https://github.com/o/r.git
  git checkout -q -b feature
  echo b >b.txt
  commit_all feature

  mkdir -p "$(dirname "$MSG")"
  write_msg 'Add b' 'Adds `b.txt`.'
}

# write_msg TITLE BODY
write_msg() {
  printf '%s\n\n%s\n' "$1" "$2" >"$MSG"
}

# gh_ok [DEFAULT_BRANCH [NAME_WITH_OWNER]]
# The fake `gh` logged in, with `repo view` reporting DEFAULT_BRANCH (default
# `main`) and NAME_WITH_OWNER (default `o/r`), and `pr create` succeeding with
# $PR_URL.
gh_ok() {
  fake_gh_respond auth "$AUTH_OK"
  fake_gh_respond repo-view "{\"nameWithOwner\":\"${2:-o/r}\",\"defaultBranchRef\":{\"name\":\"${1:-main}\"}}"
  fake_gh_respond pr-create "$PR_URL"$'\n'
}

run_script() {
  run --separate-stderr "$SCRIPT" "$@"
}

assert_line_out() {
  assert_success
  assert_output "$1"
}

assert_not_pushed() {
  run git --git-dir="$BARE" rev-parse -q --verify refs/heads/feature
  assert_failure
}

assert_no_gh_calls() {
  [[ ! -e $FAKE_GH_DIR/calls.log ]]
}

assert_refused() {
  assert_line_out "MAKE-PR: FAIL — refusing to open a PR from '$1' (the default branch or main/master); check out a feature branch first"
}

# expected_call ARG...
# The calls.log line fake `gh` writes for ARGs, quoted by the same bash.
expected_call() {
  bash -c 'printf -v line "%q " "$@"; printf "%s" "${line% }"' _ "$@"
}

help_flag() { #@test
  run_script -h

  assert_success
  assert_output --partial 'Usage: create-pr [-h] <message_file>'
}

wrong_arg_count() { #@test
  run_script
  assert_line_out 'ERROR: create-pr takes exactly one positional argument: <message_file>'

  run_script "$MSG" extra
  assert_line_out 'ERROR: create-pr takes exactly one positional argument: <message_file>'
}

message_file_missing() { #@test
  run_script "$BATS_TEST_TMPDIR/nope.md"

  assert_line_out "ERROR: malformed message file $BATS_TEST_TMPDIR/nope.md: not a readable regular file"
}

message_file_is_directory() { #@test
  run_script "$BATS_TEST_TMPDIR/msg"

  assert_line_out "ERROR: malformed message file $BATS_TEST_TMPDIR/msg: not a readable regular file"
}

message_file_empty_title() { #@test
  write_msg '  ' 'body'

  run_script "$MSG"

  assert_line_out "ERROR: malformed message file $MSG: line 1 (the title) is empty"
}

message_file_line2_not_empty() { #@test
  printf 'Title\nnot blank\nbody\n' >"$MSG"

  run_script "$MSG"

  assert_line_out "ERROR: malformed message file $MSG: line 2 must be empty"
}

message_file_empty_body() { #@test
  printf 'Title\n\n \n\n' >"$MSG"

  run_script "$MSG"

  assert_line_out "ERROR: malformed message file $MSG: the body (line 3 onward) is empty"

  printf 'Title\n' >"$MSG"

  run_script "$MSG"

  assert_line_out "ERROR: malformed message file $MSG: the body (line 3 onward) is empty"
}

not_a_git_repo() { #@test
  mkdir "$BATS_TEST_TMPDIR/empty"
  cd "$BATS_TEST_TMPDIR/empty" || return
  export GIT_CEILING_DIRECTORIES=$BATS_TEST_TMPDIR

  run_script "$MSG"

  assert_success
  assert_output --regexp '^ERROR: '
  assert_output --partial 'not a git repository'
  assert_equal "${#lines[@]}" 1
}

detached_head() { #@test
  git checkout -q --detach

  run_script "$MSG"

  assert_line_out 'MAKE-PR: FAIL — HEAD is detached; check out a feature branch first'
  assert_no_gh_calls
  assert_not_pushed
}

dirty_tree() { #@test
  echo changed >a.txt

  run_script "$MSG"

  assert_line_out 'MAKE-PR: FAIL — the working tree has uncommitted changes; commit, stash, or discard them first'
  assert_no_gh_calls
  assert_not_pushed
}

untracked_file() { #@test
  echo new >new.txt

  run_script "$MSG"

  assert_line_out 'MAKE-PR: FAIL — the working tree has uncommitted changes; commit, stash, or discard them first'
  assert_no_gh_calls
  assert_not_pushed
}

no_remote() { #@test
  git remote remove origin

  run_script "$MSG"

  assert_line_out 'MAKE-PR: FAIL — no git remote is configured'
  assert_no_gh_calls
  assert_not_pushed
}

two_remotes() { #@test
  git remote add upstream https://github.com/u/r.git

  run_script "$MSG"

  assert_line_out 'MAKE-PR: FAIL — more than one git remote (origin, upstream); only a single remote is supported'
  assert_no_gh_calls
  assert_not_pushed
}

non_github_remote() { #@test
  local url
  for url in https://gitlab.com/o/r.git git@github-work:o/r.git https://github.example.com/o/r \
    https://github.com/o/r/extra https://github.com/o 'https://github.com/o_x/r'; do
    git remote set-url origin "$url"

    run_script "$MSG"

    assert_line_out "MAKE-PR: FAIL — remote 'origin' ($url) is not a github.com repository; GitHub Enterprise and SSH host aliases are not supported"
  done
  assert_no_gh_calls
  assert_not_pushed
}

uses_remote_name_not_origin() { #@test
  git remote rename origin gh-remote
  gh_ok feature

  run_script "$MSG"

  assert_refused feature
  run cat "$FAKE_GH_DIR/calls.log"
  assert_line "$(expected_call repo view o/r --json nameWithOwner,defaultBranchRef --jq "$REPO_VIEW_JQ")"
}

accepted_url_forms() { #@test
  local url
  # `repo view` reports the current branch as default, so the script stops
  # before a push that pushInsteadOf would not redirect for these URLs.
  gh_ok feature
  for url in git@github.com:o/r.git git@github.com:o/r ssh://git@github.com/o/r.git ssh://git@github.com/o/r \
    https://github.com/o/r https://github.com/o/r.git https://github.com/o/r/ https://github.com/o/r.git/; do
    git remote set-url origin "$url"
    rm -f "$FAKE_GH_DIR/calls.log"

    run_script "$MSG"

    assert_refused feature
    run cat "$FAKE_GH_DIR/calls.log"
    assert_line "$(expected_call repo view o/r --json nameWithOwner,defaultBranchRef --jq "$REPO_VIEW_JQ")"
  done
  assert_not_pushed
}

gh_missing() { #@test
  use_path_without_gh

  run_script "$MSG"

  assert_line_out 'ERROR: gh CLI not found. Install it: https://cli.github.com/'
  assert_not_pushed
}

gh_too_old() { #@test
  fake_gh_respond auth '' 1 'unknown flag: --json'

  run_script "$MSG"

  assert_line_out "ERROR: gh CLI is too old (needs >= 2.81.0 for 'gh auth status --json'). Upgrade gh and try again."
  assert_not_pushed
}

gh_not_logged_in() { #@test
  fake_gh_respond auth '{"hosts":{}}'

  run_script "$MSG"

  assert_line_out 'ERROR: not logged into GitHub via gh. Run: gh auth login'
  assert_not_pushed
}

repo_view_fails() { #@test
  gh_ok
  fake_gh_respond repo-view '' 1 $'GraphQL: Could not resolve to a Repository\nwith the name o/r.'

  run_script "$MSG"

  assert_line_out 'ERROR: GraphQL: Could not resolve to a Repository with the name o/r.'
  assert_not_pushed
}

repo_view_empty_default_branch() { #@test
  gh_ok
  fake_gh_respond repo-view '{"nameWithOwner":"o/r","defaultBranchRef":null}'

  run_script "$MSG"

  assert_line_out 'ERROR: could not read the default branch of o/r'
  assert_not_pushed
}

repo_view_bad_canonical_name() { #@test
  local json
  gh_ok
  for json in '{"defaultBranchRef":{"name":"main"}}' '{"nameWithOwner":"o/r/x","defaultBranchRef":{"name":"main"}}'; do
    fake_gh_respond repo-view "$json"

    run_script "$MSG"

    assert_success
    assert_output --regexp '^ERROR: could not read the canonical name of o/r: '
  done
  assert_not_pushed
}

uses_canonical_repo_name() { #@test
  # GitHub resolves O/R-Old to o/r (case and rename), and `gh pr create`
  # prints the canonical URL.
  git remote set-url origin https://github.com/O/R-Old.git
  git config --add "url.$BARE.pushInsteadOf" https://github.com/O/R-Old.git
  gh_ok main o/r

  run_script "$MSG"

  assert_line_out "MAKE-PR: CREATED $PR_URL"
  [[ ! -e $MSG ]]
  run cat "$FAKE_GH_DIR/calls.log"
  assert_line "$(expected_call repo view O/R-Old --json nameWithOwner,defaultBranchRef --jq "$REPO_VIEW_JQ")"
  assert_line --partial "$(expected_call pr create --repo o/r --base main --head feature)"
}

refuses_reported_default_branch() { #@test
  gh_ok trunk
  git checkout -q -b trunk

  run_script "$MSG"

  assert_refused trunk
  run git --git-dir="$BARE" for-each-ref
  assert_output ''
}

refuses_main() { #@test
  gh_ok trunk
  git checkout -q main

  run_script "$MSG"

  assert_refused main
  run git --git-dir="$BARE" for-each-ref
  assert_output ''
}

push_rejected_non_fast_forward() { #@test
  gh_ok
  git checkout -q -b diverged main
  echo x >x.txt
  commit_all diverged
  git push -q "$BARE" diverged:refs/heads/feature
  git checkout -q feature
  git branch -q -D diverged

  run_script "$MSG"

  assert_success
  assert_output --regexp '^MAKE-PR: FAIL — git push failed: .*rejected'
  assert_equal "${#lines[@]}" 1
  [[ -f $MSG ]]
  run cat "$FAKE_GH_DIR/calls.log"
  refute_output --partial 'pr create'
}

pr_create_fails() { #@test
  gh_ok
  fake_gh_respond pr-create '' 1 \
    $'a pull request for branch "feature" into branch "main" already exists:\nhttps://github.com/o/r/pull/3\n'

  run_script "$MSG"

  assert_line_out "MAKE-PR: FAIL — pushed 'feature' but gh pr create failed: a pull request for branch \"feature\" into branch \"main\" already exists: https://github.com/o/r/pull/3"
  [[ -f $MSG ]]
}

success() { #@test
  local title='Fix `x` and $(touch pwned)'
  local body=$'Runs `make` and $(touch pwned2).\n\n```bash\necho "$HOME"\n```'
  gh_ok
  write_msg "$title" "$body"

  run_script "$MSG"

  assert_line_out "MAKE-PR: CREATED $PR_URL"
  [[ ! -e $MSG ]]
  [[ ! -e pwned && ! -e pwned2 ]]
  assert_equal "$(git --git-dir="$BARE" rev-parse refs/heads/feature)" "$(git rev-parse HEAD)"
  assert_equal "$(git rev-parse --abbrev-ref 'feature@{upstream}')" origin/feature
  run cat "$FAKE_GH_DIR/calls.log"
  assert_line "$(expected_call pr create --repo o/r --base main --head feature "--title=$title" "--body=$body")"
}

success_rerun_after_push() { #@test
  gh_ok
  git push -q "$BARE" HEAD:refs/heads/feature

  run_script "$MSG"

  assert_line_out "MAKE-PR: CREATED $PR_URL"
}

unexpected_pr_create_output() { #@test
  local out
  gh_ok
  for out in 'Created!' 'https://github.com/x/y/pull/7' 'https://github.com/o/r/pull/7x' ''; do
    fake_gh_respond pr-create "$out"

    run_script "$MSG"

    assert_line_out "ERROR: unexpected gh pr create output: $out"
    [[ -f $MSG ]]
  done
}

pr_url_is_last_non_empty_line() { #@test
  gh_ok
  fake_gh_respond pr-create $'Warning: 1 uncommitted change\n'"$PR_URL"$'\n\n'

  run_script "$MSG"

  assert_line_out "MAKE-PR: CREATED $PR_URL"
}

never_forces_or_skips_hooks() { #@test
  run grep -nE -- '--force|--no-verify|push .*-f( |$)' "$SCRIPT"

  assert_failure
}
