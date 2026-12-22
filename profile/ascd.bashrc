# ------------------------------------------------------------------------
# Environment variables.

# ASCENDING AWS profiles and regions.
export SEI_AWS_PROFILE_PREFIX="ascending"
export SEI_AWS_REGIONS="us-east-1"

# Markdown server (toolkit-serve-md, managed by `wdocs server`).
# `:`-separated absolute folders whose .md files may be served. Run `wdocs server down` after changing it.
export TOOLKIT_SERVE_MD_ROOTS="$HOME/projects/:$HOME/personal/:$SEI_SUBSTANCE_DIR/"
# The port must be unique across profiles: Rex may hold another machine's port on this one to forward it.
export TOOLKIT_SERVE_MD_PORT="18092"
# ------------------------------------------------------------------------
# Aliases.

alias gs='git status'
# ------------------------------------------------------------------------
# Functions.

source "$SEI_SUBSTANCE_DIR/lib/ascd.sh"
source "$SEI_SUBSTANCE_DIR/lib/rw.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-logs.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-dc.sh"
source "$SEI_SUBSTANCE_DIR/lib/jarvis-pf.sh"

daily-updates() {
  subp

  git -C "$HOME/personal/sei-working-docs" pull

  claude update

  brew update

  local upgrade
  printf "\n"
  read -r -p $'\033[36mContinue? [Y/n]:\033[0m ' upgrade

  if [[ "${upgrade:-y}" == [Yy] ]]; then
    printf "\n"

    brew upgrade
  fi
}
# ------------------------------------------------------------------------
