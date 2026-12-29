-- Did you use the keys a skill teaches, or reach the goal another way? Pure: feed it what was typed.
-- events = { { key = what was typed, in <Key> notation, mode = the mode it was typed in } }
local keymaps = require("motions.keymaps")
local M = {}

local function set(keys)
  local out = {}
  for k in keys:gmatch("%S+") do out[k] = true end
  return out
end
local OPERATOR = set("d c y > <lt>")
local MOTION = set("h j k l w b e W B E ge gE 0 ^ $ g_ _ + - f F t T ; , gg G { } ( ) % / ? n N * # H M L |")
-- The next key belongs to these, whatever it is.
local TAKES_CHAR = set("f F t T r g z Z m ' ` q @ [ ] <C-W>")

-- Splits what was typed into normal and visual mode commands: { key, count, op, arg, visual }.
-- `visual` is the visual mode it was typed in: v, V or \22.
-- A doubled operator, such as dd, has the key "line".
function M.commands(events, maps)
  local out, cmd, waiting, recording = {}, {}, nil, false
  local function finish() out[#out + 1] = cmd; cmd = {} end
  local function feed(t, visual)
    if waiting == "register" then
      waiting = nil
    elseif waiting then
      waiting = nil
      if cmd.key == "g" then cmd.key = "g" .. t else cmd.arg = t end
      if cmd.key == "q" then recording = true end
      finish()
    elseif t == "<Esc>" or t == "<C-C>" then
      cmd = {}
    elseif t:match("^[1-9]$") or (t == "0" and cmd.digits) then
      cmd.digits = (cmd.digits or "") .. t
      cmd.count = tonumber(cmd.digits)
    elseif t == '"' then
      waiting = "register"
    elseif OPERATOR[t] and not visual and not cmd.op then
      cmd.op, cmd.digits = t, nil
    else
      cmd.key, cmd.visual = t == cmd.op and "line" or t, visual
      if t == "q" and recording then recording = false; finish() -- the one that ends it takes no register
      elseif t == "/" or t == "?" then waiting = "search"
      elseif TAKES_CHAR[t] or ((cmd.op or visual) and (t == "i" or t == "a")) then waiting = "char"
      else finish() end
    end
  end
  for _, ev in ipairs(events) do
    local mode = ev.mode:sub(1, 1)
    if mode == "c" then
      -- The text of a search isn't commands. It only counts once Enter runs it.
      if waiting == "search" and (ev.key == "<CR>" or ev.key == "<Esc>" or ev.key == "<C-C>") then
        waiting = nil
        if ev.key == "<CR>" then finish() else cmd = {} end
      end
    elseif mode == "R" and waiting == "char" and cmd.key == "r" then
      feed(ev.key, cmd.visual) -- what r puts there is typed in replace mode
    elseif mode == "n" or mode == "v" or mode == "V" or mode == "\22" then
      if waiting == "search" then waiting, cmd = nil, {} end -- left some other way, such as Backspace
      local visual = mode ~= "n" and mode or nil
      local meaning = maps and not waiting and keymaps.meaning(maps, visual and "x" or cmd.op and "o" or "n", ev.key)
      for _, t in ipairs(keymaps.tokens(meaning or ev.key)) do feed(t, visual) end
    end
  end
  return out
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

local ACTS = set("d c y x s r ~ J > <lt> u U p I A D C S R X Y")
local function selected(mode) -- acting on a selection of this kind; only making one proves nothing
  return function(c) return c.visual == mode and ACTS[c.key] end
end

local repeats = set("h j k l w b e W B E ge gE f F t T ; , { } ( ) n N * # + -") -- G and % take a number, but don't repeat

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
  marks = function(c) return c.key == "`" or c.key == "'" end,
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
