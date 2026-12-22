#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  # bin/ scripts target Bash 5.1, so never run them on the Bash 3.2 that
  # SEI_TEST_SCRIPT_BASH may select.
  unset SEI_TEST_SCRIPT_BASH
  common_setup

  SUBSTANCE_DIR="$(readlink -f "$BATS_TEST_DIRNAME/..")"
  REX_TREE="$SUBSTANCE_DIR/bin/rex-tree"

  # The developer's shell may export these.
  unset REX_BLOCK REX_SERVER

  export FAKE_REX="$BATS_TEST_TMPDIR/fake-rex"
  mkdir -p "$FAKE_REX/local" "$BATS_TEST_TMPDIR/fake-rex-bin"
  _install_fake_rex
  export PATH="$BATS_TEST_TMPDIR/fake-rex-bin:$PATH"

  _hosts
  _sessions local
}

# The fake reads $FAKE_REX/hosts, $FAKE_REX/<host>/sessions and $FAKE_REX/<host>/<session id>. A host without a folder is
# unreachable, and a session without a file no longer exists. Inspecting a session times out if <session id>.timeout
# exists. Like rex, the fake connects to $REX_SERVER without --server, and fails if that is not a local socket.
_install_fake_rex() {
  cat >"$BATS_TEST_TMPDIR/fake-rex-bin/rex" <<'EOF'
#!/usr/bin/env bash
host=local
args=()
while (($# > 0)); do
  case $1 in
  --timeout) shift ;;
  --server=*) host=${1#--server=} ;;
  --autostart=false | --json) ;;
  *) args+=("$1") ;;
  esac
  shift
done
case "${args[*]}" in
hosts) file="$FAKE_REX/hosts" ;;
"session ls") file="$FAKE_REX/$host/sessions" ;;
"session inspect "*) file="$FAKE_REX/$host/${args[2]}" ;;
*) echo "fake rex: unexpected: ${args[*]}" >&2; exit 99 ;;
esac
if [[ $host == local && ${args[0]} != hosts && -n ${REX_SERVER:-} && $REX_SERVER != unix://* ]]; then
  echo "Error: REX_SERVER: connecting to $REX_SERVER" >&2
  exit 4
fi
if [[ ${args[1]:-} == inspect && -e $file.timeout ]]; then
  echo "Error: timed out" >&2
  exit 4
fi
if [[ ${args[1]:-} == inspect && ! -e $file ]]; then
  echo "Error: session target \"${args[2]}\" not found" >&2
  exit 3
fi
if [[ -e $FAKE_REX/$host.error ]]; then
  cat "$FAKE_REX/$host.error" >&2
  exit 4
fi
if [[ ! -e $file ]]; then
  printf 'Error: host "%s" could not be reached:\n  %s.example: timed out\n' "$host" "$host" >&2
  exit 4
fi
cat "$file"
EOF
  chmod +x "$BATS_TEST_TMPDIR/fake-rex-bin/rex"
}

# _hosts [LABEL...]
_hosts() {
  jq -n '{hosts: [$ARGS.positional[] | {host: {label: .}}]}' --args "$@" >"$FAKE_REX/hosts"
}

# _sessions HOST [LABEL...]
# The ID of a session is s-<label>.
_sessions() {
  local host=$1
  shift
  mkdir -p "$FAKE_REX/$host"
  jq -n '{sessions: [$ARGS.positional[] | {session_id: "s-\(.)", label: .}]}' --args "$@" \
    >"$FAKE_REX/$host/sessions"
}

# _view HOST SESSION WINDOW...
# A WINDOW is LABEL=PANE,PANE. The first window is the active one. The ID of a pane is b-<label>.
_view() {
  local host=$1 session=$2
  shift 2
  jq -n '{
    active_window_id: "w-0",
    windows: [$ARGS.positional | to_entries[] | (.value / "=") as [$label, $panes] | {
      window_id: "w-\(.key)",
      label: $label,
      layers: [{blocks: [($panes / ",")[] | {block_id: "b-\(.)", label: .}]}]
    }]
  }' --args "$@" >"$FAKE_REX/$host/s-$session"
}

shows_local_and_remote_hosts() { #@test
  _hosts "me@studio" "my devbox"
  _sessions local work solo
  _view local work "k9s=shell" "docs=shell,claudecode:1"
  _view local solo "notes=shell"
  _sessions "me@studio" far
  _view "me@studio" far "build=make"
  _sessions "my devbox"

  run --separate-stderr "$REX_TREE" -A

  assert_success
  assert_equal "$stderr" ""
  assert_output "local
├── work
│   ├── 1: k9s *
│   │   └── shell
│   └── 2: docs
│       ├── shell
│       └── claudecode:1
└── solo
    └── 3: notes *
        └── shell

me@studio
└── far
    └── 1: build *
        └── make

my devbox
└── (no sessions)"
}

shows_only_local_by_default() { #@test
  _hosts studio
  _sessions studio

  run "$REX_TREE"
  assert_success
  assert_output "local
└── (no sessions)"

  # The host list is not needed, so a failure to get it does not matter.
  rm "$FAKE_REX/hosts"
  run "$REX_TREE"
  assert_success
  assert_output "local
└── (no sessions)"

  rm -r "$FAKE_REX/local"
  run "$REX_TREE"
  assert_failure 1
  assert_line "└── (unreachable: local.example: timed out)"
}

shows_an_unreachable_host_and_succeeds() { #@test
  _hosts away

  run "$REX_TREE" -A

  assert_success
  assert_output "local
└── (no sessions)

away
└── (unreachable: away.example: timed out)"
}

fails_when_no_host_is_reachable() { #@test
  _hosts away
  rm -r "$FAKE_REX/local"

  run "$REX_TREE" -A

  assert_failure 1
  assert_line "└── (unreachable: local.example: timed out)"
  assert_line "└── (unreachable: away.example: timed out)"
}

still_shows_local_when_hosts_cannot_be_listed() { #@test
  rm "$FAKE_REX/hosts"

  run --separate-stderr "$REX_TREE" -A

  assert_success
  assert_output "local
└── (no sessions)"
  assert_regex "$stderr" "Could not list the remote hosts"
}

marks_own_session_and_pane() { #@test
  _sessions local solo
  _view local solo "notes=shell,mine"

  REX_BLOCK=b-mine run "$REX_TREE"

  assert_success
  assert_output "local
└── solo  ← this session
    └── 1: notes *
        ├── shell
        └── mine  ← this pane"
}

keeps_a_session_that_ended_after_listing() { #@test
  _sessions local gone solo
  _view local solo "notes=shell"

  run "$REX_TREE"

  assert_success
  assert_output "local
├── gone
│   └── (details unavailable)
└── solo
    └── 1: notes *
        └── shell"
}

numbers_tabs_across_sessions() { #@test
  _sessions local one gone two three
  _view local one "a=p" "b=p"
  _view local two "c=p"
  _view local three "d=p" "e=p"

  run bash -c '"$1" | grep -oE "[0-9]+: [a-z]"' _ "$REX_TREE"

  assert_success
  assert_output "1: a
2: b
3: c
4: d
5: e"
}

does_not_number_tabs_below_a_session_that_timed_out() { #@test
  _sessions local one slow two
  _view local one "a=p"
  _view local two "b=p" "c=p"
  touch "$FAKE_REX/local/s-slow.timeout"

  run "$REX_TREE"

  assert_success
  assert_output "local
├── one
│   └── 1: a *
│       └── p
├── slow
│   └── (details unavailable)
└── two
    ├── ?: b *
    │   └── p
    └── ?: c
        └── p"
}

ignores_a_remote_rex_server() { #@test
  REX_SERVER=https://studio run "$REX_TREE"
  assert_success
  assert_output "local
└── (no sessions)"

  REX_SERVER=unix:///rex.sock run "$REX_TREE"
  assert_success
}

strips_the_error_prefix_from_the_reason() { #@test
  echo "Error: no server is running" >"$FAKE_REX/local.error"

  run "$REX_TREE"

  assert_failure 1
  assert_output "local
└── (unreachable: no server is running)"
}

# _complete WORD: complete `rex-tree -S WORD`, and print the replies. The stub stands in for bash-completion.
_complete() {
  # shellcheck disable=SC2016
  bash -c '
    _get_comp_words_by_ref() { cur=$word prev=-S; }
    word=$2
    source "$1"
    _sei_rex_tree::complete rex-tree "$word" -S
    printf "%s\n" "${COMPREPLY[@]}"
  ' _ "$SUBSTANCE_DIR/completions/rex-tree" "$1"
}

completes_host_labels() { #@test
  _hosts "me@studio" "my devbox"

  run _complete my
  assert_output "my\\ devbox"

  run _complete "my\\ d"
  assert_output "my\\ devbox"

  run _complete me@st
  assert_output "me@studio"
}

strips_control_characters_from_labels() { #@test
  _sessions local solo
  _view local solo $'no\e[31mtes=sh\nell'

  run "$REX_TREE"

  assert_success
  assert_output "local
└── solo
    └── 1: no[31mtes *
        └── shell"
}

filters_by_host() { #@test
  _hosts "me@studio" away
  _sessions "me@studio"

  run "$REX_TREE" -S "me@studio"
  assert_success
  assert_output "me@studio
└── (no sessions)"

  run "$REX_TREE" -S local
  assert_success
  assert_output "local
└── (no sessions)"

  run "$REX_TREE" -S away
  assert_failure 1
  assert_line "└── (unreachable: away.example: timed out)"
}

rejects_bad_arguments() { #@test
  run "$REX_TREE" -S nosuch
  assert_failure 1
  assert_output "No host is labeled 'nosuch'. See: rex hosts"

  run "$REX_TREE" -S
  assert_failure 1
  assert_output "Option -S requires an argument"

  run "$REX_TREE" -S ""
  assert_failure 1
  assert_output "HOST must not be empty"

  run "$REX_TREE" -A -S local
  assert_failure 1
  assert_output "Options -A and -S cannot be used together"

  run "$REX_TREE" -x
  assert_failure 1
  assert_output "Unknown option -x"

  run "$REX_TREE" extra
  assert_failure 1
  assert_output "rex-tree accepts no positional arguments"
}

removes_its_temporary_files() { #@test
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"
  mkdir "$TMPDIR"

  run "$REX_TREE"

  assert_success
  run ls -A "$TMPDIR"
  assert_output ""
}
