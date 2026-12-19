-- Headless cases for nvim/lua/configs/rex.lua. Run one with:
--   nvim --clean -l test/nvim/rex_cases.lua <case>
-- Exits non-zero with a message on the first failed assert. test/nvim_rex.sh runs each case as a bats test.

-- This file is <repo>/test/nvim/rex_cases.lua.
local this_file = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p")
local repo = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(this_file)))
vim.opt.runtimepath:prepend(repo .. "/nvim")

-- Record every nvim_ui_send call. The handler looks up `vim.api.*` at call time, so the recorder installed here is
-- what it calls.
local ui_sent = {}

local function setup()
  vim.api.nvim_ui_send = function(data)
    table.insert(ui_sent, data)
  end
  require("configs.rex").setup()
end

local function fmt(v)
  return vim.inspect(v)
end

local function eq(expected, actual, what)
  assert(vim.deep_equal(expected, actual), ("%s: expected %s, got %s"):format(what, fmt(expected), fmt(actual)))
end

-- A scratch buffer holding known lines, cursor on the first word.
local function scratch(lines)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buf)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
end

local function decode_osc52(payload)
  local b64 = payload:match "^\27%]52;c;(.*)\7$"
  assert(b64, "not an OSC 52 write: " .. fmt(payload))
  return vim.base64.decode(b64)
end

-- Runs `cmd` on a scratch buffer and asserts that exactly one OSC 52 write carried `expected`.
local function sends(cmd, expected)
  setup()
  scratch { "hello world", "second" }
  vim.cmd(cmd)
  assert(#ui_sent == 1, ("expected one nvim_ui_send call after %s, got %s"):format(cmd, fmt(ui_sent)))
  eq(expected, decode_osc52(ui_sent[1]), "decoded payload after " .. cmd)
end

local cases = {}

function cases.yank_word()
  setup()
  scratch { "hello world" }
  vim.cmd "normal! yiw"
  eq({ "\27]52;c;" .. vim.base64.encode "hello" .. "\7" }, ui_sent, "nvim_ui_send calls")
end

function cases.yank_line()
  sends("normal! yy", "hello world\n")
end

function cases.yank_named_register_ignored()
  setup()
  scratch { "hello world", "second" }
  vim.cmd 'normal! "ayy'
  eq({}, ui_sent, "nvim_ui_send calls")
end

function cases.delete_line()
  sends("normal! dd", "hello world\n")
end

function cases.change_word()
  sends("normal! cwbye", "hello")
end

function cases.delete_char()
  sends("normal! x", "h")
end

function cases.copy_text()
  setup()
  require("configs.rex").copy "lua/a.lua"
  eq({ "\27]52;c;" .. vim.base64.encode "lua/a.lua" .. "\7" }, ui_sent, "nvim_ui_send calls")
end

-- Runs `printf <format>` in a real terminal buffer and waits for nvim to handle its output. The trailing OSC 777 marks
-- the end: once its TermRequest arrives, every earlier sequence has been handled.
local function term_printf(format)
  -- Keep the OSC 52 write away from the real clipboard.
  local function copy() end
  local function paste()
    return { { "" }, "v" }
  end
  vim.g.clipboard = {
    name = "fake",
    copy = { ["+"] = copy, ["*"] = copy },
    paste = { ["+"] = paste, ["*"] = paste },
  }

  setup()
  local finished = false
  vim.api.nvim_create_autocmd("TermRequest", {
    callback = function(ev)
      finished = finished or ev.data.sequence:match "^\27%]777;done" ~= nil
    end,
  })
  vim.cmd "enew"
  local job = vim.fn.jobstart(
    { "sh", "-c", 'printf "$1"; sleep 5', "sh", format .. "\\033]777;done\\007" },
    { term = true }
  )
  local ok = vim.wait(5000, function()
    return finished
  end)
  vim.fn.jobstop(job)
  assert(ok, "the terminal buffer's output was not handled in time")
end

function cases.terminal_osc52_write_forwarded()
  local b64 = vim.base64.encode "hello"
  term_printf("\\033]52;c;" .. b64 .. "\\007")
  eq({ "\27]52;c;" .. b64 .. "\7" }, ui_sent, "nvim_ui_send calls")
end

function cases.terminal_osc52_read_not_forwarded()
  term_printf "\\033]52;c;?\\007"
  eq({}, ui_sent, "nvim_ui_send calls")
end

function cases.setup_twice_one_handler()
  setup()
  require("configs.rex").setup()
  eq(1, #vim.api.nvim_get_autocmds { group = "sei_rex", event = "TextYankPost" }, "TextYankPost handlers")
  eq(1, #vim.api.nvim_get_autocmds { group = "sei_rex", event = "TermRequest" }, "TermRequest handlers")
  eq(2, #vim.api.nvim_get_autocmds { group = "sei_rex" }, "sei_rex autocmds")
end

local name = arg[1]
local case = name and cases[name]
if not case then
  error(("unknown case %s; known: %s"):format(fmt(name), table.concat(vim.tbl_keys(cases), ", ")))
end
case()
