if [[ -n "${_sei_module_set_daily_update+x}" ]]; then
  return
fi

_sei_module_set_daily_update=1

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/utils.sh"

# Fast-forward the substance repo's local main to origin/main, only when main is checked out.
# `--ff-only` refuses a non-fast-forward, so local commits on main are never overwritten.
# On any other branch (or a detached HEAD) it logs an error and skips the update without failing.
_sei_daily_update::update_substance_main() {
  if [[ "$(git -C "$SEI_SUBSTANCE_DIR" symbolic-ref --short -q HEAD)" != main ]]; then
    sei::log_error "Daily update: HEAD is not on main, so main was not fast-forwarded."
    return 0
  fi

  git -C "$SEI_SUBSTANCE_DIR" pull --ff-only origin main
}

# Whether this shell runs in Ghostty's or Rex's quick terminal. Rex sets no marker there, but runs it in its own
# session labelled `quick-terminal`, so this breaks if that session is renamed. The `rex` call costs about 25 ms.
_sei_daily_update::in_quick_terminal() {
  [[ -n "${GHOSTTY_QUICK_TERMINAL:+x}" ]] && return 0
  [[ "${TERM_PROGRAM:-}" == rex && -n "${REX_BLOCK:-}" ]] || return 1
  [[ "$(rex session inspect --json 2>/dev/null | jq -r '.label // empty' 2>/dev/null)" == quick-terminal ]]
}

# Run the morning update steps in Ghostty's or Rex's quick terminal, at most once every 24 hours.
# Both share one stamp, so the 24-hour limit applies across them.
# The stamp is touched only when every step succeeds, so a failure or Ctrl-C retries next time.
_sei_daily_update::run() {
  # Child processes inherit GHOSTTY_QUICK_TERMINAL, so also require the top-level interactive shell.
  # The cheap checks come first, so only top-level shells ever call `rex`.
  if [[ $- != *i* ]] || ((SHLVL != 1)) || ! _sei_daily_update::in_quick_terminal; then
    return 0
  fi

  local stamp="$SEI_SUBSTANCE_DIR/_cache/daily-update.stamp"
  local reply head_before all_ok=1

  # find prints the stamp only if it was modified within the last 24 hours.
  if [[ -n "$(find "$stamp" -mmin -1440 2>/dev/null)" ]]; then
    return 0
  fi

  # A failure here shouldn't block the other steps, but it leaves the stamp untouched.
  sei::log_info "Daily update: fast-forward main"
  head_before=$(git -C "$SEI_SUBSTANCE_DIR" rev-parse HEAD)
  if ! _sei_daily_update::update_substance_main; then
    sei::log_error "Daily update: could not fast-forward main. Continuing with the other steps."
    all_ok=0
  fi

  # This shell has already sourced the pre-pull code.
  if [[ "$(git -C "$SEI_SUBSTANCE_DIR" rev-parse HEAD)" != "$head_before" ]]; then
    sei::log_info "The substance repo was updated. Open a new shell to load the changes."
  fi

  sei::log_info "Daily update: claude update"
  claude update || return 1

  sei::log_info "Daily update: brew update"
  brew update || return 1

  sei::log_info "Proceed with brew upgrade? [Y/n]"
  read -r reply || return 1

  if [[ -z "$reply" || "$reply" == [Yy]* ]]; then
    brew upgrade || return 1
  fi

  if ((all_ok)); then
    mkdir -p "${stamp%/*}"
    touch "$stamp"
  fi
}

# The PROMPT_COMMAND hook. It removes itself before running, so it fires once.
_sei_daily_update::hook() {
  local i

  for i in "${!PROMPT_COMMAND[@]}"; do
    if [[ "${PROMPT_COMMAND[i]}" == _sei_daily_update::hook ]]; then
      unset 'PROMPT_COMMAND[i]'
    fi
  done

  _sei_daily_update::run
}

# Schedule the daily update to run once, at the next prompt. It runs from the prompt rather than during
# startup because a Ctrl-C while startup files run aborts all of the remaining startup code.
# Calling it again before that prompt (e.g. `enter-work-mode` re-sourcing the profile) adds nothing.
sei::daily_update_once() {
  local cmd

  for cmd in "${PROMPT_COMMAND[@]}"; do
    if [[ "$cmd" == _sei_daily_update::hook ]]; then
      return 0
    fi
  done

  PROMPT_COMMAND+=(_sei_daily_update::hook)
}
