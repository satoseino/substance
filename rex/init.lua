-- Migrated from ~/.config/ghostty/config, then adapted to one Rex session per git worktree.

-- Go to the Nth session in server order, skipping the quick terminal's session.
-- A key press has a client, so this needs no Remote Control. `session.move` reorders sessions.
rex.action {
  name = "goto_session",
  title = "Go to session N",
  args = { index = "integer" },
  run = function(_, args)
    local n = 0
    for _, session in ipairs(rex.call("session.list").sessions or {}) do
      if session.label ~= "quick-terminal" then
        n = n + 1
        if n == args.index then
          rex.client.queue("session.select", { session_id = session.session_id })
          return
        end
      end
    end
  end,
}

-- In Ghostty these keys switched tabs, and each worktree had its own tab. Here each worktree has its own session.
for i = 1, 9 do
  rex.bind("cmd+" .. i, "goto_session", { index = i })
end
rex.bind("cmd+pagedown", "session.next")
rex.bind("cmd+pageup", "session.previous")

-- Full screen, as in Ghostty. Overrides the app's default split on this key.
rex.bind("cmd+enter", "client.window.fullscreen.toggle")

-- Ghostty: `keybind = shift+alt+-=text:—`. Types an em dash into the focused terminal.
rex.bind("shift+alt+-", "com.superlogical.terminal.write", { data = "—" })
