return {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  opts = {
    provider = "auto",
    terminal_cmd = "claude --dangerously-skip-permissions",
    terminal = {
      split_width_percentage = 0.45,
    },
  },
  config = function(_, opts)
    -- claudecode.nvim's rex provider requires REX_SESSION, which Rex stopped setting in 0.1.0-preview.23 (REX_BLOCK
    -- replaced it), so "auto" never picks Rex. Recover the session from REX_BLOCK before setup.
    if
      vim.env.TERM_PROGRAM == "rex"
      and vim.env.REX_BLOCK
      and not vim.env.REX_SESSION
      and vim.fn.executable "rex" == 1
    then
      local res = vim
        .system({ "rex", "--autostart=false", "block", "inspect", vim.env.REX_BLOCK, "--json" }, { text = true })
        :wait(2000)
      local ok, info = pcall(vim.json.decode, res.code == 0 and res.stdout or "")
      if ok and type(info) == "table" and type(info.session_id) == "string" then
        vim.env.REX_SESSION = info.session_id
      else
        vim.notify("claudecode: could not resolve REX_SESSION from REX_BLOCK", vim.log.levels.WARN)
      end
    end

    require("claudecode").setup(opts)
  end,
  keys = {
    { "<leader>a", nil, desc = "Claude Code" },
    { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
    { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude" },
    { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
    { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer" },
    { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send to Claude" },
    {
      "<leader>as",
      "<cmd>ClaudeCodeTreeAdd<cr>",
      desc = "Add file",
      ft = { "NvimTree", "neo-tree", "oil", "minifiles", "netrw" },
    },
    {
      "<leader>aw",
      function()
        local pct_str = vim.fn.input "Claude Code width %: "
        if pct_str == "" then
          return
        end

        local pct = tonumber(pct_str)
        if not pct or pct < 0 or pct > 100 then
          vim.notify("Expected an integer 0–100, got: " .. pct_str, vim.log.levels.WARN)

          return
        end

        local bufnr = require("claudecode.terminal").get_active_terminal_bufnr()
        if not bufnr then
          vim.notify("No active Claude Code terminal", vim.log.levels.WARN)

          return
        end

        local win = vim.fn.bufwinid(bufnr)
        if win == -1 then
          vim.notify("Claude Code terminal is not currently visible", vim.log.levels.WARN)

          return
        end

        vim.api.nvim_win_set_width(win, math.max(1, math.floor(vim.o.columns * pct / 100)))
      end,
      desc = "Set Claude width",
    },
  },
}
