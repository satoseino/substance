if [[ -n "${_sei_module_set_gt+x}" ]]; then
  return
fi

_sei_module_set_gt=1

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/utils.sh"

gt() {
  if (($# > 0)) && [[ $1 == "-h" ]]; then
    cat <<'EOF'
Usage: gt [-h] TAB_TITLE

Set the title of the current Ghostty tab.

ARGUMENTS:
    TAB_TITLE   Title to set

OPTIONS:
    -h          Show this help message
EOF

    return 0
  fi

  if (($# != 1)); then
    sei::log_error "gt expects exactly one argument"

    return 1
  fi

  # Sets Ghostty tab title
  printf '\033]0;%s\007' "$1"
}

_sei_gt::complete() {
  if ((COMP_CWORD == 1)) && [[ $2 == @(-|-h) ]]; then
    COMPREPLY=("-h")

    return 0
  elif ((COMP_CWORD == 1)) && [[ $2 != "" ]]; then
    compgen -V COMPREPLY -W "$(basename "$(pwd)")" -- "$2"

    return 0
  elif ((COMP_CWORD == 1)); then
    COMPREPLY=("$(basename "$(pwd)")")

    return 0
  fi

  return 0
} && complete -o bashdefault -F _sei_gt::complete gt

_sei_commands_list+=("gt")
