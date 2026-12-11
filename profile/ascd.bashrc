# ------------------------------------------------------------------------
# Environment variables.

# ASCENDING AWS profiles and regions.
export SEI_AWS_PROFILE_PREFIX="ascending"
export SEI_AWS_REGIONS="us-east-1"
# ------------------------------------------------------------------------
# Aliases.

alias gs='git status'
# ------------------------------------------------------------------------
# Functions.

source "$SEI_SUBSTANCE_DIR/lib/rw.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-logs.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-dc.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-pf.sh"

sso-login() {
  PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws sso login --sso-session sso-ascending
}

kjd() {
  export AWS_PROFILE=ascending-saas-admin

  if ! aws sts get-caller-identity &>/dev/null; then
    PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws sso login --sso-session sso-ascending
  fi

  k9s -n jarvis-demo
}

# If a Rex session labelled `jrw` exists, switches the app to it and does nothing else (its tabs aren't checked).
# Otherwise repurposes the calling shell's Rex session as `jrw`, with three tabs: this one, renamed `k9s`, in
# ~/temp/dump, and one each for registry-working-docs and jarvis-registry-workspace, labelled with their basenames.
# The session's other tabs, if any, stay. New tabs run a plain shell, so they start on a clean prompt. The last one
# opened becomes active.
rjrw() {
  local ws="$HOME/projects/jarvis-registry-workspace"

  mkdir -p "$HOME/temp/dump"

  local sessions
  sessions=$(rex ls --json) || return 1

  if jq -e '.sessions[] | select(.label == "jrw")' <<<"$sessions" >/dev/null; then
    # rn reuses the session labelled `jrw` and switches every connected app to it.
    rn "$HOME/temp/dump" jrw

    return
  fi

  # rt refuses outside Rex and in the quick terminal; leave this shell where it is then.
  rt jrw || return 1

  rt -t k9s || return 1

  cd "$HOME/temp/dump" || return 1

  local dir
  for dir in "$ws/registry-working-docs" "$ws"; do
    rex window new "$(basename "$dir")" -c "$dir" >/dev/null || return 1
  done

  printf '\033[H\033[2J'
}

rsub() {
  rt substance-workspace || return 1

  rt -b substance || return 1

  cd "$HOME/.config/substance" || return 1

  rex window new substance-working-docs -c "$HOME/projects/substance-working-docs" >/dev/null || return 1
}
# ------------------------------------------------------------------------
