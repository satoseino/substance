require "nvchad.autocmds"

require("configs.fold").setup()

local map = vim.keymap.set

-- NvChad's nvdash and terminal set `number = false` as a window-local option.
-- NeoVim copies window-local options to new splits, so opening any split from
-- those windows propagates the missing line numbers. Re-assert it on entry.
vim.api.nvim_create_autocmd("BufWinEnter", {
  callback = function(args)
    if vim.bo[args.buf].buftype == "" then
      vim.wo.number = true
    end
  end,
})

-- In Rex, forward Claude Code's OSC 7501 status reports (and OSC 777 notifications and OSC 52 clipboard writes, e.g.
-- from `/copy`) from terminal buffers, e.g. claudecode.nvim's, to the host terminal; nvim's terminal emulator would
-- otherwise swallow them. OSC 52 clipboard reads (`?`) are not forwarded: Rex's reply would reach nvim, not the program.
-- The `7501;?` support query is answered here instead of forwarded: Rex's reply would reach nvim, not the program that
-- asked, and Claude Code sends no status reports unless the query is answered.
if vim.env.TERM_PROGRAM == "rex" then
  -- Rex's own reply to `OSC 7501;?`, captured from a Rex pane (2026-12-04); sent with the query's terminator.
  local rex_7501_reply = "\27]7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth"

  vim.api.nvim_create_autocmd("TermRequest", {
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

-- All shell scripts are in Bash.
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "bash", "sh" },
  callback = function()
    vim.b.is_bash = 1
  end,
})

-- For Markdown files, map "\\ll" to `toolkit-show-md`.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function()
    map("n", "\\ll", function()
      local curr_file = vim.fn.expand "%:p"

      local out = vim.fn.system { "toolkit-show-md", curr_file }
      if vim.v.shell_error ~= 0 then
        vim.notify(out, vim.log.levels.ERROR)
      end
    end, { buffer = true, desc = "Convert and show the current Markdown file in browser." })
  end,
})

-- For JS/TS files, add the "grl" mapping.
vim.api.nvim_create_autocmd("FileType", {
  pattern = {
    "javascript",
    "javascriptreact",
    "javascript.jsx",
    "typescript",
    "typescriptreact",
    "typescript.tsx",
  },
  callback = function()
    map("n", "grl", function()
      vim.cmd "LspTypescriptSourceAction"
    end, { buffer = true, desc = "List TypeScript source actions." })
  end,
})

-- The ruff and jedi-language-server LSPs are used together. Disable hover capability from ruff.
-- In plugins.lspconfig, disable jedi-language-server diagnostics since ruff handles linting.
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("lsp_attach_disable_ruff_hover", { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client == nil then
      return
    end
    if client.name == "ruff" then
      -- Disable hover in favor of jedi-language-server
      client.server_capabilities.hoverProvider = false
    end
  end,
  desc = "LSP: Disable hover capability from Ruff",
})
