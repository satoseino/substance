main() {
  # fnm keeps multishell symlinks under $HOME/.local/state/fnm_multishells/ when there is no usable
  # $XDG_RUNTIME_DIR (always on macOS; on WSL when the login session failed to start). Nothing cleans
  # that dir up, so prune it here. Under $XDG_RUNTIME_DIR the symlinks live on a tmpfs already.
  #
  # This is only a backstop. Each interactive shell removes its own symlink from an EXIT trap (see
  # _sei_it_shell::activate_fnm in lib/it-shell.sh), so this sweep only catches the symlinks of shells
  # that died without running it (SIGKILL, a crash, `exec bash`). Keep the window long: a symlink's mtime
  # is when fnm created it, so a short window could remove the symlink of a long-lived shell still in use.
  if [[ "${FNM_MULTISHELL_PATH:-}" != "${HOME}/.local/state/fnm_multishells/"* ]]; then
    return
  fi

  # Disable exit on error for cleanup.
  set +e

  find "$(dirname "${FNM_MULTISHELL_PATH}")/" -type l -name '*_*' -mtime +60 -exec rm {} +
}

main
