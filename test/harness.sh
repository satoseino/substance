#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  common_setup
}

fake_gh_serves_registered_response() { #@test
  use_fake_gh
  fake_gh_respond api_repos_o_r_x '{"a":1}'

  run gh api repos/o/r/x

  assert_success
  assert_output '{"a":1}'
  run cat "$FAKE_GH_DIR/calls.log"
  assert_line 'api repos/o/r/x'
}

fake_gh_applies_jq() { #@test
  use_fake_gh
  fake_gh_respond auth '{"hosts":{"github.com":[{"login":"test-user"}]}}'

  run gh auth status --json hosts --jq '.hosts."github.com"[0].login'

  assert_success
  assert_output 'test-user'
}

fake_gh_jq_prints_objects_compact() { #@test
  use_fake_gh
  fake_gh_respond api_rate_limit '{"resources":{"core":{"limit":5000}}}'

  run gh api rate_limit --jq '.resources.core | {limit}'

  assert_success
  assert_output '{"limit":5000}'
}

fake_gh_jq_null_prints_empty() { #@test
  use_fake_gh
  fake_gh_respond auth '{"hosts":{}}'

  run gh auth status --json hosts --jq '.hosts."github.com"[0].login'

  assert_success
  assert_output ''
}

fake_gh_fails_on_unregistered_call() { #@test
  use_fake_gh

  run --separate-stderr gh pr view x

  assert_failure
  [[ $stderr == *"fake-gh: no response registered"* ]]
}

path_without_gh_hides_only_gh() { #@test
  local tool
  use_path_without_gh

  run ! command -v gh
  for tool in "${NO_GH_TOOLS[@]}"; do
    run -0 command -v "$tool"
  done
}

path_without_gh_links_extra_tools() { #@test
  use_path_without_gh sort

  run -0 command -v sort
  run ! command -v gh
}

path_without_gh_fails_on_unknown_or_gh_tool() { #@test
  run --separate-stderr use_path_without_gh no-such-tool-xyz
  assert_failure
  [[ $stderr == *"'no-such-tool-xyz' not found on PATH"* ]]

  run --separate-stderr use_path_without_gh gh
  assert_failure
  [[ $stderr == *"refusing to link gh"* ]]
}

mktemp_lands_in_test_tmpdir() { #@test
  local f d
  f=$(mktemp)
  d=$(mktemp -d)

  [[ $f == "$BATS_TEST_TMPDIR"/* && -f $f ]]
  [[ $d == "$BATS_TEST_TMPDIR"/* && -d $d ]]

  use_path_without_gh
  f=$(mktemp)
  [[ $f == "$BATS_TEST_TMPDIR"/* ]]
}

# The child bash must expand $BASH_VERSION, so the single quotes are intended.
# shellcheck disable=SC2016
script_bash_shim_used() { #@test
  if [[ -z ${SEI_TEST_SCRIPT_BASH:-} ]]; then
    skip "SEI_TEST_SCRIPT_BASH is not set"
  fi
  local want
  want=$("$SEI_TEST_SCRIPT_BASH" -c 'echo "$BASH_VERSION"')

  run -0 bash -c 'echo "$BASH_VERSION"'
  assert_output "$want"

  use_path_without_gh
  run -0 bash -c 'echo "$BASH_VERSION"'
  assert_output "$want"
}

script_bash_shim_rejects_relative_path() { #@test
  SEI_TEST_SCRIPT_BASH=bin/bash run -1 --separate-stderr _common::shim_script_bash
  assert_equal "$stderr" "SEI_TEST_SCRIPT_BASH must be an absolute path to an executable file: 'bin/bash'"
}

script_bash_shim_rejects_missing_file() { #@test
  SEI_TEST_SCRIPT_BASH="$BATS_TEST_TMPDIR/no-such-bash" run -1 _common::shim_script_bash
}

script_bash_shim_rejects_directory() { #@test
  SEI_TEST_SCRIPT_BASH="$BATS_TEST_TMPDIR" run -1 _common::shim_script_bash
}

fake_gh_serves_repo_view_and_pr_create() { #@test
  use_fake_gh
  fake_gh_respond repo-view '{"defaultBranchRef":{"name":"main"}}'
  fake_gh_respond pr-create 'https://github.com/o/r/pull/7'

  run gh repo view o/r --json defaultBranchRef --jq .defaultBranchRef.name
  assert_success
  assert_output 'main'

  run gh pr create --repo o/r --base main --head feature --title=T --body=B
  assert_success
  assert_output 'https://github.com/o/r/pull/7'

  run cat "$FAKE_GH_DIR/calls.log"
  assert_line 'pr create --repo o/r --base main --head feature --title=T --body=B'
}

fake_gh_keys_api_calls_by_method() { #@test
  use_fake_gh
  fake_gh_respond api_repos_o_r_x '"get"'
  fake_gh_respond api_POST_repos_o_r_x '"post"'

  run gh api repos/o/r/x
  assert_success
  assert_output '"get"'

  run gh api repos/o/r/x --method POST
  assert_success
  assert_output '"post"'

  run gh api repos/o/r/x --method GET
  assert_success
  assert_output '"get"'
}

fake_gh_method_flag_forms_match() { #@test
  use_fake_gh
  fake_gh_respond api_PATCH_repos_o_r_x '"patch"'

  run gh api repos/o/r/x -X PATCH
  assert_success
  assert_output '"patch"'

  run gh api repos/o/r/x --method PATCH
  assert_success
  assert_output '"patch"'
}

fake_gh_saves_input_body() { #@test
  use_fake_gh
  fake_gh_respond api_POST_repos_o_r_x '{}'
  printf '{"a":"b c"}\n' >"$BATS_TEST_TMPDIR/body.json"

  run gh api repos/o/r/x --method POST --input "$BATS_TEST_TMPDIR/body.json"

  assert_success
  run cat "$FAKE_GH_DIR/api_POST_repos_o_r_x.input"
  assert_output '{"a":"b c"}'
}

fake_gh_respond_nth_overrides_one_call() { #@test
  use_fake_gh
  fake_gh_respond api_POST_repos_o_r_x '{"n":"default"}'
  fake_gh_respond_nth api_POST_repos_o_r_x 2 '' 1 'HTTP 422'
  fake_gh_respond api_repos_o_r_x '{"n":"get"}'

  run gh api repos/o/r/x --method POST
  assert_success
  assert_output '{"n":"default"}'

  # Calls are numbered per key.
  run gh api repos/o/r/x
  assert_output '{"n":"get"}'

  run --separate-stderr gh api repos/o/r/x --method POST
  assert_failure 1
  assert_equal "$stderr" 'HTTP 422'

  run gh api repos/o/r/x --method POST --jq .n
  assert_success
  assert_output 'default'
}

fake_gh_respond_nth_needs_no_default() { #@test
  use_fake_gh
  fake_gh_respond_nth api_repos_o_r_x 1 '{"a":1}'

  run gh api repos/o/r/x
  assert_success
  assert_output '{"a":1}'

  run --separate-stderr gh api repos/o/r/x
  assert_failure
  [[ $stderr == *"fake-gh: no response registered"* ]]
}

fake_gh_saves_input_body_per_call() { #@test
  use_fake_gh
  fake_gh_respond api_POST_repos_o_r_x '{}'

  gh api repos/o/r/x --method POST --input - <<<'one'
  gh api repos/o/r/x --method POST --input - <<<'two'

  run cat "$FAKE_GH_DIR/api_POST_repos_o_r_x.1.input"
  assert_output 'one'
  run cat "$FAKE_GH_DIR/api_POST_repos_o_r_x.2.input"
  assert_output 'two'
  run cat "$FAKE_GH_DIR/api_POST_repos_o_r_x.input"
  assert_output 'two'
}
