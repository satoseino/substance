#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2154

load "test_helper/common"

setup() {
  # lib/rw.sh targets Bash 5.1 and is not a skill script, so never run it on the
  # Bash 3.2 that SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")

  export HOME="$BATS_TEST_TMPDIR/home"
  export CALLS="$BATS_TEST_TMPDIR/calls"
  ORIGINS="$BATS_TEST_TMPDIR/origins"
  WS="$BATS_TEST_TMPDIR/workspace"
  FAKE_BIN="$BATS_TEST_TMPDIR/fake-rw-bin"
  mkdir -p "$HOME" "$CALLS" "$ORIGINS" "$WS/registry-working-docs" "$FAKE_BIN"

  _install_fakes
  export PATH="$FAKE_BIN:$PATH"
  use_fake_gh
}

# The fake fzf tells the project picker from the branch picker by its input. It
# prints $CALLS/<picker>.answer, or fails like a cancelled fzf if there is none.
# The fake uv and playwright-cli record the folder they run in and their arguments.
_install_fakes() {
  cat >"$FAKE_BIN/fzf" <<'EOF'
#!/usr/bin/env bash
input=$(cat)
picker=branches
if grep -qx 'jarvis-registry' <<<"$input"; then
  picker=projects
fi
printf '%s\n' "$input" >"$CALLS/$picker.input"
printf '%s\n' "$@" >"$CALLS/$picker.args"
[[ -e $CALLS/$picker.answer ]] || exit 130
cat "$CALLS/$picker.answer"
EOF

  local tool
  for tool in uv playwright-cli; do
    cat >"$FAKE_BIN/$tool" <<'EOF'
#!/usr/bin/env bash
echo "${PWD##*/}: $*" >>"$CALLS/${0##*/}"
EOF
  done

  chmod +x "$FAKE_BIN"/*
}

# answer PICKER LINE...: what the user picks in the projects or branches picker.
answer() {
  local picker=$1
  shift
  printf '%s\n' "$@" >"$CALLS/$picker.answer"
}

# make_repo REPO: a bare origin and its main checkout in the workspace.
make_repo() {
  local repo=$1
  git init -q --bare "$ORIGINS/$repo.git"
  git -C "$ORIGINS/$repo.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$ORIGINS/$repo.git" "$WS/$repo" 2>/dev/null
  git -C "$WS/$repo" symbolic-ref HEAD refs/heads/main
  git -C "$WS/$repo" commit -q --allow-empty -m "initial"
  git -C "$WS/$repo" push -q -u origin main
}

# add_worktree REPO NAME: a review worktree on its parking branch.
add_worktree() {
  git -C "$WS/$1" worktree add -q "../$2" -b "parking/$2" main
}

# advance_origin REPO [BRANCH]: push a new commit from another clone.
advance_origin() {
  local repo=$1 branch=${2:-main} clone="$BATS_TEST_TMPDIR/clone-$1"
  git clone -q "$ORIGINS/$repo.git" "$clone"
  git -C "$clone" switch -q -C "$branch"
  git -C "$clone" commit -q --allow-empty -m "upstream change"
  git -C "$clone" push -q origin "$branch"
  rm -rf "$clone"
}

# add_artifacts DIR: what `rw renew` deletes for msp-support-agent.
add_artifacts() {
  mkdir -p "$1/build" "$1/build-artifacts"
  touch "$1/build/file" "$1/build-artifacts/file" "$1/.coverage"
}

# rw_in DIR ARG...: run rw in DIR of the workspace, in a new bash.
rw_in() {
  shell_in "$1" 'rw "$@"' "${@:2}"
}

# shell_in DIR SCRIPT [ARG...]: run SCRIPT in DIR after sourcing lib/rw.sh.
shell_in() {
  local dir=$1 script=$2
  shift 2
  (cd "$WS/$dir" && bash -c "source '$SUBSTANCE_DIR/lib/rw.sh'; $script" bash "$@")
}

head_of() {
  git -C "$WS/$1" rev-parse HEAD
}

assert_on_branch() {
  assert_equal "$(git -C "$WS/$1" branch --show-current)" "$2"
}

assert_artifacts_removed() {
  local name
  for name in build build-artifacts .coverage; do
    [[ ! -e $WS/$1/$name ]] || fail "$1/$name was not removed"
  done
}

assert_artifacts_kept() {
  local name
  for name in build build-artifacts .coverage; do
    [[ -e $WS/$1/$name ]] || fail "$1/$name was removed"
  done
}

assert_not_called() {
  [[ ! -e $CALLS/$1 ]] || fail "$1 was called: $(<"$CALLS/$1")"
}

pickers_list_projects_in_order() { #@test
  local subcommand
  for subcommand in new renew branch; do
    rm -f "$CALLS/projects.input"
    run rw_in . "$subcommand"

    assert_success
    assert_equal "$(<"$CALLS/projects.input")" $'jarvis-registry\nmsp-support-agent\njarvis-registry-cli'
  done
}

project_multi_select_requires_a_tick() { #@test
  run rw_in . branch

  run cat "$CALLS/projects.args"
  assert_line -- '-m'
  assert_line 'enter,double-click:transform:[ "$FZF_SELECT_COUNT" -gt 0 ] && echo accept || echo abort'
  refute_output --partial 'select-all'
}

empty_project_selection_touches_no_repo() { #@test
  make_repo jarvis-registry
  advance_origin jarvis-registry
  local before subcommand
  before=$(head_of jarvis-registry)

  for subcommand in renew branch; do
    run rw_in . "$subcommand"

    assert_success
    assert_output 'No project selected'
  done
  assert_equal "$(head_of jarvis-registry)" "$before"
  assert_not_called uv
}

new_creates_msp_worktrees() { #@test
  make_repo msp-support-agent
  answer projects msp-support-agent

  local name
  for name in msp-foo-reviews msp-foo-reviews-2; do
    run rw_in . new <<<"$name"

    assert_success
    assert_on_branch "$name" "parking/$name"
  done
}

# assert_new_rejects REPO NAME...
assert_new_rejects() {
  local repo=$1 name
  shift
  make_repo "$repo"
  answer projects "$repo"

  for name in "$@"; do
    # The empty second line cancels.
    run rw_in . new <<<"$name"$'\n'

    assert_success
    assert_output --partial "'$name' does not match"
    assert_output --partial 'Cancelled'
    [[ ! -e $WS/$name ]] || fail "$name was created"
  done
}

new_rejects_invalid_msp_names() { #@test
  assert_new_rejects msp-support-agent msp-foo-review foo-reviews
}

new_rejects_reserved_prefixes_for_registry() { #@test
  assert_new_rejects jarvis-registry msp-foo-reviews cli-foo-reviews

  assert_output --partial 'not starting with cli- or msp-'
}

new_keeps_cli_names_without_number() { #@test
  assert_new_rejects jarvis-registry-cli cli-foo-reviews-2 foo-reviews

  run rw_in . new <<<"cli-foo-reviews"

  assert_success
  assert_on_branch cli-foo-reviews parking/cli-foo-reviews
}

bootstrap_links_only_working_docs_for_msp() { #@test
  make_repo msp-support-agent
  add_worktree msp-support-agent msp-foo-reviews

  run rw_in msp-foo-reviews bootstrap

  assert_success
  assert_equal "$(find "$WS/msp-foo-reviews" -type l)" "$WS/msp-foo-reviews/.working-docs"
  assert_equal "$(readlink "$WS/msp-foo-reviews/.working-docs")" ../registry-working-docs/
  assert_not_called playwright-cli
}

bootstrap_links_all_files_for_registry() { #@test
  make_repo jarvis-registry
  add_worktree jarvis-registry foo-reviews

  run rw_in foo-reviews bootstrap

  assert_success
  local name
  for name in .env .env.no-db .env.mongodb docker-compose.sei.yml docker-compose.no-db.yml; do
    assert_equal "$(readlink "$WS/foo-reviews/$name")" "../registry-docker-compose/$name"
  done
  assert_equal "$(readlink "$WS/foo-reviews/.working-docs")" ../registry-working-docs/
  assert_equal "$(find "$WS/foo-reviews" -type l | wc -l | tr -d ' ')" 6
  assert_equal "$(<"$CALLS/playwright-cli")" 'foo-reviews: install --skills'
}

bootstrap_twice_creates_no_stray_link() { #@test
  make_repo jarvis-registry
  add_worktree jarvis-registry foo-reviews

  # The env files do not exist, so their links are dangling.
  run rw_in foo-reviews bootstrap
  assert_success
  run rw_in foo-reviews bootstrap

  assert_success
  refute_output --partial 'File exists'
  assert_equal "$(ls -A "$WS/registry-working-docs")" ''
}

bootstrap_fails_when_linking_fails() { #@test
  make_repo jarvis-registry-cli
  add_worktree jarvis-registry-cli cli-foo-reviews
  printf '#!/usr/bin/env bash\nexit 1\n' >"$FAKE_BIN/ln"
  chmod +x "$FAKE_BIN/ln"

  run rw_in cli-foo-reviews bootstrap

  assert_failure 1
}

renew_msp_cleans_and_rebases() { #@test
  make_repo msp-support-agent
  add_worktree msp-support-agent msp-foo-reviews
  add_worktree msp-support-agent msp-foo-reviews-2
  add_artifacts "$WS"
  add_artifacts "$WS/msp-support-agent"
  add_artifacts "$WS/msp-foo-reviews"
  add_artifacts "$WS/msp-foo-reviews-2"
  advance_origin msp-support-agent
  answer projects msp-support-agent

  run rw_in . renew <<<$'y\ny'

  assert_success
  local dir
  for dir in msp-support-agent msp-foo-reviews msp-foo-reviews-2; do
    assert_artifacts_removed "$dir"
    assert_equal "$(head_of "$dir")" "$(git -C "$ORIGINS/msp-support-agent.git" rev-parse main)"
  done
  assert_artifacts_kept .
  assert_not_called uv
}

renew_cli_rebases_without_cleanup() { #@test
  make_repo jarvis-registry-cli
  add_worktree jarvis-registry-cli cli-foo-reviews
  add_artifacts "$WS/jarvis-registry-cli"
  add_artifacts "$WS/cli-foo-reviews"
  advance_origin jarvis-registry-cli
  answer projects jarvis-registry-cli

  run rw_in . renew <<<$'y\ny'

  assert_success
  assert_equal "$(head_of cli-foo-reviews)" "$(git -C "$ORIGINS/jarvis-registry-cli.git" rev-parse main)"
  assert_artifacts_kept jarvis-registry-cli
  assert_artifacts_kept cli-foo-reviews
  assert_not_called uv
}

renew_skips_worktree_off_its_parking_branch() { #@test
  make_repo msp-support-agent
  add_worktree msp-support-agent msp-foo-reviews
  git -C "$WS/msp-foo-reviews" switch -q -c feature
  add_artifacts "$WS/msp-foo-reviews"
  advance_origin msp-support-agent
  answer projects msp-support-agent
  local before
  before=$(head_of msp-foo-reviews)

  run rw_in . renew <<<$'y\nn'

  assert_on_branch msp-foo-reviews feature
  assert_equal "$(head_of msp-foo-reviews)" "$before"
  assert_artifacts_kept msp-foo-reviews
}

renew_registry_ignores_other_projects_folders() { #@test
  make_repo jarvis-registry
  # On their own parking branches, so only their names can exclude them.
  local name
  for name in foo-reviews foo-reviews-2 foo-reviews-old msp-foo-reviews cli-foo-reviews; do
    add_worktree jarvis-registry "$name"
  done
  advance_origin jarvis-registry
  answer projects jarvis-registry
  local before
  before=$(head_of jarvis-registry)

  run rw_in . renew <<<$'y\ny'

  assert_success
  assert_equal "$(sort "$CALLS/uv")" "foo-reviews-2: run poe -q cleanup-artifacts
foo-reviews: run poe -q cleanup-artifacts
jarvis-registry: run poe -q cleanup-artifacts"
  for name in foo-reviews-old msp-foo-reviews cli-foo-reviews; do
    assert_equal "$(head_of "$name")" "$before"
  done
  for name in foo-reviews foo-reviews-2; do
    assert_equal "$(head_of "$name")" "$(head_of jarvis-registry)"
  done
}

renew_without_worktrees_still_deletes_branches() { #@test
  make_repo msp-support-agent
  git -C "$WS/msp-support-agent" branch old-1
  git -C "$WS/msp-support-agent" branch old-2
  git -C "$WS/msp-support-agent" branch parking/msp-foo-reviews
  answer projects msp-support-agent
  answer branches old-1

  run rw_in . renew <<<$'y\ny'

  assert_success
  assert_output --partial 'No worktree directories found'
  assert_equal "$(<"$CALLS/branches.input")" $'old-1\nold-2'
  assert_equal "$(git -C "$WS/msp-support-agent" branch --format='%(refname:short)')" \
    $'main\nold-2\nparking/msp-foo-reviews'

  run cat "$CALLS/branches.args"
  assert_line 'load:select-all'
}

renew_without_candidates_opens_no_branch_picker() { #@test
  make_repo msp-support-agent
  answer projects msp-support-agent

  run rw_in . renew <<<$'y\ny'

  assert_success
  assert_output --partial 'No branches to delete'
  assert_not_called branches.args
}

renew_runs_each_selected_project() { #@test
  make_repo msp-support-agent
  make_repo jarvis-registry-cli
  answer projects msp-support-agent jarvis-registry-cli

  run rw_in . renew <<<$'y\ny'

  assert_success
  assert_line '== msp-support-agent =='
  assert_line '== jarvis-registry-cli =='
}

# run_sync REPO WORKTREE [BRANCH]: sync, then print the folder of the venv that
# is active in the calling shell.
run_sync() {
  local repo=$1 worktree=$2
  shift 2
  make_repo "$repo"
  add_worktree "$repo" "$worktree"
  advance_origin "$repo" feature
  mkdir -p "$WS/$worktree/.venv/bin"
  echo 'ACTIVE_VENV=${PWD##*/}' >"$WS/$worktree/.venv/bin/activate"

  run shell_in "$worktree" 'rw sync "$@" || exit; echo "venv=${ACTIVE_VENV-none}"' "$@"
}

sync_activates_venv_for_python_projects() { #@test
  run_sync jarvis-registry foo-reviews
  assert_success
  assert_line 'venv=foo-reviews'

  run_sync msp-support-agent msp-foo-reviews feature
  assert_success
  assert_line 'venv=msp-foo-reviews'
  assert_on_branch msp-foo-reviews feature

  assert_equal "$(<"$CALLS/uv")" $'foo-reviews: sync\nmsp-foo-reviews: sync'
}

sync_skips_venv_for_cli() { #@test
  run_sync jarvis-registry-cli cli-foo-reviews feature

  assert_success
  assert_line 'venv=none'
  assert_on_branch cli-foo-reviews feature
  assert_not_called uv
}

sync_returns_failed_pull_for_cli() { #@test
  run_sync jarvis-registry-cli cli-foo-reviews feature
  assert_success

  # The upstream branch is gone, so `git pull` has nothing to merge.
  git -C "$ORIGINS/jarvis-registry-cli.git" branch -q -D feature
  run rw_in cli-foo-reviews sync

  assert_failure 1
  assert_output --partial 'no such ref was fetched'
}

sync_rejects_missing_remote_branch() { #@test
  run_sync msp-support-agent msp-foo-reviews no-such-branch

  assert_failure 1
  assert_output --partial "The remote branch 'no-such-branch' does not exist."
  assert_not_called uv
}

park_checks_out_main_or_parking_branch() { #@test
  local repo worktree
  while read -r repo worktree; do
    make_repo "$repo"
    add_worktree "$repo" "$worktree"
    git -C "$WS/$repo" switch -q -c feature-1
    git -C "$WS/$worktree" switch -q -c feature-2

    run rw_in "$repo" park
    assert_success
    assert_on_branch "$repo" main

    run rw_in "$worktree" park
    assert_success
    assert_on_branch "$worktree" "parking/$worktree"
  done <<'EOF'
jarvis-registry foo-reviews
msp-support-agent msp-foo-reviews
jarvis-registry-cli cli-foo-reviews
EOF
}

branch_lists_each_selected_project() { #@test
  local repo
  for repo in jarvis-registry msp-support-agent jarvis-registry-cli; do
    make_repo "$repo"
    git -C "$WS/$repo" branch "only-in-$repo"
  done

  answer projects jarvis-registry msp-support-agent jarvis-registry-cli
  run rw_in . branch
  assert_success
  for repo in jarvis-registry msp-support-agent jarvis-registry-cli; do
    assert_line "== $repo =="
    assert_line "  only-in-$repo"
  done

  answer projects msp-support-agent
  run rw_in . branch
  assert_success
  assert_output $'* main\n  only-in-msp-support-agent'
}

pr_is_refused_for_msp() { #@test
  make_repo msp-support-agent
  add_worktree msp-support-agent msp-foo-reviews

  local dir
  for dir in msp-foo-reviews msp-support-agent; do
    run rw_in "$dir" pr https://github.com/origins/msp-support-agent/pull/1

    assert_failure 1
    assert_output --partial 'rw sync'
    refute_output --partial 'linked git worktree'
    [[ ! -e $FAKE_GH_DIR/calls.log ]] || fail "gh was called"
    [[ ! -e $(git -C "$WS/$dir" rev-parse --path-format=absolute --git-path FETCH_HEAD) ]] || fail "git fetch ran"
  done
}

pr_still_needs_a_linked_worktree_for_registry() { #@test
  make_repo jarvis-registry

  run rw_in jarvis-registry pr https://github.com/origins/jarvis-registry/pull/1

  assert_failure 1
  assert_output --partial 'Not in a linked git worktree'
}
