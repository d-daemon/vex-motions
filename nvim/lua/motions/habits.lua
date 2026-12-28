-- Spots slow habits in a stream of command keys. Pure: feed it { key, at (ms) }.
local M = {}
M.PAUSE = 1000 -- a gap this long ends a run

local REPEATS = {} -- key -> { times, suggestion, skill }
local function rule(keys, times, suggest, skill)
  for k in keys:gmatch("%S+") do REPEATS[k] = { times = times, suggest = suggest, skill = skill } end
end
local ARROW = { ["<Up>"] = "k", ["<Down>"] = "j", ["<Left>"] = "h", ["<Right>"] = "l" }
local function vertical(key, n)
  key = ARROW[key] or key
  if n >= 15 then return key == "j" and "Ctrl-d" or "Ctrl-u", "half a page at a time", "half_page" end
  return n .. key, "a number repeats the motion", "count"
end
rule("j k <Up> <Down>", 5, vertical)
rule("l <Right>", 5, function() return "w  or  f + character", "jump by word, or straight to a character" end, "find")
rule("h <Left>", 5, function() return "b  or  F + character", "jump back by word, or to a character" end, "words")
rule("w W e", 5, function() return "f + character", "find goes straight there" end, "find")
rule("b B", 5, function() return "F + character", "find backwards goes straight there" end, "find")
rule("x", 4, function() return "dw  or  dt + character", "delete, then say how far" end, "delete")

-- Short sequences with a shorter equivalent.
local SEQUENCES = {
  { "0 i", "I", "insert at the start of the line", "insert_ends" },
  { "^ i", "I", "insert at the start of the line", "insert_ends" },
  { "$ a", "A", "append at the end of the line", "insert_ends" },
  { "d $", "D", "delete to the end of the line", "to_end" },
  { "c $", "C", "change to the end of the line", "to_end" },
  { "d w i", "cw", "change does both at once", "change" },
}

local H = {}
H.__index = H
function M.new() return setmetatable({ recent = {}, n = 0 }, H) end

-- Returns a finding { did, try, why, skill } or nil. A growing run keeps returning a better one.
function H:feed(ev)
  if self.at and ev.at - self.at > M.PAUSE then self.recent, self.n = {}, 0 end
  self.n = (self.recent[#self.recent] == ev.key) and self.n + 1 or 1
  self.at = ev.at
  self.recent[#self.recent + 1] = ev.key
  if #self.recent > 4 then table.remove(self.recent, 1) end

  local r = REPEATS[ev.key]
  if r and self.n >= r.times then
    local try, why, skill = r.suggest(ev.key, self.n)
    return { did = ev.key:gsub("[<>]", "") .. " ×" .. self.n, try = try, why = why, skill = skill or r.skill }
  end
  local tail = table.concat(self.recent, " ")
  for _, s in ipairs(SEQUENCES) do
    if (" " .. tail):sub(-#s[1] - 1) == " " .. s[1] then
      return { did = s[1]:gsub(" ", ""), try = s[2], why = s[3], skill = s[4] }
    end
  end
end

return M
