---
paths:
  - "test/**"
  - "claude-plugin/skills/*/scripts/**"
---

# Test conventions

## Parallel safety

`-j` also runs the tests within each file in parallel. That is safe because every test keeps its state in its own
`$BATS_TEST_TMPDIR` (repos, fake `gh`, `TMPDIR`, and `HOME` where a test needs one). New tests must keep it that way:
no fixed paths, no state shared across tests, no `setup_file`. CI runs the suite serially and needs no `parallel`.

## Writing tests

- Test files live flat in `test/*.sh`. Never run bats with `-r`: with `BATS_FILE_EXTENSION=sh` it would pick up `*.sh`
  files inside the bats submodule. Helper files use the `.bash` extension so they are never collected as tests.
- A skill script's tests go in `<skill-prefix>_<script>.sh` (e.g. `pr_review_verify_sha.sh`) and build script paths from
  `$SKILLS_DIR` (set by `test/setup_suite.bash`), e.g. `"$SKILLS_DIR/pr-review/scripts/verify-sha"`.
- Every other test file is named after what it tests and builds any repo paths from `$SUBSTANCE_DIR`. Document
  file-specific setup and pitfalls in comments in that file, not in this file.
- Mark each test with the inline marker: `name() { #@test`.
- Every test file runs `load "test_helper/common"`, and its `setup()` calls `common_setup` first (points `TMPDIR` at the
  per-test temp dir).
- Stub `gh` with `use_fake_gh` and `fake_gh_respond KEY STDOUT [EXIT [STDERR]]`; use `use_path_without_gh [TOOL...]` to
  simulate `gh` not being installed. It leaves only the tools in `NO_GH_TOOLS` (in `test/test_helper/common.bash`) plus
  any `TOOL`s on `PATH`. When a skill script starts using a new external command, add it to `NO_GH_TOOLS`. Tests must
  never invoke the real `gh` or touch the network.
- Set `SEI_TEST_SCRIPT_BASH` to a bash binary (e.g. `/bin/bash`) to run the scripts under test on it; `common_setup`
  puts a `bash` symlink to it first on `PATH`, while bats and the helpers stay on the suite's Bash. The
  `bats-test-bash32` CI job runs the suite this way on macOS.
- Tests of code that targets Bash 5.1 (`set-up.sh`, `lib/`) unset `SEI_TEST_SCRIPT_BASH`. Tests of code that writes
  under `$HOME` point `HOME` at the per-test dir, so they never touch the real one.
