# Reusable functions for interactive shell (i.e. not scripting).

if [[ -n "${_sei_module_set_it_shell+x}" ]]; then
  return
fi

_sei_module_set_it_shell=1

source "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/utils.sh"

_sei_it_shell::prompt() {
  local chosen

  select chosen in "$@"; do
    sei::log_info "Chose $chosen." >&2

    break
  done

  echo "$chosen"
}

sei::prompt_aws_profile() {
  local -a profiles

  mapfile -t profiles < <(grep "^\[profile $1" ~/.aws/config)

  profiles=("${profiles[@]/#\[profile /}")

  profiles=("${profiles[@]/%\]/}")

  _sei_it_shell::prompt "${profiles[@]}"
}

sei::prompt_aws_region() {
  local -a regions

  if [[ -z "${1:+x}" ]]; then
    regions=(us-east-1 us-west-2)
  else
    mapfile -t -d : regions <<<"$1"
  fi

  _sei_it_shell::prompt "${regions[@]}"
}

# Only works on macOS.
sei::prompt_jdk_version() {
  local -a versions

  mapfile -t versions < <(/usr/libexec/java_home -V 2>&1 | grep -Eo "^\s*\d+\.\d+\.\d+" | awk '{print $1}')

  _sei_it_shell::prompt "${versions[@]}"
}

_sei_it_shell::set_path() {
  # For idempotency.
  if [[ -z "${SEI_SHELL_INIT+x}" ]]; then
    export SEI_SHELL_INIT=1

    _sei_it_shell::ensure_path_components "/usr/local/bin"

    local own_path="$HOME/go/bin:$HOME/.cargo/bin:$HOME/.local/bin"

    PATH="$own_path:$PATH"

    if [[ -x /opt/local/bin/port ]]; then
      PATH="/opt/local/bin:/opt/local/sbin:$PATH"
    elif [[ -x /opt/homebrew/bin/brew ]]; then
      export HOMEBREW_FORBIDDEN_FORMULAE="openjdk"
      export HOMEBREW_NO_ASK=1

      eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
      export HOMEBREW_NO_ASK=1

      eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"

      # `brew shellenv` prepends Homebrew's bin dirs, so the copies Homebrew pulls in as
      # dependencies (python3, node, ncurses tools, ...) would shadow the dnf-installed ones.
      # Move them to just after /usr/bin, so that dnf packages win and Homebrew only supplies
      # what dnf doesn't (while still taking precedence over the appended Windows PATH).
      local brew_path="/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin"

      PATH="${PATH#"$brew_path":}"

      if [[ ":$PATH:" == *":/usr/bin:"* ]]; then
        PATH=":$PATH:"
        PATH="${PATH/:\/usr\/bin:/:/usr/bin:$brew_path:}"
        PATH="${PATH#:}"
        PATH="${PATH%:}"
      else
        PATH="$PATH:$brew_path"
      fi
    fi
  fi
}

_sei_it_shell::ensure_path_components() {
  local component

  for component in "$@"; do
    case ":$PATH:" in

    *":$component:"*) ;;

    *)
      PATH="$PATH:$component"
      ;;

    esac
  done
}

_sei_it_shell::enable_completion() {
  export BASH_COMPLETION_USER_DIR="$SEI_SUBSTANCE_DIR:$HOME/.local/share/bash-completion"

  if [[ -x /opt/homebrew/bin/brew ]]; then
    source /opt/homebrew/etc/profile.d/bash_completion.sh

    source /opt/homebrew/etc/bash_completion.d/git-prompt.sh
  elif [[ -x /opt/local/bin/port ]]; then
    source /opt/local/etc/profile.d/bash_completion.sh

    source /opt/local/share/git/git-prompt.sh
  elif [[ "$(hostname)" == "fedora" ]]; then
    # The dnf-installed bash-completion is only loaded via /etc/bashrc, which our .bashrc doesn't source.
    source /etc/profile.d/bash_completion.sh

    source /usr/share/git-core/contrib/completion/git-prompt.sh

    # Homebrew on Linux: bash-completion comes from dnf, which doesn't look into Homebrew's
    # compat dir, so source the completions shipped by formulae (fnm, toolkit, ...) directly.
    local completion

    for completion in /home/linuxbrew/.linuxbrew/etc/bash_completion.d/*; do
      [[ -r "$completion" ]] && source "$completion"
    done
  fi

  # Activate completion manually for AWS CLI because it comes from the official installer,
  # not from brew, port, or dnf, and so doesn't register a completion.
  complete -C aws_completer aws

  PS1='\[\033[94m\]\u@\t: \[\033[96m\]\w\[\033[93m\]$(__git_ps1 " (%s)")\n$(if [ $? -eq 0 ]; then echo -e "\[\033[92m\]\U2714"; else echo -e "\[\033[91m\]\U2718"; fi)\[\033[0m\]\$ '
}

_sei_it_shell::shell_integration() {
  export FZF_CTRL_T_OPTS="
  --walker-skip .git,.venv,node_modules,target
  --preview 'bat -n --color=always {}'
  --bind 'ctrl-/:change-preview-window(down|hidden|)'"

  eval "$(fzf --bash)"

  if [[ "${TERM_PROGRAM:-}" == "ghostty" ]]; then
    printf '\033]0;%s\007' "$(basename "$PWD")"
  fi
}

_sei_it_shell::fnm_env() {
  # fnm puts its multishell symlinks under $XDG_RUNTIME_DIR when it is set. On WSL that dir can be
  # missing: if systemd boots slower than WSL's ~10s timeout, no logind session is created, so
  # /run/user/<uid> never appears even though WSL still exports XDG_RUNTIME_DIR. Hide the var from
  # fnm in that case so it falls back to $HOME/.local/state/fnm_multishells.
  if [[ -n "${XDG_RUNTIME_DIR:-}" && ! -w "$XDG_RUNTIME_DIR" ]]; then
    env -u XDG_RUNTIME_DIR fnm env --use-on-cd --shell bash
  else
    fnm env --use-on-cd --shell bash
  fi
}

# The interactive shell's only EXIT trap. Add each exit-time step here; it also runs when the shell exits on
# SIGHUP (closing a terminal tab or NeoVim terminal buffer), but not on SIGKILL or exec.
_sei_it_shell::on_exit() {
  _sei_it_shell::remove_fnm_link
}

_sei_it_shell::set_exit_trap() {
  trap _sei_it_shell::on_exit EXIT
}

# Remove the fnm multishell symlink that this shell created, if any. A no-op when there is none.
_sei_it_shell::remove_fnm_link() {
  if [[ "${_sei_it_shell_fnm_link:-}" == */fnm_multishells/*_* && -L "$_sei_it_shell_fnm_link" ]]; then
    rm -f -- "$_sei_it_shell_fnm_link"
  fi
}

_sei_it_shell::activate_fnm() {
  if [[ -n "${SEI_SHELL_INIT+x}" ]]; then
    # Trim the duplicate fnm item in the middle of PATH if exists.
    PATH=$(sed -E -e 's/:[^:]+fnm_multishells[^:]+//' -e 's/[^:]+fnm_multishells[^:]+://' <<<"$PATH")
  fi

  # FNM_MULTISHELL_PATH is exported, so a child shell starts with its parent's link here.
  local inherited_link="${FNM_MULTISHELL_PATH:-}"

  # (Re-)activate fnm; on re-init this restores the use-on-cd effect.
  eval "$(_sei_it_shell::fnm_env)"

  # Only a link that fnm just created belongs to this shell. If fnm failed, leave the link alone.
  if [[ -z "${FNM_MULTISHELL_PATH:-}" || "$FNM_MULTISHELL_PATH" == "$inherited_link" ]]; then
    return
  fi

  # On re-init in the same shell (e.g. re-sourcing .bashrc), the previous link has left PATH.
  _sei_it_shell::remove_fnm_link

  # Not exported, so child processes never remove this shell's link. _sei_it_shell::on_exit removes it;
  # dotfiles/.bash_logout sweeps up the links of shells that exited without running it.
  _sei_it_shell_fnm_link="$FNM_MULTISHELL_PATH"
}

_sei_it_shell::set_man_pager() {
  export MANPAGER="sh -c 'col -b -x | nvim -c \"set ft=man nonu nomodifiable\" -R - '"

  # The MANPAGER above only works with backspace-based formatting,
  # not with the more modern ANSI escape codes. macOS only uses
  # backspace-based formatting. On Linux, we need to set GROFF_NO_SGR
  # to force it.
  [[ "$(uname -s)" == "Linux" ]] && export GROFF_NO_SGR=1
}

sei::bash_init() {
  # Used by the `acmd` interactive shell function
  if [[ -z "${_sei_commands_list:+x}" ]]; then
    _sei_commands_list=()
  fi

  # Perform initialization.
  _sei_it_shell::set_exit_trap

  _sei_it_shell::set_path

  _sei_it_shell::activate_fnm

  _sei_it_shell::enable_completion

  _sei_it_shell::shell_integration

  _sei_it_shell::set_man_pager
}

sei::bash_post_init() {
  local prefix

  sei::get_env_prefix "prefix"

  if [[ -z "$prefix" ]]; then
    sei::log_error "Unrecognizable hostname '$(hostname)'. No env-specific .bashrc file for it"

    return 1
  elif [[ ! -r "$SEI_SUBSTANCE_DIR/profile/${prefix}.bashrc" ]]; then
    sei::log_error "Env-specific .bashrc file '${prefix}.bashrc' does not exist on host '$(hostname)'."

    return 1
  fi

  # Source env-specific bashrc file.
  source "$SEI_SUBSTANCE_DIR/profile/${prefix}.bashrc"
}
