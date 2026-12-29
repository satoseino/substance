# Utility functions for both interactive shell and scripting.

if [[ -n "${_sei_module_set_utils+x}" ]]; then
  return
fi

_sei_module_set_utils=1

sei::log_error() {
  if [[ -t 2 ]]; then
    printf "\033[31m%s\033[0m\n" "$@" >&2
  else
    printf "%s\n" "$@" >&2
  fi
}

sei::log_info() {
  if [[ -t 1 ]]; then
    printf "\033[36m%s\033[0m\n" "$@"
  else
    printf "%s\n" "$@"
  fi
}

sei::get_env_prefix() {
  local -n __prefix_var="$1"

  case "$(hostname)" in
  personal)
    __prefix_var=sei
    ;;
  fedora)
    __prefix_var=fedora
    ;;
  ascending)
    __prefix_var=ascd
    ;;
  *)
    __prefix_var=""
    ;;
  esac
}

# Export the credentials of AWS profile $1 as env vars in the current process, logging in to SSO if needed.
sei::export_role_env() {
  local profile=$1 creds

  # Make sure system AWS CLI (guaranteed to be v2) is used. Sometimes a Python venv might have AWS CLI v1 installed.
  if ! creds=$(PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws configure export-credentials --format env --profile "$profile" 2>/dev/null); then
    # Most likely an expired SSO token; log in to the profile's own SSO session and retry.
    PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws sso login --profile "$profile" || return 1
    creds=$(PATH="$HOME/.local/bin:/usr/local/bin:$PATH" aws configure export-credentials --format env --profile "$profile") || return 1
  fi

  eval "$creds"

  unset AWS_PROFILE
}
