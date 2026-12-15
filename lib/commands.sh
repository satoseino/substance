if [[ -n "${_sei_module_set_commands+x}" ]]; then
  return
fi

_sei_module_set_commands=1

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/utils.sh"
source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/it-shell.sh"
source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/acmd.sh"

subp() {
  git -C "$SEI_SUBSTANCE_DIR" pull
}

set-aws-region() {
  local region

  if [[ -n "${1:+x}" ]]; then
    region=$1
  else
    region=$(sei::prompt_aws_region "$SEI_AWS_REGIONS")
  fi

  export AWS_DEFAULT_REGION=$region

  export AWS_REGION=$region
}

pcwd() {
  # Copy the current working directory to the system clipboard.
  if [[ "$(uname -s)" == "Darwin" ]]; then
    printf "%s" "$PWD" | pbcopy
  else
    # On WSL2, WSLg syncs the Wayland clipboard with the Windows clipboard.
    printf "%s" "$PWD" | wl-copy
  fi
}

ls-aws-env() {
  printenv | grep '^AWS'
}

use-role-profile() {
  if [[ -n "${1:+x}" ]]; then
    export AWS_PROFILE=$1

    return 0
  fi

  AWS_PROFILE=$(sei::prompt_aws_profile "$SEI_AWS_PROFILE_PREFIX")
  export AWS_PROFILE
}

set-role-env() {
  local profile creds

  if [[ -n "${1:+x}" ]]; then
    profile=$1
  else
    profile=$(sei::prompt_aws_profile "$SEI_AWS_PROFILE_PREFIX")
  fi

  # Make sure system AWS CLI (guaranteed to be v2) is used. Sometimes a Python venv might have AWS CLI v1 installed.
  if ! creds=$(PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws configure export-credentials --format env --profile "$profile" 2>/dev/null); then
    # Most likely an expired SSO token; log in to the profile's own SSO session and retry.
    PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws sso login --profile "$profile" || return 1
    creds=$(PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws configure export-credentials --format env --profile "$profile") || return 1
  fi

  eval "$creds"

  unset AWS_PROFILE
}

glo() {
  git log --oneline "$@"
}

gsh() {
  git show --name-only "$@"
}

gtc() {
  local profile=coverage.out

  go test -race -coverprofile=${profile} "${1:-./...}"

  go tool cover -html=${profile}
}

enter-work-mode() {
  # Enter work mode in the current shell and all sub-processes.
  # Current work mode env prefix is `ascd`.
  SEI_WORK_MODE="ascd"

  export SEI_WORK_MODE

  sei::bash_post_init

  acmd -d
}

sei-diff() {
  git diff --no-index "$1" "$2"
}

sei-ip() {
  curl ifconfig.me

  printf "\n"
}

daily-updates() {
  subp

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

if [[ "$(uname -s)" == "Darwin" ]]; then
  ls-jdk() {
    /usr/libexec/java_home -V
  }

  set-jdk() {
    local jdk_version

    jdk_version=$(sei::prompt_jdk_version)

    JAVA_HOME=$(/usr/libexec/java_home -v "$jdk_version")
    export JAVA_HOME
  }

  user-query() {
    dscl . -read "$HOME" UniqueID PrimaryGroupID NFSHomeDirectory UserShell
  }
fi
