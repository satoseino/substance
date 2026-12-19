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

if vim.env.TERM_PROGRAM == "rex" then
  require("configs.rex").setup()
end

-- All shell scripts are in Bash.
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "bash", "sh" },
  callback = function()
    vim.b.is_bash = 1
  end,
})

-- For Markdown files, map "\\ll" to `wdocs open` on machines that set a Markdown
-- server port, so that the page opens on the Rex client. Elsewhere, map it to
-- `toolkit-show-md`.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function()
    map("n", "\\ll", function()
      local curr_file = vim.fn.expand "%:p"

      local port = vim.env.TOOLKIT_SERVE_MD_PORT
      local cmd = { "toolkit-show-md", curr_file }
      if port and port ~= "" then
        cmd = { "wdocs", "open", curr_file }
      end

      local out = vim.fn.system(cmd)
      if vim.v.shell_error ~= 0 then
        vim.notify(out, vim.log.levels.ERROR)
      end
    end, { buffer = true, desc = "Convert and show the current Markdown file in browser." })
  end,
})

-- For Markdown files, map "\\lv" to `toolkit-show-md`, regardless of whether a
-- Markdown server port is set.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function()
    map("n", "\\lv", function()
      local curr_file = vim.fn.expand "%:p"

      local out = vim.fn.system { "toolkit-show-md", curr_file }
      if vim.v.shell_error ~= 0 then
        vim.notify(out, vim.log.levels.ERROR)
      end
    end, { buffer = true, desc = "Convert and show the current Markdown file with toolkit-show-md." })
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
