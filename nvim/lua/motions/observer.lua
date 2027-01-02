-- The only code that runs inside your own Neovim. It is sent over your editor's socket by the coach.
--
-- What it reports: the names of normal-mode command keys from the fixed list below, when they were
-- pressed, and whether an operator such as d was waiting for them. What it never reports: text you
-- type, searches, file names, or the character given to f, t, r, a mark, a register or a macro.
-- It must stay self-contained: the coach sends this file's source, not the module.
local channel, strict, meanings = ...
local NAME = "vex_motions_coach"
local ns = vim.api.nvim_create_namespace(NAME)

local ALLOWED = {}
for k in ("h j k l w b e W B E 0 ^ $ i a I A o O x d c y D C p . ; , n N G { } % * f F t T g 1 2 3 4 5 6 7 8 9 <Up> <Down> <Left> <Right> <C-D> <C-U> <Esc> <Del> - + \""):gmatch("%S+") do
  ALLOWED[k] = true
end
-- The key after these is an argument: it is dropped, whatever it is.
local TAKES_CHAR = {}
for k in ("f F t T r m ' ` \" q @ z Z [ ] g <C-W>"):gmatch("%S+") do TAKES_CHAR[k] = true end
-- After an operator, these only cancel it.
local CANCELS = {}
for k in ("r m \" q @ Z <C-W>"):gmatch("%S+") do CANCELS[k] = true end
local OPERATOR = { d = true, c = true, y = true, [">"] = true, ["<lt>"] = true }
-- Keypad keys do what the keys they stand for do.
local KEYPAD = { kPlus = "+", kMinus = "-", kMultiply = "*", kDivide = "/", kPoint = ".", kComma = ",", kEqual = "=", kEnter = "<CR>", kDel = "<Del>",
  kUp = "<Up>", kDown = "<Down>", kLeft = "<Left>", kRight = "<Right>", kHome = "<Home>", kEnd = "<End>", kPageUp = "<PageUp>", kPageDown = "<PageDown>" }
local SLOW = { h = true, j = true, k = true, l = true, ["<Up>"] = true, ["<Down>"] = true, ["<Left>"] = true, ["<Right>"] = true }

-- What skip becomes once this key was dropped as an argument: false when that was all, or COMMAND when the key
-- isn't an argument after all. The game's parser, credit.lua, has the same rules, and a test compares them.
local COMMAND = {}
local CHARS = { ["<lt>"] = true, ["<Space>"] = true, ["<Bar>"] = true, ["<Bslash>"] = true, ["<CR>"] = true, ["<NL>"] = true, ["<Tab>"] = true }
-- After Ctrl-K, a key that isn't a character, such as an arrow, ends the command.
local function special(key) return key:find("^<..+>$") ~= nil and not key:find("^<C%-.>$") and not CHARS[key] end
local CODES = { x = { 2, "%x" }, X = { 2, "%x" }, o = { 3, "[0-7]" }, O = { 3, "[0-7]" }, u = { 4, "%x" }, U = { 8, "%x" } }
local function after(was, key)
  if key == "<Esc>" or key == "<C-C>" then return false end
  if type(was) == "table" then -- the code of a character
    if not key:find("^" .. was[2] .. "$") then return COMMAND end
    return was[1] > 1 and { was[1] - 1, was[2] }
  end
  if was == "g" and key:find("^[`'r]$") then return key == "r" and "r" or true end
  if was == "<C-W>" and key:find("^[1-9]$") or was == "<C-W>1" and (key:find("^%d$") or key == "<Del>") then return "<C-W>1" end
  if (was == "<C-W>" or was == "<C-W>1") and key == "g" then return true end
  if (was == "z" or was == "z1") and key:find("^%d$") or was == "z1" and key == "<Del>" then return "z1" end
  if was == "z" and key == "u" then return true end
  if type(was) == "string" and was:find("^[rfFtT]$") and key == "<C-K>" then return "digraph" end
  if was == "digraph" then return not special(key) end
  if was == "r" and (key == "<C-V>" or key == "<C-Q>") then return "literal" end
  if was == "literal" then return CODES[key] or key:find("^%d$") and { 2, "%d" } or false end
  return false
end

local skip, run_key, run, last = false, nil, 0, 0
local pending -- a command to report once its argument is typed, as Esc can still cancel it
local function report(ev) vim.rpcnotify(channel, "nvim_exec_lua", "MotionsEvent(...)", { ev }) end

-- A key you mapped, or one in a plugin's window, may read a character too, which must not be reported. If it
-- doesn't, Neovim is ready for a command again.
local function release()
  if not skip then return end
  vim.api.nvim_create_autocmd("SafeState", { once = true, callback = function() if not pending then skip = false end end })
end

local function detach() vim.on_key(nil, ns) end

local function watch(typed)
  if not typed or typed == "" then return end
  if vim.fn.reg_recording() ~= "" or vim.fn.reg_executing() ~= "" then return end
  local mode = vim.api.nvim_get_mode().mode
  if mode ~= "n" and mode:sub(1, 2) ~= "no" and not (skip and mode:sub(1, 1) == "R") then skip, run_key, pending = false, nil, nil; return end
  local key = vim.fn.keytrans(typed)
  local kind = mode == "n" and "n" or "o"
  local keypad, plain = key:match("^<(k%w+)>$"), false
  if keypad and (skip or not meanings[kind][key] and vim.fn.maparg(key, kind) == "") then -- not one you mapped
    key, plain = KEYPAD[keypad] or keypad:match("^k(%d)$") or key, true -- nor is your mapping of what it stands for used
  end
  if skip then
    local more = after(skip, key)
    skip = more ~= COMMAND and more
    if not skip and pending then
      if key == "<Esc>" or key == "<C-C>" then pending.key = "<Esc>" end
      report(pending)
      pending = nil
    end
    if more ~= COMMAND then return end
  end
  -- A simple remap counts as the built-in key it stands for.
  local typed_key, meaning = key, not plain and meanings[kind][key] or nil
  key = meaning or key
  -- After an operator, i and a pick a text object, and its name is an argument too.
  -- Your mapping may stand for several keys: then what counts is whether the last one still needs a character.
  skip = false
  local op = mode ~= "n"
  while key ~= "" do
    local t = key:match("^<[^<>]+>") or vim.fn.strcharpart(key, 0, 1)
    key = key:sub(#t + 1)
    if skip then skip, op = false, false
    else
      skip = TAKES_CHAR[t] and not (op and (CANCELS[t] or t == "z")) and t or op and (t == "z" or t == "i" or t == "a")
      op = OPERATOR[t] and not op or op and t:find("^[1-9]$") ~= nil
    end
  end
  key = meaning or typed_key
  if vim.bo.buftype ~= "" then return release() end -- file trees, terminals, pickers
  local map = plain and {} or vim.fn.maparg(typed_key, kind, false, true)
  if map.lhs and (map.buffer == 1 or not meaning) then -- it does something else
    run_key = nil
    return release()
  end

  if mode ~= "n" and (key == "v" or key == "V" or key == "<C-V>" or key == "<C-Q>") then return end -- dvj is still d + j
  local now = vim.uv.hrtime() / 1e6
  run = (key == run_key and now - last < 1000) and run + 1 or 1
  run_key, last = key, now
  local ev = { key = ALLOWED[key] and key or key == "<C-C>" and "<Esc>" or "other", at = now, op = mode ~= "n" }
  if skip then pending = ev else report(ev) end
  if strict and mode == "n" and SLOW[key] and run > 3 then return true end
end

local dropping = false
vim.on_key(function(_, typed)
  if not typed or typed == "" then return dropping and "" or nil end -- the rest of a blocked mapping
  dropping = false
  local ok, block = pcall(watch, typed)
  if not ok then detach(); return end -- coach gone, or anything unexpected: get out of the way
  if block then dropping = true; return "" end
end, ns)

-- Before Neovim 0.13 there is no ChanClose. There, the next watched key fails to send, which detaches
-- above and lets that key through.
if vim.fn.exists("##ChanClose") == 1 then
  vim.api.nvim_create_autocmd("ChanClose", { pattern = "*", callback = function()
    if vim.v.event.info and vim.v.event.info.id == channel then detach(); return true end
  end })
end
return vim.fn.getpid()
