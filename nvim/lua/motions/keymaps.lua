-- Your own keys. Copies the simple mappings (one key standing for built-in keys, such as H for ^)
-- out of a Neovim that is already running, and rewrites the game's answers in them.
-- maps = { n = { [lhs] = rhs }, o = {...}, x = {...}, i = {...} }, all in <Key> notation.
local M = {}

-- Neovim does the same for a keypad key as for the key it stands for, but reports it by its own name.
local KEYPAD = { kPlus = "+", kMinus = "-", kMultiply = "*", kDivide = "/", kPoint = ".", kComma = ",", kEqual = "=", kEnter = "<CR>", kDel = "<Del>",
  kUp = "<Up>", kDown = "<Down>", kLeft = "<Left>", kRight = "<Right>", kHome = "<Home>", kEnd = "<End>", kPageUp = "<PageUp>", kPageDown = "<PageDown>" }
function M.plain(key)
  local name = key:match("^<(k%w+)>$")
  return name and (KEYPAD[name] or name:match("^k(%d)$")) or key
end

-- Runs inside your editor, so mappings that aren't plain built-in commands never leave it.
-- In insert mode only ways to press Esc are read: other insert mappings can hold private text.
M.QUERY = [[
  local ok = {}
  for k in ("h j k l w b e W B E 0 ^ $ f F t T ; , g _ G { } / n N * # % d c y p P D C Y i a I A o O x . <C-D> <C-U> - + v V <C-V> u <C-R> r J ~ > <lt> m ' ` q @ 1 2 3 4 5 6 7 8 9"):gmatch("%S+") do ok[k] = true end
  local function tokens(s)
    local out = {}
    while s ~= "" do
      local t = s:match("^<[^<>]+>") or vim.fn.strcharpart(s, 0, 1)
      out[#out + 1] = t; s = s:sub(#t + 1)
    end
    return out
  end
  local maps = {}
  for _, mode in ipairs({ "n", "o", "x", "i" }) do
    local found = vim.empty_dict()
    for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
      if m.rhs and m.rhs ~= "" and m.expr == 0 and #m.rhs < 20 then
        local lhs = vim.fn.keytrans(m.lhsraw or m.lhs)
        local rhs = vim.fn.keytrans(vim.api.nvim_replace_termcodes(m.rhs, true, true, true))
        local simple = #tokens(lhs) <= 3 and not lhs:find("^<Tab>") and not lhs:find("^<BS>")
        if mode == "i" then simple = simple and rhs == "<Esc>"
        else
          local r = tokens(rhs)
          simple = simple and #r <= 3
          for _, t in ipairs(r) do
            -- A recursive mapping means whatever its keys mean, so only take it if those are untouched.
            if not ok[t] or (m.noremap == 0 and vim.fn.maparg(t, mode) ~= "") then simple = false end
          end
        end
        if simple and lhs ~= rhs then found[lhs] = rhs end
      end
    end
    maps[mode] = found
  end
  return maps
]]

function M.tokens(s)
  local out = {}
  while s ~= "" do
    local t = s:match("^<[^<>]+>") or vim.fn.strcharpart(s, 0, 1)
    out[#out + 1] = t
    s = s:sub(#t + 1)
  end
  return out
end

-- gj and gk are how people remap j and k for wrapped lines: the same key to the learner.
local SAME = { gj = "j", gk = "k" }
function M.meaning(maps, mode, key)
  local rhs = maps[mode] and maps[mode][key]
  return rhs and (SAME[rhs] or rhs)
end

function M.count(maps)
  local seen, n = {}, 0
  for _, mode in ipairs({ "n", "o", "i" }) do
    for lhs in pairs(maps and maps[mode] or {}) do
      if lhs ~= "Y" and not seen[lhs] then seen[lhs] = true; n = n + 1 end -- Y is a Neovim default
    end
  end
  return n
end

-- The key you'd press for a built-in one: your mapping if you made a one-key mapping, the built-in if
-- it still works, or nil if your mappings leave no way to press it.
local function press(maps, mode, token)
  local best
  for lhs in pairs(maps[mode] or {}) do
    if M.meaning(maps, mode, lhs) == token then
      local size = #M.tokens(lhs)
      if not best or size < best.size or (size == best.size and lhs < best.lhs) then best = { lhs = lhs, size = size } end
    end
  end
  local taken = maps[mode] and maps[mode][token] ~= nil
  if best and (taken or best.size == 1) then return best.lhs end
  if not taken then return token end
end

local function set(keys)
  local out = {}
  for k in keys:gmatch("%S+") do out[k] = true end
  return out
end
local OPERATOR = set("d c y > <lt>")
local ARGUMENT = set("f F t T r g m ' ` \" @") -- the next key belongs to these
local INSERT = set("i a I A o O C")
local VISUAL = set("v V <C-V>")
-- In visual mode: these act on the selection and end it, or act and start typing.
local ENDS, TYPES = set("d x y u U ~ J > <lt> p D Y <Esc>"), set("c s I A C")

-- Rewrites built-in keys as yours. Only commands change: text, searches, and the character after f
-- are typed as they are. Returns nil if some command can't be typed with these mappings.
function M.translate(keys, maps)
  -- mode: n, x (visual) or i. literal: what the next keys are, if not commands, and `after` the mode then.
  local out, mode, operator, literal, after, selecting, recording = {}, "n", nil, nil, nil, nil, false
  for _, t in ipairs(M.tokens(keys)) do
    if mode == "i" then
      if t == "<Esc>" then mode = "n" end
      out[#out + 1] = t
    elseif literal then
      if literal == "char" or t == "<CR>" then literal, operator, mode = nil, nil, after end
      out[#out + 1] = t
    else
      local name = t:find("^<C%-%a>$") and t:upper() or t
      local digit = t:match("^[1-9]$")
      local key = digit or press(maps, operator and "o" or mode, name)
      if not key then return nil end
      out[#out + 1] = key == name and t or key
      local done = operator == "c" and "i" or mode -- the mode once this command is complete
      if digit then -- a count: still waiting for the command
      elseif name == "/" then literal, after = "search", done
      elseif name == "q" and recording then recording = false
      elseif name == "q" then recording, literal, after = true, "char", mode
      elseif ARGUMENT[name] then literal, after = "char", name == "r" and "n" or done
      elseif (operator or mode == "x") and (name == "i" or name == "a") then literal, after = "char", done
      elseif operator then operator, mode = nil, done
      elseif mode == "x" then
        if ENDS[name] or name == selecting then mode = "n"
        elseif TYPES[name] then mode = "i"
        elseif VISUAL[name] then selecting = name end
      elseif OPERATOR[name] then operator = name
      elseif VISUAL[name] then mode, selecting = "x", name
      elseif INSERT[name] then mode = "i" end
    end
  end
  return table.concat(out)
end

-- Rewrites labels such as "d + motion" or "ci( di{", word by word.
function M.label(text, maps)
  if not maps then return text end
  return (text:gsub("%S+", function(word)
    if word:find("^%+") or word:find("^×") or word:find("^Ctrl") or word:find("^motion") or word == "or" or word == "then" or word == "character" then return word end
    return M.translate(word, maps) or word
  end))
end

-- Turn mappings on in this Neovim (or off, with nil). The previous set is removed first.
local active = {}
function M.apply(maps)
  for _, a in ipairs(active) do pcall(vim.keymap.del, a[1], a[2]) end
  active = {}
  for _, mode in ipairs({ "n", "o", "x", "i" }) do
    for lhs, rhs in pairs(maps and maps[mode] or {}) do
      if pcall(vim.keymap.set, mode, lhs, rhs, { remap = false }) then active[#active + 1] = { mode, lhs } end
    end
  end
end

return M
