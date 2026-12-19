-- Copy yanks and deletes to the clipboard of the machine running the Rex app, via OSC 52, so `cmd+v` pastes them in
-- any Rex pane, e.g. claudecode.nvim's. The `clipboard` provider still writes this machine's clipboard; on a remote
-- host that is the remote one, which the Rex app can't see.
--
-- Neither `setup()` nor `copy()` checks that nvim runs in Rex; the callers (autocmds.lua, mappings.lua,
-- plugins/init.lua) do.

local M = {}

-- Send `text` to the Rex app's clipboard. Call it after `setreg()`, which does not fire TextYankPost.
function M.copy(text)
  vim.api.nvim_ui_send("\27]52;c;" .. vim.base64.encode(text) .. "\7")
end

function M.setup()
  local group = vim.api.nvim_create_augroup("sei_rex", { clear = true })

  vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
      local ev = vim.v.event
      if not (ev.regname == "" or ev.regname == "+" or ev.regname == "*") then
        return
      end
      local text = table.concat(ev.regcontents, "\n") .. (ev.regtype == "V" and "\n" or "")
      M.copy(text)
    end,
  })

  -- Forward OSC 52 clipboard writes from programs in terminal buffers, e.g. `pcwd`; nvim would otherwise only pass them
  -- to the `clipboard` provider. Reads (`?`) are not forwarded: Rex's reply would reach nvim, not the program.
  -- `:h terminal-osc52` says these writes emit no TermRequest, but they do (checked on 0.13.0; tested in
  -- test/nvim/rex_cases.lua).
  vim.api.nvim_create_autocmd("TermRequest", {
    group = group,
    callback = function(ev)
      local seq = ev.data.sequence
      if seq:match "^\27%]52;[^;]*;[^?]" then
        vim.api.nvim_ui_send(seq .. ev.data.terminator)
      end
    end,
  })
end

return M
