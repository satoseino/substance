require "nvchad.mappings"

local map = vim.keymap.set
local del = vim.keymap.del

-- Delete the "toggle relative number" key map set by NvChad.
del("n", "<leader>rn")

-- Delete the "toggle floating term", "toggle vertical term" and "toggle horizontal term" key maps set by NvChad.
del({ "n", "t" }, "<A-i>")
del({ "n", "t" }, "<A-v>")
del({ "n", "t" }, "<A-h>")

-- Delete the "toggle new horizontal term" and "toggle new vertical term" key maps set by NvChad.
del("n", "<leader>h")
del("n", "<leader>v")

-- Delete the "toggle line number" key map set by NvChad.
del("n", "<leader>n")

-- Delete the <C-x> key map that escape terminal mode. Use <A-n> instead.
-- <C-x> is reserved for Readline.
del("t", "<C-x>")

local function buf_cwd_relpath()
  local bufpath = vim.fn.resolve(vim.api.nvim_buf_get_name(0))
  if bufpath == "" then
    return nil
  end
  local cwd = vim.fn.resolve(vim.fn.getcwd()) .. "/"
  return bufpath:sub(1, #cwd) == cwd and bufpath:sub(#cwd + 1) or bufpath
end

-- Put `text` in the plus register and, inside Rex, also in the clipboard of the machine running the Rex app.
local function copy_to_plus(text)
  vim.fn.setreg("+", text)
  if vim.env.TERM_PROGRAM == "rex" then
    require("configs.rex").copy(text)
  end
end

-- Show relative path of the current buffer to CWD.
map("n", "\\be", function()
  local relpath = buf_cwd_relpath()
  if relpath then
    print(relpath)
  end
end, { desc = "echo relative path of the current buffer to CWD." })

-- Put relative path of the current buffer to CWD in the plus register.
map("n", "\\bp", function()
  local relpath = buf_cwd_relpath()
  if relpath then
    copy_to_plus(relpath)
  end
end, { desc = "put relative path of the current buffer to CWD in the plus register." })

-- Put absolute path of the current buffer in the plus register.
map("n", "\\ba", function()
  local bufpath = vim.fn.resolve(vim.api.nvim_buf_get_name(0))
  if bufpath ~= "" then
    copy_to_plus(bufpath)
  end
end, { desc = "put absolute path of the current buffer in the plus register." })

-- Telescope find file under certain directory.
map("n", "<leader>fu", function()
  local dir = vim.fn.input {
    prompt = "Find under directory: ",
    default = "",
    completion = "dir",
  }

  dir = vim.fn.fnamemodify(dir, ":p")

  if vim.fn.isdirectory(dir) ~= 1 then
    vim.notify("Error: " .. dir .. " is not a directory.", vim.log.levels.ERROR)

    return
  end

  require("telescope.builtin").find_files {
    cwd = dir,
  }
end, { desc = "telescope find files under the specified directory." })

-- Telescope grep under certain directory.
map("n", "<leader>gu", function()
  local dir = vim.fn.input {
    prompt = "Grep under directory: ",
    default = "",
    completion = "dir",
  }

  require("telescope.builtin").live_grep {
    cwd = dir,
  }
end, { desc = "telescope live grep under the specified directory." })

-- Telescope find file from highlighted
map("v", "<leader>ff", function()
  -- The callback runs while still in visual mode context, so '< / '> marks
  -- haven't been committed yet. Yank to a temporary register instead, mirroring
  -- how telescope's own grep_string handles visual selections.
  local saved = vim.fn.getreg "v"
  vim.cmd [[noautocmd sil norm! "vy]]
  local selection = vim.fn.getreg "v"
  vim.fn.setreg("v", saved)

  require("telescope.builtin").find_files {
    default_text = selection,
  }
end, { desc = "telescope find files from visual selection." })

-- Toggle the current htoggleTerm between bottom and fullscreen.
map("t", "<A-k>", function()
  -- Get alternate buffer number.
  local alt_buf = vim.fn.bufnr "#"

  if alt_buf == -1 or not vim.api.nvim_buf_is_valid(alt_buf) then
    -- If alternate buffer doesn't exist or is invalid, just return.
    return
  end

  if vim.fn.bufwinnr(alt_buf) > 0 then
    -- If alternate buffer is visible, terminal window is at the bottom. Make it fullscreen.

    -- Exit from terminal mode to normal mode.
    vim.cmd.stopinsert()

    -- Move to the window above the terminal.
    vim.cmd "wincmd k"

    -- Hide the window.
    vim.cmd "hide"

    -- Return to insert mode in the terminal window
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("a", true, false, true), "n", false)
  else
    -- If alternate buffer is not visible, terminal window is fullscreen. Resize it to bottom.

    -- switch to alternate buffer.
    vim.api.nvim_set_current_buf(alt_buf)

    -- Open up terminal at the bottom again.
    require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
  end
end, { desc = "toggle the current htoggleTerm between bottom and fullscreen." })

-- Open the current htoggleTerm and make it fullscreen.
map("n", "<A-k>", function()
  local cur_win = vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_get_current_buf()

  local is_terminal = vim.api.nvim_get_option_value("buftype", { buf = cur_buf }) == "terminal"

  if is_terminal then
    vim.cmd "wincmd k"

    if vim.api.nvim_get_current_win() ~= cur_win then
      vim.cmd "hide"

      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("a", true, false, true), "n", false)
    else
      -- Terminal is already fullscreen; toggle it to the bottom.
      local alt_buf = vim.fn.bufnr "#"

      if alt_buf == -1 or not vim.api.nvim_buf_is_valid(alt_buf) then
        return
      end

      vim.api.nvim_set_current_buf(alt_buf)

      require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
    end
  else
    require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }

    vim.cmd.stopinsert()

    vim.cmd "wincmd k"

    vim.cmd "hide"

    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("a", true, false, true), "n", false)
  end
end, { desc = "toggle the current htoggleTerm between bottom and fullscreen." })

map({ "n" }, "<A-h>", function()
  local cur_buf = vim.api.nvim_get_current_buf()

  local is_terminal = vim.api.nvim_get_option_value("buftype", { buf = cur_buf }) == "terminal"

  if is_terminal then
    local alt_buf = vim.fn.bufnr "#"

    if alt_buf == -1 or not vim.api.nvim_buf_is_valid(alt_buf) then
      return
    end

    if vim.fn.bufwinnr(alt_buf) > 0 then
      require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
    else
      -- Terminal is fullscreen; switch to alt buffer to hide it without closing the window.
      vim.api.nvim_set_current_buf(alt_buf)
    end
  else
    require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
  end
end, { desc = "open a new htoggleTerm at the bottom of the window." })

map("t", "<A-h>", function()
  -- Get alternate buffer number
  local alt_buf = vim.fn.bufnr "#"

  if alt_buf == -1 or not vim.api.nvim_buf_is_valid(alt_buf) then
    -- If alternate buffer doesn't exist or is invalid, just return.
    return
  end

  if vim.fn.bufwinnr(alt_buf) > 0 then
    -- If alternate buffer is visible, terminal is already at bottom.
    -- Just use "nvchad.term.toggle" to hide it.
    require("nvchad.term").toggle { pos = "sp", id = "htoggleTerm" }
  else
    -- If alternate buffer is not visible, set it as the current buffer,
    -- and terminal is automatically hidden.
    vim.api.nvim_set_current_buf(alt_buf)
  end
end, { desc = "hide the current htoggleTerm, fullscreen or not." })

-- Wrap words under cursor inside backticks
local function wrap_in_backticks(boundary_pat)
  local _, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  local cur = col + 1 -- convert to 1-indexed for Lua string ops

  if cur > #line or line:sub(cur, cur):match(boundary_pat) then
    return
  end

  local word_start = cur
  while word_start > 1 and not line:sub(word_start - 1, word_start - 1):match(boundary_pat) do
    word_start = word_start - 1
  end

  local word_end = cur
  while word_end < #line and not line:sub(word_end + 1, word_end + 1):match(boundary_pat) do
    word_end = word_end + 1
  end

  local new_line = line:sub(1, word_end) .. "`" .. line:sub(word_end + 1)
  new_line = new_line:sub(1, word_start - 1) .. "`" .. new_line:sub(word_start)
  vim.api.nvim_set_current_line(new_line)
end

map({ "n" }, "<leader>wg", function()
  wrap_in_backticks "%s"
end, {
  desc = "wrap greedily the current words under cursor inside backticks. Boundaries are leftmost and right most empty space characters.",
})

map({ "n" }, "<leader>wl", function()
  wrap_in_backticks "[%s,.:;]"
end, {
  desc = "wrap lazily the current words under cursor inside backticks. Boundaries are leftmost and right most empty space character, comma, period, colon, semi-colon.",
})

-- Close all unmodified buffers
map({ "n" }, "\\bc", function()
  local cur = vim.api.nvim_get_current_buf()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf ~= cur and vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and not vim.bo[buf].modified then
      vim.api.nvim_buf_delete(buf, {})
    end
  end
end, { desc = "close all unmodified buffers except the current one." })

-- Jumping out of terminal mode
map({ "t" }, "<A-n>", function()
  vim.cmd.stopinsert()
end, { desc = "jumping out of terminal mode." })

-- Strip the longest common leading whitespace from `lines` in place.
-- Returns false when there is no common indent to strip.
local function dedent_lines(lines)
  local prefix = nil
  for _, line in ipairs(lines) do
    if line:match "%S" then
      local indent = line:match "^(%s*)"
      if prefix == nil then
        prefix = indent
      else
        local i = 1
        while i <= #prefix and i <= #indent and prefix:sub(i, i) == indent:sub(i, i) do
          i = i + 1
        end
        prefix = prefix:sub(1, i - 1)
      end
    end
  end

  if not prefix or prefix == "" then
    return false
  end

  for i, line in ipairs(lines) do
    if line:sub(1, #prefix) == prefix then
      lines[i] = line:sub(#prefix + 1)
    end
  end

  return true
end

local function md_is_rule(line)
  local compact = line:gsub("%s", "")
  return compact:match "^%-%-%-+$" ~= nil
    or compact:match "^%*%*%*+$" ~= nil
    or compact:match "^___+$" ~= nil
    or compact:match "^=+$" ~= nil
end

-- Markdown lines that must start on their own line, so are never joined onto the previous one.
local function md_starts_block(line)
  return line:match "^%s*[-*+]%s" ~= nil -- bullet list item
    or line:match "^%s*%d+[.)]%s" ~= nil -- ordered list item
    or line:match "^%s*#+%s" ~= nil -- ATX heading
    or line:match "^%s*>" ~= nil -- blockquote
    or line:match "^%s*|" ~= nil -- table row
    or line:match "^%s*</?%a" ~= nil -- HTML block
    or md_is_rule(line) -- thematic break / setext underline
end

-- Markdown lines that nothing may be joined onto.
local function md_ends_block(line)
  return line:match "^%s*#+%s" ~= nil or line:match "^%s*|" ~= nil or line:match "^%s*</?%a" ~= nil or md_is_rule(line)
end

-- Join hard-wrapped markdown lines (e.g. yanked from a terminal buffer) back into one line per paragraph / list item.
-- Fenced code blocks are left untouched. When unsure, a line is kept as-is rather than joined.
local function unwrap_md_lines(lines)
  local out = {}
  local in_fence = false
  local can_join = false

  for _, line in ipairs(lines) do
    if line:match "^%s*```" or line:match "^%s*~~~" then
      in_fence = not in_fence
      table.insert(out, line)
      can_join = false
    elseif in_fence or not line:match "%S" then
      table.insert(out, line)
      can_join = false
    elseif can_join and not md_starts_block(line) then
      out[#out] = (out[#out]:gsub("%s+$", "")) .. " " .. (line:gsub("^%s+", ""))
    else
      table.insert(out, line)
      can_join = not md_ends_block(line)
    end
  end

  return out
end

-- Dedent in the plus register
map({ "n" }, "<leader>do", function()
  local lines = vim.split(vim.fn.getreg "+", "\n", { plain = true })
  if dedent_lines(lines) then
    copy_to_plus(table.concat(lines, "\n"))
  end
end, { desc = "dedent the string in the plus register." })

-- Dedent and unwrap markdown in the plus register
map({ "n" }, "<leader>dp", function()
  local lines = vim.split(vim.fn.getreg "+", "\n", { plain = true })
  dedent_lines(lines)
  copy_to_plus(table.concat(unwrap_md_lines(lines), "\n"))
end, { desc = "dedent and unwrap the markdown string in the plus register." })

local sei_kpath_absolute = false

local function buf_path()
  local bufpath = vim.fn.resolve(vim.api.nvim_buf_get_name(0))
  if bufpath == "" then
    return nil
  end
  if sei_kpath_absolute then
    return bufpath
  end
  local git_root = vim.fs.root(bufpath, { ".git" })
  local root = (git_root or vim.fn.resolve(vim.fn.getcwd())) .. "/"
  return bufpath:sub(1, #root) == root and bufpath:sub(#root + 1) or bufpath
end

-- toggle absolute/relative path in <leader>ks and <leader>kb
map({ "n" }, "<leader>kt", function()
  sei_kpath_absolute = not sei_kpath_absolute
  vim.notify(
    "<leader>ks/<leader>kb now use " .. (sei_kpath_absolute and "absolute" or "relative") .. " path.",
    vim.log.levels.INFO
  )
end, { desc = "toggle absolute/relative path in <leader>ks and <leader>kb." })

-- put Claude Code style line range reference in the plus register
map({ "x" }, "<leader>ks", function()
  local path = buf_path()
  if not path then
    return
  end
  local start_line = vim.fn.line "v"
  local end_line = vim.fn.line "."
  if start_line > end_line then
    start_line, end_line = end_line, start_line
  end
  copy_to_plus(string.format("@%s#L%d-%d", path, start_line, end_line))
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
end, { desc = "put Claude Code line range reference in the plus register." })

-- put Claude Code style file reference in the plus register
map({ "n" }, "<leader>kb", function()
  local path = buf_path()
  if not path then
    return
  end
  copy_to_plus("@" .. path)
end, { desc = "put Claude Code file reference in the plus register." })
