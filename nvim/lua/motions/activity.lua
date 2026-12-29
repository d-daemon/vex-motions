-- Daily totals of what the coach saw, so slow habits can be compared with how much editing there was.
-- activity.json = { days = { [day] = { normal = { commands = n, slow = { [rule] = n }, good = { [skill] = n } },
--   strict = the same, for strict mode, which blocks slow repeats } } }
local credit, store = require("motions.credit"), require("motions.store")
local M = {}
M.KEEP = 180 -- days

-- Uses worth counting that can be told without their arguments, which the coach never sees.
M.GOOD = { "count", "insert_ends", "to_end", "find", "find_repeat", "find_operator", "dot", "paragraph", "percent",
  "star", "half_page", "line_above" }

local A = {}
A.__index = A
function M.new() return setmetatable({ now = {} }, A) end -- now: what isn't saved yet

local function add(t, key, n) t[key] = (t[key] or 0) + n end
local function part(t, key) t[key] = t[key] or {}; return t[key] end

-- finding and cmd: what habits' feed returned.
function A:note(strict, finding, cmd)
  if not cmd then return end
  local t = part(self.now, strict and "strict" or "normal")
  add(t, "commands", 1)
  if finding and finding.first then add(part(t, "slow"), finding.rule, 1) end
  for _, id in ipairs(M.GOOD) do
    if credit.RULES[id](cmd) then add(part(t, "good"), id, 1) end
  end
end

-- The days that make sense, in case the file was edited or damaged inside.
function M.sound(days)
  local out = {}
  local function counts(t)
    local good = {}
    for k, n in pairs(type(t) == "table" and t or {}) do if type(n) == "number" then good[k] = n end end
    return next(good) and good or nil
  end
  for day, modes in pairs(days) do
    for _, mode in ipairs({ "normal", "strict" }) do
      local d = type(modes) == "table" and modes[mode]
      if type(d) == "table" and type(d.commands) == "number" then
        out[day] = out[day] or {}
        out[day][mode] = { commands = d.commands, slow = counts(d.slow), good = counts(d.good) }
      end
    end
  end
  return out
end

local function merge(into, from)
  for k, v in pairs(from) do
    if type(v) == "table" then merge(part(into, k), v) else add(into, k, v) end
  end
end

-- Adds to the file instead of replacing it, because other coaches may be saving too. Returns false, and
-- keeps the counts for next time, if it can't.
function A:save(day)
  if not next(self.now) then return true end
  local ok = pcall(function()
    local data = store.load("activity.json", { days = {} }, "days")
    data.days = M.sound(data.days)
    merge(part(data.days, tostring(day)), self.now)
    for d in pairs(data.days) do
      if (tonumber(d) or 0) < day - M.KEEP then data.days[d] = nil end
    end
    store.save("activity.json", data)
  end)
  if ok then self.now = {} end
  return ok
end

return M
