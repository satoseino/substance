-- Headless cases for nvim/lua/configs/rex.lua. Run one with:
--   nvim --clean -l test/nvim/rex_cases.lua <case>
-- Exits non-zero with a message on the first failed assert. test/nvim_rex.sh runs each case as a bats test.

-- This file is <repo>/test/nvim/rex_cases.lua.
local this_file = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p")
local repo = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(this_file)))
vim.opt.runtimepath:prepend(repo .. "/nvim")

-- Record every nvim_ui_send and nvim_chan_send call. The handlers look up `vim.api.*` at call time, so the recorders
-- installed here are what they call.
local ui_sent, chan_sent = {}, {}

local function stub_sends()
  vim.api.nvim_ui_send = function(data)
    table.insert(ui_sent, data)
  end
  vim.api.nvim_chan_send = function(chan, data)
    table.insert(chan_sent, { chan = chan, data = data })
  end
end

local function setup()
  stub_sends()
  require("configs.rex").setup()
end

local function fmt(v)
  return vim.inspect(v)
end

local function eq(expected, actual, what)
  assert(vim.deep_equal(expected, actual), ("%s: expected %s, got %s"):format(what, fmt(expected), fmt(actual)))
end

-- A buffer with a real job channel, as a terminal buffer has.
local function term_buf()
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_set_current_buf(buf)
  vim.fn.jobstart({ "cat" }, { term = true })
  local channel = vim.bo[buf].channel
  assert(channel and channel > 0, "terminal buffer has no channel")
  return buf, channel
end

local function term_request(buf, sequence, terminator)
  vim.api.nvim_exec_autocmds("TermRequest", {
    buffer = buf,
    data = { sequence = sequence, terminator = terminator },
  })
end

local reply = "\27]7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth"

local function answers_7501_query(terminator)
  setup()
  local buf, channel = term_buf()
  term_request(buf, "\27]7501;?", terminator)
  eq({ { chan = channel, data = reply .. terminator } }, chan_sent, "nvim_chan_send calls")
  eq({}, ui_sent, "nvim_ui_send calls")
end

local function forwards(sequence)
  setup()
  local buf = term_buf()
  term_request(buf, sequence, "\7")
  eq({ sequence .. "\7" }, ui_sent, "nvim_ui_send calls")
  eq({}, chan_sent, "nvim_chan_send calls")
end

local function ignores(sequence)
  setup()
  local buf = term_buf()
  term_request(buf, sequence, "\7")
  eq({}, ui_sent, "nvim_ui_send calls")
  eq({}, chan_sent, "nvim_chan_send calls")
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

local function yank_sends_nothing(cmd)
  setup()
  scratch { "hello world", "second" }
  vim.cmd(cmd)
  eq({}, ui_sent, "nvim_ui_send calls after " .. cmd)
end

local cases = {}

function cases.term_7501_query_bel()
  answers_7501_query "\7"
end

function cases.term_7501_query_st()
  answers_7501_query "\27\\"
end

function cases.term_7501_state_forwarded()
  forwards "\27]7501;state=working"
end

function cases.term_777_notify_forwarded()
  forwards "\27]777;notify;t;b"
end

function cases.term_osc52_write_forwarded()
  forwards "\27]52;c;aGk="
end

function cases.term_osc52_read_ignored()
  ignores "\27]52;c;?"
end

function cases.term_osc7_ignored()
  ignores "\27]7;file://x/y"
end

function cases.yank_word()
  setup()
  scratch { "hello world" }
  vim.cmd "normal! yiw"
  eq({ "\27]52;c;" .. vim.base64.encode "hello" .. "\7" }, ui_sent, "nvim_ui_send calls")
end

function cases.yank_line()
  setup()
  scratch { "hello world" }
  vim.cmd "normal! yy"
  assert(#ui_sent == 1, "expected one nvim_ui_send call, got " .. fmt(ui_sent))
  eq("hello world\n", decode_osc52(ui_sent[1]), "decoded payload")
end

function cases.yank_named_register_ignored()
  yank_sends_nothing 'normal! "ayy'
end

function cases.delete_ignored()
  yank_sends_nothing "normal! dd"
end

function cases.setup_twice_one_handler()
  setup()
  require("configs.rex").setup()
  eq(1, #vim.api.nvim_get_autocmds { group = "sei_rex", event = "TermRequest" }, "TermRequest handlers")
  eq(1, #vim.api.nvim_get_autocmds { group = "sei_rex", event = "TextYankPost" }, "TextYankPost handlers")
end

-- No stubs on the event path: a real terminal printing OSC 52 must raise TermRequest. Neovim's `:h terminal-osc52`
-- says it does not; if an upgrade makes that true, our forwarding silently stops, and this case fails.
function cases.osc52_fires_term_request()
  local seen = {}
  vim.api.nvim_create_autocmd("TermRequest", {
    callback = function(ev)
      table.insert(seen, ev.data.sequence)
    end,
  })
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_set_current_buf(buf)
  vim.fn.jobstart({ "sh", "-c", [[printf '\033]52;c;aGk=\007'; sleep 1]] }, { term = true })
  local ok = vim.wait(5000, function()
    for _, seq in ipairs(seen) do
      if seq:sub(1, #"\27]52;c;") == "\27]52;c;" then
        return true
      end
    end
    return false
  end, 20)
  assert(ok, "no TermRequest with an OSC 52 sequence; saw " .. fmt(seen))
end

local name = arg[1]
local case = name and cases[name]
if not case then
  error(("unknown case %s; known: %s"):format(fmt(name), table.concat(vim.tbl_keys(cases), ", ")))
end
case()
