-- Spots slow habits in a stream of command keys. Pure: feed it { key, at (ms), op }, where op says
-- whether the editor had an operator waiting. Arguments, such as the character after f, never arrive.
-- init.lua also loads this file inside Rex, to check rule names, so it can't use vim or require.
local M = {}
M.PAUSE = 1000 -- a gap this long ends a run

local OPERATOR = { d = true, c = true, y = true }
local ids = {}

-- The same command over and over: command -> { id, times, suggest, skill }
local REPEATS = {}
local function rule(id, commands, times, suggest, skill)
  ids[id] = true
  for c in commands:gmatch("%S+") do REPEATS[c] = { id = id, times = times, suggest = suggest, skill = skill } end
end
local ARROW = { ["<Up>"] = "k", ["<Down>"] = "j", ["<Left>"] = "h", ["<Right>"] = "l" }
local function vertical(key, n)
  key = ARROW[key] or key
  if n >= 15 then return key == "j" and "Ctrl-d" or "Ctrl-u", "half a page at a time", "half_page" end
  return n .. key, "a number repeats the motion", "count"
end
rule("jk_run", "j k <Up> <Down>", 5, vertical)
rule("l_run", "l <Right>", 5, function() return "w  or  f + character", "jump by word, or straight to a character" end, "find")
rule("h_run", "h <Left>", 5, function() return "b  or  F + character", "jump back by word, or to a character" end, "words")
rule("w_run", "w W e", 5, function() return "f + character", "find goes straight there" end, "find")
rule("b_run", "b B", 5, function() return "F + character", "find backward goes straight there" end, "find")
rule("x_run", "x", 4, function() return "dw  or  dt + character", "delete, then say how far" end, "delete")
rule("dd_run", "dd", 3, function(_, n) return n .. "dd or dd then .", "a number, or a dot, repeats it" end, "dot")

-- One or two commands with a shorter equivalent, by the commands typed.
local SEQUENCES = {}
local function shorter(id, commands, did, try, why, skill)
  ids[id] = true
  SEQUENCES[commands] = { id = id, did = did, try = try, why = why, skill = skill }
end
shorter("zero_i", "0 i", "0i", "I", "insert at the start of the line", "insert_ends")
shorter("caret_i", "^ i", "^i", "I", "insert at the start of the line", "insert_ends")
shorter("dollar_a", "$ a", "$a", "A", "append at the end of the line", "insert_ends")
shorter("d_dollar", "d$", "d$", "D", "delete to the end of the line", "to_end")
shorter("c_dollar", "c$", "c$", "C", "change to the end of the line", "to_end")
shorter("dw_i", "dw i", "dwi", "cw", "change does both at once", "change")
shorter("D_a", "D a", "Da", "C", "change to the end of the line", "to_end")
shorter("D_a", "D A", "DA", "C", "change to the end of the line", "to_end")
shorter("dt_i", "dt i", "dt + character then i", "ct + character", "change does both at once", "find_operator")
shorter("dt_i", "df i", "df + character then i", "cf + character", "change does both at once", "find_operator")
shorter("k_caret", "k ^", "k^", "-", "straight to the first letter of the line above", "line_above")
shorter("j_caret", "j ^", "j^", "+", "straight to the first letter of the line below", "line_above")

M.IDS = {}
for id in pairs(ids) do M.IDS[#M.IDS + 1] = id end
table.sort(M.IDS)

-- The numbers before and after an operator multiply, as in credit.lua.
local function count(cmd, digits)
  cmd.digits = digits
  local n = tonumber(digits)
  cmd.count = n and n * (cmd.before or 1) or cmd.before
end

local H = {}
H.__index = H
-- off: ids of rules to leave out, as id -> true
function M.new(off) return setmetatable({ off = off or {}, cmd = {}, n = 0 }, H) end

-- Adds a key to the command being typed. Returns { key, count, op } once it's complete. As in credit.lua,
-- a doubled operator such as dd has the key "line".
function H:command(ev)
  local key, cmd = ev.key, self.cmd
  if cmd.op and ev.op == false then cmd = {}; self.cmd = cmd end -- cancelled by a key that isn't reported
  if key == "<Esc>" then self.cmd, self.last = {}, nil; return nil end
  if key == "<Del>" and cmd.digits and cmd.digits ~= "" then -- takes back the last digit
    count(cmd, cmd.digits:sub(1, -2))
    return nil
  end
  if key:match("^[1-9]$") or (key == "0" and cmd.digits and cmd.digits ~= "") then
    count(cmd, (cmd.digits or "") .. key)
    return nil
  end
  if OPERATOR[key] and not cmd.op and not ev.op then cmd.op, cmd.before, cmd.digits = key, cmd.count, nil; return nil end
  if key == '"' then self.last, cmd.before, cmd.digits = nil, cmd.count, nil; return nil end -- a register for the command that follows
  self.cmd = {}
  -- The rest of an operator that isn't reported by name, such as > or gu, which was counted already.
  if ev.op and not cmd.op then self.last = nil; return nil end
  return { key = key == cmd.op and "line" or key, count = cmd.count, op = cmd.op }
end

-- Returns a finding { rule, did, try, why, skill, first } or nil, and the command this key completed, if
-- any. A growing run keeps returning a better finding, but only its first one has `first`.
function H:feed(ev)
  if self.at and ev.at - self.at > M.PAUSE then self.last, self.n = nil, 0 end
  self.at = ev.at
  local cmd = self:command(ev)
  if not cmd then return nil end

  -- What was typed, unless nothing can match it.
  local name
  if not cmd.count and cmd.key ~= "other" then name = (cmd.op or "") .. (cmd.key == "line" and cmd.op or cmd.key) end
  local last, last_n = self.last, self.n
  self.n = name and name == last and last_n + 1 or 1
  self.last = name
  if not name then return nil, cmd end

  local r = REPEATS[name]
  if r and self.n >= r.times and not self.off[r.id] then
    local try, why, skill = r.suggest(name, self.n)
    return { rule = r.id, did = name:gsub("[<>]", "") .. " ×" .. self.n, try = try, why = why, skill = skill or r.skill,
      first = self.n == r.times }, cmd
  end
  -- After a run of j or k, the run is the habit, not its last step.
  local s = SEQUENCES[name] or (last and not (last_n > 1 and (last == "j" or last == "k")) and SEQUENCES[last .. " " .. name])
  if s and not self.off[s.id] then
    return { rule = s.id, did = s.did, try = s.try, why = s.why, skill = s.skill, first = true }, cmd
  end
  return nil, cmd
end

return M
