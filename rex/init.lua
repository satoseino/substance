-- Migrated from ~/.config/ghostty/config. Sessions (one per git worktree) are switched with the session picker (cmd+k).

-- Cycle through the tabs (windows) of the current session.
rex.bind("cmd+pagedown", "client.tab.next")
rex.bind("cmd+pageup", "client.tab.previous")

-- Go back to the pane I was in before this one, in any tab or session, and forward again, like browser history.
rex.bind("cmd+;", "client.navigate.back")
rex.bind("cmd+'", "client.navigate.forward")

-- Splits, as Ghostty's defaults: side by side (like Vim's :vsplit), and stacked.
rex.bind("cmd+d", "pane.split.right")
rex.bind("shift+cmd+d", "pane.split.down")

-- Full screen, as in Ghostty. Overrides the app's default split on this key.
rex.bind("cmd+enter", "client.window.fullscreen.toggle")

-- Ghostty: `keybind = shift+alt+-=text:—`. Types an em dash into the focused terminal.
rex.bind("shift+alt+-", "com.superlogical.terminal.write", { data = "—" })
