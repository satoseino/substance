# Bootstrap macOS

## Introduction

This document covers how to set up an ARM64 MacBook as a developer machine, geared towards Go, Python,
and JavaScript development. Work through it before running `./set-up.sh` for the first time on a new
machine.

All commands on this page should be executed from the user's home directory.

## Install Xcode Command Line Tools

```bash
xcode-select --install
```

## Install Homebrew

Use the macOS default Terminal app.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval $(/opt/homebrew/bin/brew shellenv)
brew update
brew upgrade
```

Add the following line to both `~/.zshrc` and `~/.bash_profile`. Restart terminal.

```bash
eval $(/opt/homebrew/bin/brew shellenv)
```

## Use the Latest Version of `bash`

```bash
brew install bash bash-completion@2
```

Put `bash` inside `/usr/local/bin` and add it to `/etc/shells`.

```bash
pushd /usr/local/bin
sudo ln -s /opt/homebrew/bin/bash
popd
echo '/usr/local/bin/bash' | sudo tee -a /etc/shells
```

Change the default shell for human admin user to `/usr/local/bin/bash`.

```bash
chsh -s /usr/local/bin/bash
```

Change the default shell for `root` to `/bin/bash`.

```bash
sudo chsh -s /bin/bash
```

Restart computer for the default shell change to take effect.

## Install Ghostty

Go to the [download page](https://ghostty.org/download). Download the package installer and use it.

From now on perform all CLI operations in Ghostty.

## Install Rex

Rex runs beside Ghostty, one session per git worktree (`rn`, `rt`, `rjrw`). `set-up.sh` links `~/.config/rex` to this
repo's `rex/`, which holds only `init.lua`'s key bindings. Set the rest in Rex for Mac's settings, since they don't live
in the repo:

- Typography: font size 16. Ghostty's `font-thicken` and `-calt` have no Rex equivalent.
- Theme: Gruvbox Dark. Cursor: block, no blink.
- Terminal > Keyboard: Option key → Alt (left). NeoVim's `<A-k>`, `<A-h>` and `<A-n>` mappings depend on it.
- Terminal > Shell: leave the startup command empty; the login shell is already `/usr/local/bin/bash`.
- Quick Terminal: shortcut alt+f8 (Ghostty keeps alt+f9), pinned top, height 70%. Don't rename its `quick-terminal`
  session: the daily update detects the quick terminal by that label.
- General > Client Info: turn on Remote Control, so `rn` can switch the app to a session.
- Notifications > Program Activity: turn on "Show activity in tabs" and "Show system notifications". Claude Code reports
  its own status to Rex (OSC 7501); NeoVim forwards it from `claudecode.nvim` terminals. From the CLI:
  `rex -C <client> do client.setting.notifications.activity.system_notifications value=true`.
  Each status also has its own switches. Turn on system notifications for **Done** and **Blocked**: without them Rex
  only plays a sound, and no banner appears. Leave Working off. Allow Rex in System Settings > Notifications when
  macOS asks.
- If a shortcut for cmd+Enter is recorded in the app's settings, clear it: it outranks `init.lua`'s full-screen binding.

After editing `rex/init.lua`, run `rex config reload`, then check the result with `rex -C <client> keymap`.

After Rex updates, run `git diff claude-user/settings.json`: Rex may re-add its `SessionStart` hook to the symlinked
`~/.claude/settings.json`.

## Install Development Tooling

```bash
brew install fzf bat tree jq yq git \
  neovim ripgrep luarocks \
  go uv fnm \
  gh shellcheck pre-commit \
  mongosh redis hugo

brew install satoseino/tap/cli-toolkit satoseino/tap/gelato

curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash

curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh

curl -fsSL https://claude.ai/install.sh | bash
```

Then
- install at least one LTS Nodejs version via `fnm`;
- login to GitHub via `gh auth login`;
- update AWS CLI v2 via `aws update` when needed.

## Install Go Executables

```bash
go install mvdan.cc/sh/v3/cmd/shfmt@latest
go install golang.org/x/tools/cmd/godoc@latest
go install golang.org/x/pkgsite
go install github.com/air-verse/air@latest
```

## Install Rust Executables

```bash
cargo install --locked tree-sitter-cli
```

## Install Jarvis Registry CLI

[Jarvis Registry CLI](https://github.com/ascending-llc/jarvis-registry-cli) is the companion CLI for the
`jarvis-registry` MCP server; it also syncs additional Claude Code skills.

```bash
brew install ascending-llc/jarvis/jarvis-registry
```

Then follow the steps listed in the Homebrew formulae caveats.

## Set Up `terminal-notifier` for Claude Code Notifications (Ghostty only)

This repo wires `bin/claude-notify` into Claude Code's global `Notification` hook (via the symlinked
`~/.claude/settings.json`) to send sticky macOS notifications when a session needs input. It only acts when
`TERM_PROGRAM` is `ghostty`. In Rex, VS Code, Terminal.app and elsewhere it does nothing; Rex shows Claude Code's
own status reports instead (see "Install Rex"). That script shells out to `terminal-notifier`, which needs one-time
setup.

```bash
brew install terminal-notifier
```

Symlink the app bundle into `~/Applications` — Notification Center only grants permission to apps under
`/Applications` or `~/Applications`, not the Homebrew Cellar.

```bash
ln -s "$(brew --prefix)/opt/terminal-notifier/terminal-notifier.app" ~/Applications/terminal-notifier.app
```

Grant `terminal-notifier` notification permission on first run, then in System Settings → Notifications →
terminal-notifier, set alert style to **Alerts** (not Banners) so `-sticky` isn't ignored.
