return {
  -- Always load which-key.
  {
    "folke/which-key.nvim",
    lazy = false,
  },

  -- Add onto nvim-tree defaults.
  {
    "nvim-tree/nvim-tree.lua",
    opts = {
      on_attach = function(bufnr)
        local api = require "nvim-tree.api"
        api.config.mappings.default_on_attach(bufnr)

        if vim.env.TERM_PROGRAM ~= "rex" then
          return
        end

        -- nvim-tree copies names and paths with `setreg()`, which does not fire TextYankPost. Forward them to the Rex
        -- app's clipboard too.
        local function map_copy(modes, lhs, copy, desc)
          vim.keymap.set(modes, lhs, function()
            copy()
            require("configs.rex").copy(vim.fn.getreg "+")
          end, { buffer = bufnr, silent = true, nowait = true, desc = "nvim-tree: " .. desc })
        end

        map_copy("n", "y", api.fs.copy.filename, "Copy Name")
        map_copy("n", "Y", api.fs.copy.relative_path, "Copy Relative Path")
        map_copy("n", "ge", api.fs.copy.basename, "Copy Basename")
        map_copy({ "n", "x" }, "gy", api.fs.copy.absolute_path, "Copy Absolute Path")
      end,
      filters = {
        git_ignored = false,
        dotfiles = false,
      },
      filesystem_watchers = {
        enable = true,
        ignore_dirs = { ".venv", "__pycache__", "*.egg-info", ".mypy_cache", ".pytest_cache", ".ruff_cache" },
      },
      actions = {
        expand_all = {
          exclude = { ".venv", ".git", "__pycache__", ".mypy_cache", ".pytest_cache", ".ruff_cache" },
        },
      },
    },
  },

  -- Ensure tree-sitter parsers.
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = {
        "go",
        "bash",
        "python",
        "javascript",
        "typescript",
        "java",
        "vim",
        "lua",
        "vimdoc",
        "html",
        "css",
        "awk",
        "markdown",
        "markdown_inline",
      },
    },
    lazy = false,
    branch = "main",
  },
}
