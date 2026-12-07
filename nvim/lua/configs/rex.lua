-- Forward Claude Code's OSC 7501 status reports (and OSC 777 notifications and OSC 52 clipboard writes, e.g. from
-- `/copy`) from terminal buffers, e.g. claudecode.nvim's, to the host terminal; nvim's terminal emulator would
-- otherwise swallow them. OSC 52 clipboard reads (`?`) are not forwarded: Rex's reply would reach nvim, not the program.
-- The `7501;?` support query is answered here instead of forwarded: Rex's reply would reach nvim, not the program that
-- asked, and Claude Code sends no status reports unless the query is answered.
--
-- `setup()` does not check that nvim runs in Rex; the caller (autocmds.lua) does.

local M = {}

-- Rex's own reply to `OSC 7501;?`, captured from a Rex pane (2026-12-04); sent with the query's terminator.
local rex_7501_reply = "\27]7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth"

function M.setup()
  local group = vim.api.nvim_create_augroup("sei_rex", { clear = true })

  vim.api.nvim_create_autocmd("TermRequest", {
    group = group,
    callback = function(ev)
      local seq = ev.data.sequence
      if seq:match "^\27%]7501;%?" then
        local channel = vim.bo[ev.buf].channel
        if channel and channel > 0 then
          vim.api.nvim_chan_send(channel, rex_7501_reply .. ev.data.terminator)
        end
      elseif seq:match "^\27%]7501;" or seq:match "^\27%]777;notify;" or seq:match "^\27%]52;[^;]*;[^?]" then
        vim.api.nvim_ui_send(seq .. ev.data.terminator)
      end
    end,
  })

  -- Also copy yanks to the clipboard of the machine running the Rex app, via OSC 52. The `clipboard` provider still
  -- writes this machine's clipboard; on a remote host that is the remote one, which the Rex app can't see.
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
      local ev = vim.v.event
      if ev.operator ~= "y" or not (ev.regname == "" or ev.regname == "+" or ev.regname == "*") then
        return
      end
      local text = table.concat(ev.regcontents, "\n") .. (ev.regtype == "V" and "\n" or "")
      vim.api.nvim_ui_send("\27]52;c;" .. vim.base64.encode(text) .. "\7")
    end,
  })
end

return M
