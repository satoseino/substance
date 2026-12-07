if [[ -n "${_sei_module_set_gn+x}" ]]; then
  return
fi

_sei_module_set_gn=1

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/utils.sh"

_sei_gn::open_tab() {
  local dir=$1 title=${2:-}

  local target
  target=$(cd "$dir" 2>/dev/null && pwd) || {
    sei::log_error "gn: directory not found: $dir"

    return 1
  }

  local escaped="${target//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"

  # When a TITLE is given, feed `gt <title>` (see lib/gt.sh) to the new tab's shell
  # as `initial input`. It is delivered to the shell's stdin and runs after init
  # finishes, overriding the directory-basename title that shell integration
  # sets at startup. Ghostty is configured with `shell-integration-features =
  # no-title`, so nothing rewrites the title on later prompts and it sticks.
  local input_line=""
  if (($# == 2)); then
    # Single-quote TITLE for the shell, then escape backslashes and double
    # quotes so it embeds safely inside the AppleScript string literal below.
    local sq="${title//\'/\'\\\'\'}"
    local cmd="gt '$sq'"
    cmd="${cmd//\\/\\\\}"
    cmd="${cmd//\"/\\\"}"
    # Trailing `character id 12` is a form-feed byte (0x0C) — the byte Ctrl-L
    # sends — so readline clears the screen after `gt` runs, wiping the echoed
    # command and leaving the new tab on a clean prompt.
    input_line="  set initial input of cfg to \"$cmd\\n\" & (character id 12)"
  fi

  osascript <<EOF
tell application "Ghostty"
  set cfg to new surface configuration
  set initial working directory of cfg to "$escaped"
$input_line
  try
    new tab with configuration cfg
  end try
end tell
EOF
}

gn() {
  if (($# > 0)) && [[ $1 == "-h" ]]; then
    cat <<'EOF'
Usage: gn [-h] DIR_NAME [TITLE]

Open a new Ghostty tab in DIR_NAME, optionally with a custom tab title.

ARGUMENTS:
    DIR_NAME    Directory to open in the new Ghostty tab (required)
    TITLE       Title for the new tab (optional). When given, `gt` is run in
                the new tab to set its title.

OPTIONS:
    -h          Show this help message
EOF

    return 0
  fi

  if (($# < 1)); then
    sei::log_error "gn requires a DIR_NAME argument."

    return 1
  fi

  if (($# > 2)); then
    sei::log_error "gn accepts at most two arguments: DIR_NAME [TITLE]."

    return 1
  fi

  _sei_gn::open_tab "$@"
}

_sei_gn::complete() {
  if ((COMP_CWORD == 1)); then
    compgen -V COMPREPLY -d -- "$2"

    return 0
  elif ((COMP_CWORD == 2)) && [[ -z $2 ]]; then
    # Offer the directory's basename as a default tab title.
    COMPREPLY=("$(basename "${COMP_WORDS[1]}")")

    return 0
  fi

  return 0
} && complete -o bashdefault -F _sei_gn::complete gn

_sei_commands_list+=("gn")
