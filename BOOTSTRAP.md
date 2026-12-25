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

## Install Rex

Go to the [download page](https://www.superlogical.com/rex/docs/installation). Download the package installer and install.

`set-up.sh` links `~/.config/rex` to this repo's `rex/`, which holds only `init.lua`'s key bindings.
Set the following in Rex for Mac's settings, since they don't live in the repo:

- Theme > Import Theme: Gruvbox Dark.
- Terminal > Cursor: block, no blink.
- Terminal > Typography: font size 16, JetBrainsMono Nerd Font Mono.
- Terminal > Typography > Advanced font settings: disable Ligatures, enable Font smoothing.
- Terminal > Keyboard: Option key → Alt (left). NeoVim's `<A-k>`, `<A-h>` and `<A-n>` mappings depend on it.
- Terminal > Shell: leave the startup command empty; the login shell is already `/usr/local/bin/bash`.
- Interface > Panes > Customize panes > Splits & Focus: turn off "Autobalance splits"—this is for the `claudecode.nvim` plugin.
- Interface > Quick Terminal: shortcut `alt+f9`.
- Interface > Quick Terminal > Customize Quick Terminal: pinned top, height 70%.
  Don't rename its `quick-terminal` session—`rt` and `rn` reserve that label for the quick terminal.
- General > Client Info: turn on Remote Control, so `rn` can switch the app to a session.
- Notifications > Program Activity: turn on "Show activity in tabs", "Show system notifications", "Badge Dock icon",
  and "Play sounds". Claude Code reports its own status to Rex (OSC 7501); `claudecode.nvim` runs it in a Rex pane.
- If a shortcut for `cmd+Enter` is recorded in the app's settings, clear it: it outranks `init.lua`'s full-screen binding.

From now on perform all CLI operations in Rex.

## Install Development Tooling

```bash
brew install fzf bat tree jq yq git \
  neovim ripgrep luarocks \
  go uv fnm \
  gh shellcheck shfmt pre-commit parallel \
  mongosh redis hugo

# Acknowledge GNU parallel's citation notice once (type "will cite").
parallel --citation

brew install satoseino/tap/cli-toolkit satoseino/tap/gelato

curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash

curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh

curl -fsSL https://claude.ai/install.sh | bash
```

Then
- install an LTS Node.js version and make it the default: `fnm install 22 && fnm default 22`
  (see [Node.js](#nodejs));
- login to GitHub via `gh auth login`;
- update AWS CLI v2 via `aws update` when needed.

## Install Go Executables

```bash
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

## Notes

The following are not for first-time setup operations, but for future reference only.

### Rex

- After editing `rex/init.lua`, run `rex config reload`, then check the result with `rex keymap`.

- After Rex updates, it may re-add its `SessionStart` hook to `claude-user/settings.json`.
  Manually remove the hook every time it's re-added. We want to install the latest `rex` skill
  but NOT install the hook. There is currently no Rex setting for this particular behavior,
  so we use the `check-no-rex-hook` local pre-commit hook to prevent it.

### Node.js

`fnm` only installs Node.js versions and sets the default one. Its shell integration (`fnm env`) is deliberately not
used, so `fnm use` and switching on `cd` don't work. Every shell gets the default version through a fixed `PATH` entry,
`~/.local/share/fnm/aliases/default/bin`.

```bash
fnm install 24      # Install a version.
fnm default 24      # Make it the default in every shell, including open ones.
fnm uninstall 22    # Remove a version that is no longer the default.
```

Set a new default before uninstalling the current one. Otherwise, `node` falls back to another copy on `PATH`
(e.g. Homebrew's), or is not found.

To run one command with a project's pinned version (`.nvmrc` or `.node-version`), use `fnm exec -- <command>`. Without
such a file, use `fnm exec --using=24 -- <command>`.
