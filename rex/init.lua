-- Migrated from ~/.config/ghostty/config. Sessions (one per git worktree) are switched with the session picker (cmd+k).

-- Cycle through the tabs (windows) of the current session.
rex.bind("cmd+pagedown", "client.tab.next")
rex.bind("cmd+pageup", "client.tab.previous")

-- Full screen, as in Ghostty. Overrides the app's default split on this key.
rex.bind("cmd+enter", "client.window.fullscreen.toggle")

-- Ghostty: `keybind = shift+alt+-=text:—`. Types an em dash into the focused terminal.
rex.bind("shift+alt+-", "com.superlogical.terminal.write", { data = "—" })
