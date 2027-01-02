-- Did you use the keys a skill teaches, or reach the goal another way? Pure: feed it what was typed.
-- events = { { key = what was typed, in <Key> notation, mode = the mode it was typed in,
--   plain = true if none of your mappings apply to it, as for a keypad key,
--   stopped = true if the game ended a recording after it } }
local keymaps = require("motions.keymaps")
local M = {}

local function set(keys)
  local out = {}
  for k in keys:gmatch("%S+") do out[k] = true end
  return out
end
local OPERATOR = set("d c y > <lt> = !")
local MOTION = set("h j k l w b e W B E ge gE 0 ^ $ g_ _ + - f F t T ; , gg G { } ( ) % / ? n N * # H M L <Bar> "
  .. "<Space> <CR> <NL> <BS> <C-H> <C-J> <C-N> <C-P> <Up> <Down> <Left> <Right> <Home> <End> <S-Left> <S-Right> <C-Left> <C-Right> <C-Home> <C-End> "
  .. "gj gk g<Down> g<Up> g0 g^ g$ gm gM go gn gN ' ` g' g` [ ]") -- by the names keytrans() gives them
local LONG_OPERATOR = set("gc gq gw gu gU g~ g? g@ zf zy" .. (vim.fn.has("nvim-0.13") == 1 and " zq" or ""))
-- These don't go with an operator: Neovim drops both, and what comes next is a new command.
local CANCELS = set("r m q Z @ \" <C-W>")
local ENTER = set("<CR> <NL> <C-J> <kEnter>")
local LITERAL = set("r gr f F t T")
local CHARS = { ["<lt>"] = true, ["<Space>"] = true, ["<Bar>"] = true, ["<Bslash>"] = true, ["<CR>"] = true, ["<NL>"] = true, ["<Tab>"] = true }
-- After Ctrl-K, a key that isn't a character, such as an arrow, ends the command.
local function special(key) return key:find("^<..+>$") ~= nil and not key:find("^<C%-.>$") and not CHARS[key] end
-- After Ctrl-V, a character's code: how many digits may follow, and which.
local CODES = { x = { 2, "%x" }, X = { 2, "%x" }, o = { 3, "[0-7]" }, O = { 3, "[0-7]" }, u = { 4, "%x" }, U = { 8, "%x" } }
-- The next key belongs to these, whatever it is.
local TAKES_CHAR = set("f F t T r g z Z m ' ` q @ [ ] <C-W>")

-- Splits what was typed into normal and visual mode commands: { key, count, op, arg, visual, from }.
-- `visual` is the visual mode it was typed in: v, V or \22.
-- A doubled operator, such as dd, has the key "line". `from` is the event it started with.
-- Also returns the unfinished command at the end, if any, and whether it takes the next
-- normal mode key, whatever it is. A search doesn't: by then, it was left.
function M.commands(events, maps)
  local out, cmd, waiting, recording = {}, {}, nil, false
  local function finish() out[#out + 1] = cmd; cmd = {} end
  -- 3d2w is six words. What's typed next is a new number, and Delete can only take back that one.
  local function counted() cmd.before, cmd.digits = cmd.count, nil end
  local function count(digits)
    cmd.digits = digits
    local n = tonumber(digits)
    cmd.count = n and n * (cmd.before or 1) or cmd.before
  end
  local function feed(t, visual, i)
    if cmd.code and not t:match("^" .. cmd.code[2] .. "$") then waiting = nil; finish() end -- a shorter code: this is a new command
    cmd.from = cmd.from or i
    if waiting and (t == "<Esc>" or t == "<C-C>") then
      waiting, cmd = nil, {}
    elseif waiting == "register" then
      waiting = nil
    elseif waiting == "char" and (cmd.key == "<C-W>" and cmd.window ~= false and (t:match("^[1-9g]$") or (t == "0" or t == "<Del>") and cmd.window) or cmd.key == "z" and not cmd.op and not cmd.word and (t:match("^%d$") or t == "<Del>" and cmd.window)) then
      cmd.window = t ~= "g" -- <C-W>2k, <C-W>gf and z12<CR> go on
    elseif waiting == "char" and cmd.key == "g" and t:match("^[`'r]$") then
      cmd.key = "g" .. t -- these take a character of their own
    elseif waiting == "char" and cmd.key == "z" and not cmd.op and t == "u" and not cmd.word and not cmd.window then
      cmd.word = true -- zug, zuw
    elseif waiting == "char" and LITERAL[cmd.key] and t == "<C-K>" and not cmd.arg then
      cmd.arg, cmd.digraph = t, 2 -- two more characters
    elseif waiting == "char" and (cmd.digraph or 0) > 1 and not special(t) then
      cmd.digraph = 1
    elseif waiting == "char" and (cmd.key == "r" or cmd.key == "gr") and (t == "<C-V>" or t == "<C-Q>") and not cmd.arg then
      cmd.arg, cmd.literal = t, true -- a character as it is, or its code
    elseif waiting == "char" and cmd.literal and (CODES[t] or t:match("^%d$")) then
      cmd.literal, cmd.code = nil, CODES[t] and { CODES[t][1], CODES[t][2] } or { 2, "%d" }
    elseif cmd.code and cmd.code[1] > 1 then
      cmd.code[1] = cmd.code[1] - 1
    elseif waiting then
      waiting = nil
      local g = (cmd.key == "g" or cmd.key == "z" and not cmd.window and not cmd.word) and cmd.key .. t
      if LONG_OPERATOR[g] and not visual and not cmd.op then -- gu waits for a motion, as d does
        cmd.op, cmd.key = g, nil
        counted()
        return
      end
      if cmd.key == "g" then cmd.key = g == cmd.op and "line" or g else cmd.arg = t end
      if cmd.key == "q" then recording = t:match('^[%w"]$') ~= nil end -- q: opens the command-line window, and q! does nothing
      finish()
    elseif t == "<Esc>" or t == "<C-C>" then
      cmd = {}
    elseif t == "<Del>" and cmd.digits and cmd.digits ~= "" then -- takes back the last digit
      count(cmd.digits:sub(1, -2))
    elseif t:match("^[1-9]$") or (t == "0" and cmd.digits and cmd.digits ~= "") then
      count((cmd.digits or "") .. t)
    elseif cmd.op and CANCELS[t] and cmd.op ~= "g" .. t then
      cmd = {}
    elseif cmd.op and (t == "v" or t == "V" or t == "<C-V>" or t == "<C-Q>") then
      return -- dvj: makes the motion characterwise, and so on
    elseif t == '"' then
      waiting = "register"
      counted()
    elseif OPERATOR[t] and not visual and not cmd.op then
      cmd.op = t
      counted()
    else
      cmd.key, cmd.visual = t, visual
      if t == cmd.op or cmd.op and cmd.op:sub(1, 1) == "g" and t == cmd.op:sub(2) then cmd.key = "line"; finish() -- dd, guu
      elseif t == "q" and recording then recording = false; finish() -- the one that ends it takes no register
      elseif t == "/" or t == "?" then waiting = "search"
      elseif TAKES_CHAR[t] or ((cmd.op or visual) and (t == "i" or t == "a")) then waiting = "char"
      else finish() end
    end
  end
  for i, ev in ipairs(events) do
    local mode = ev.mode:sub(1, 1)
    if mode == "c" then
      -- The text of a search isn't commands. It only counts once Enter runs it.
      if waiting == "search" and (ENTER[ev.key] or ev.key == "<Esc>" or ev.key == "<C-C>") then
        waiting = nil
        if ENTER[ev.key] then finish() else cmd = {} end
      end
    elseif mode == "R" and waiting == "char" and (cmd.key == "r" or cmd.key == "gr") then
      feed(ev.key, cmd.visual, i) -- what r puts there is typed in replace mode
    elseif mode == "n" or mode == "v" or mode == "V" or mode == "\22" then
      if waiting == "search" then waiting, cmd = nil, {} end -- left some other way, such as Backspace
      local visual = mode ~= "n" and mode or nil
      if cmd.code and not ev.key:match("^" .. cmd.code[2] .. "$") then waiting = nil; finish() end -- before looking up a mapping
      local meaning = maps and not waiting and not ev.plain and keymaps.meaning(maps, visual and "x" or cmd.op and "o" or "n", ev.key)
      for _, t in ipairs(keymaps.tokens(meaning or ev.key)) do feed(t, visual, i) end
    end
    if ev.stopped then recording = false end
  end
  return out, cmd.from and cmd or nil, waiting ~= nil and waiting ~= "search"
end

-- The event that the last command started with: its count, its register, or the v of its selection.
-- Also returns where it starts without the selection.
function M.last_start(events, maps)
  if #events == 0 or events[#events].mode:find("^[iR]") then return #events, #events end -- a key pressed while typing text
  local cmds, unfinished = M.commands(events, maps)
  cmds[#cmds + 1] = unfinished
  local n = #cmds
  local own = n > 0 and cmds[n].from or #events
  while n > 1 and cmds[n].visual do n = n - 1 end
  local from = n > 0 and cmds[n].from or #events
  -- Ctrl-O from insert mode is only there for the command after it.
  if from > 1 and events[from - 1].mode:find("^[iR]") and events[from - 1].key == "<C-O>" then from = from - 1 end
  return from, cmds[n] ~= cmds[#cmds] and own or from
end

-- Rules for one command each.
local function move(keys) -- a plain motion, not the end of an operator
  keys = set(keys)
  return function(c) return not c.op and keys[c.key] end
end
local function edit(keys) -- the same, but these keys mean something else in visual mode
  local is = move(keys)
  return function(c) return not c.visual and is(c) end
end
local function operate(ops, keys)
  ops = set(ops)
  return function(c) return ops[c.op] and keys[c.key] end
end
local function object(ops, keys, args)
  ops, keys, args = set(ops), set(keys), set(args)
  return function(c) return ops[c.op] and keys[c.key] and args[c.arg] end
end

local ACTS = set("d c y x s r ~ J > <lt> = ! u U p P I A D C S R X Y gu gU g~ g? gq gw gJ gc g@")
local function selected(mode) -- acting on a selection of this kind; only making one proves nothing
  return function(c) return c.visual == mode and ACTS[c.key] end
end

local repeats = set("h j k l w b e W B E ge gE f F t T ; , { } ( ) n N * # + - "
  .. "<Up> <Down> <Left> <Right> <Space> <BS> <CR> <NL> <C-H> <C-J> <C-N> <C-P> <S-Left> <S-Right> <C-Left> <C-Right> gj gk g<Up> g<Down>") -- G and % take a number, but don't repeat

M.RULES = {
  hjkl = move("h j k l"),
  words = move("w b e W B E"),
  line_ends = move("0 ^ $"),
  delete = operate("d", MOTION),
  insert_ends = edit("I A"),
  inner_word = object("c d", "i", "w W"),
  find = move("f F t T"),
  lines = operate("d c y", set("line")),
  count = function(c) return (c.count or 0) > 1 and repeats[c.key] end,
  file_ends = move("gg G"),
  inner_pair = object("c d", "i", "( ) b { } B [ ] <lt> < >"),
  open_line = edit("o O"),
  to_end = edit("D C"),
  inner_quote = object("c d", "i", "\" ' `"),
  search = move("/ ? n N"),
  change = operate("c", MOTION),
  find_repeat = move("; ,"),
  around_word = object("d", "a", "w W"),
  paragraph = move("{ }"),
  star = move("*"),
  yank = function(c) return c.op == "y" and (MOTION[c.key] or c.key == "i" or c.key == "a") end,
  percent = function(c) return not c.op and c.key == "%" and not c.count end, -- 50% goes halfway down the file
  half_page = move("<C-D> <C-U>"),
  find_operator = operate("d c y", set("f F t T")),
  dot = edit("."),
  line_above = move("- +"),
  visual_char = selected("v"),
  visual_line = selected("V"),
  visual_block = selected("\22"),
  undo = edit("u"),
  redo = move("<C-R>"),
  replace = edit("r"),
  join = edit("J"),
  case = edit("~"),
  indent = operate("> <lt>", set("line")),
  indent_motion = function(c) return (c.op == ">" or c.op == "<lt>") and (MOTION[c.key] or c.key == "i" or c.key == "a") end,
  paragraph_object = object("d c y > <lt>", "i a", "p"),
  tag_object = object("d c", "i a", "t"),
  bracket_object = object("d c", "i a", "[ ]"),
  marks = function(c) return c.key == "`" or c.key == "'" or c.key == "g`" or c.key == "g'" end,
  macro = function(c) return c.key == "@" end,
}

-- maps: your own mappings, if they're in use.
function M.used(skill, events, maps)
  for _, c in ipairs(M.commands(events, maps)) do
    if M.RULES[skill](c) then return true end
  end
  return false
end

return M
