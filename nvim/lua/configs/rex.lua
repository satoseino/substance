-- Copy yanks and deletes to the clipboard of the machine running the Rex app, via OSC 52, so `cmd+v` pastes them in
-- any Rex pane, e.g. claudecode.nvim's. The `clipboard` provider still writes this machine's clipboard; on a remote
-- host that is the remote one, which the Rex app can't see.
--
-- Neither `setup()` nor `copy()` checks that nvim runs in Rex; the callers (autocmds.lua, mappings.lua) do.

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
end

return M
