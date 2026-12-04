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
source "$SEI_SUBSTANCE_DIR/lib/daily-update.sh"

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

gjrw() {
  mkdir -p "$HOME/temp/dump"

  cd "$HOME/temp/dump" || return 1

  gt k9s

  gn "$HOME/projects/jarvis-registry-workspace/registry-working-docs/"

  gn "$HOME/projects/jarvis-registry-workspace"

  printf '\033[H\033[2J'
}

# Rex counterpart of gjrw. Like gjrw, it repurposes the calling shell: its session becomes `k9s`, in ~/temp/dump.
# The other two directories get a session each, reused if it exists. Only the last is switched to.
rjrw() {
  mkdir -p "$HOME/temp/dump"

  # rt refuses outside Rex and in the quick terminal; leave this shell where it is then.
  rt k9s || return 1

  cd "$HOME/temp/dump" || return 1

  rn -n "$HOME/projects/jarvis-registry-workspace/registry-working-docs/"

  rn "$HOME/projects/jarvis-registry-workspace"

  printf '\033[H\033[2J'
}
# ------------------------------------------------------------------------
# Daily update.

sei::daily_update_once
# ------------------------------------------------------------------------
