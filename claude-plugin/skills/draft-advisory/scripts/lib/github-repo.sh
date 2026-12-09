# Resolve the github.com repository of the current directory, for the
# draft-advisory scripts. Sourced, not executed. The logic is copied from
# make-pr/scripts/create-pr, minus its clean-tree and named-branch checks:
# skill folders stay self-contained, so none sources another.

# Prefixes of the accepted github.com remote URLs, then OWNER and REPO. The
# `.git` and trailing `/` suffixes are stripped before matching. Same as in
# make-pr/scripts/create-pr.
_github_url_re='^(git@github\.com:|ssh://git@github\.com/|https://github\.com/)([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)$'
_repo_name_re='^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$'

# _one_line FILE
# Print FILE with newlines replaced by spaces and trailing spaces dropped, so
# relayed tool output keeps the one-line stdout contract.
_one_line() {
  local s
  s=$(tr '\n' ' ' <"$1")
  s=${s%"${s##*[! ]}"}
  printf '%s' "$s"
}

# _resolve_github_repo
# Checks that the current directory is inside a git work tree with exactly one
# remote, which points at a github.com repository, then asks GitHub for that
# repository's canonical OWNER/REPO and default branch. On success prints
# `<owner/repo> <default_branch>` and returns 0; on failure prints
# `ERROR: <reason>` and returns 1. Call `_gh_preflight` first.
_resolve_github_repo() {
  local err rc=0
  if ! err=$(mktemp 2>&1); then
    echo "ERROR: $err"
    return 1
  fi
  _resolve_github_repo_in "$err" || rc=$?
  rm -f "$err"
  return "$rc"
}

_resolve_github_repo_in() {
  local stderr_file=$1

  # Inside `.git` or a bare repository this prints `false` and still exits 0.
  local in_work_tree
  if ! in_work_tree=$(git rev-parse --is-inside-work-tree 2>"$stderr_file"); then
    echo "ERROR: $(_one_line "$stderr_file")"
    return 1
  fi
  if [[ $in_work_tree != true ]]; then
    echo "ERROR: not inside a git work tree (a .git folder or a bare repository); run this from a clone's working tree"
    return 1
  fi

  local remotes_output remote="" remote_count=0 remote_names="" name
  if ! remotes_output=$(git remote 2>"$stderr_file"); then
    echo "ERROR: $(_one_line "$stderr_file")"
    return 1
  fi
  while IFS= read -r name; do
    if [[ -n $name ]]; then
      remote_count=$((remote_count + 1))
      remote=$name
      remote_names="${remote_names:+$remote_names, }$name"
    fi
  done <<<"$remotes_output"

  if ((remote_count == 0)); then
    echo "ERROR: no git remote is configured"
    return 1
  fi

  if ((remote_count > 1)); then
    echo "ERROR: more than one git remote ($remote_names); only a single remote is supported"
    return 1
  fi

  local url
  if ! url=$(git remote get-url "$remote" 2>"$stderr_file"); then
    echo "ERROR: $(_one_line "$stderr_file")"
    return 1
  fi

  local stripped=${url%/}
  stripped=${stripped%.git}
  if ! [[ $stripped =~ $_github_url_re ]]; then
    echo "ERROR: remote '$remote' ($url) is not a github.com repository; GitHub Enterprise and SSH host aliases are not supported"
    return 1
  fi
  local repo="${BASH_REMATCH[2]}/${BASH_REMATCH[3]}"

  # GitHub resolves OWNER/REPO case-insensitively and follows renames; the
  # canonical name is what advisory URLs use. Neither a name nor a branch can
  # contain a space.
  local repo_view canonical_repo default_branch
  if ! repo_view=$(gh repo view "$repo" --json nameWithOwner,defaultBranchRef \
    --jq '.nameWithOwner + " " + (.defaultBranchRef.name // "")' 2>"$stderr_file"); then
    echo "ERROR: $(_one_line "$stderr_file")"
    return 1
  fi
  canonical_repo=${repo_view%% *}
  default_branch=${repo_view#* }

  if [[ $repo_view != *" "* ]] || ! [[ $canonical_repo =~ $_repo_name_re ]]; then
    echo "ERROR: could not read the canonical name of $repo: $repo_view"
    return 1
  fi

  if [[ -z $default_branch ]]; then
    echo "ERROR: could not read the default branch of $canonical_repo"
    return 1
  fi

  printf '%s %s' "$canonical_repo" "$default_branch"
}
