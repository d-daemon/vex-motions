-- The progress page: which skills you know, and whether habits are changing in real work. Pure: takes
-- what was saved, returns lines.
local skills, activity = require("motions.skills"), require("motions.activity")
local M = {}
M.DAYS, M.ENOUGH = 14, 500 -- days in each period, and commands needed in both to compare them

-- What each of the coach's rules noticed.
M.NAMES = { jk_run = "jjjjj or kkkkk", l_run = "lllll", h_run = "hhhhh", w_run = "wwwww or eeeee", b_run = "bbbbb", x_run = "xxxx",
  dd_run = "dddddd", zero_i = "0i", caret_i = "^i", dollar_a = "$a", d_dollar = "d$", c_dollar = "c$", dw_i = "dwi", D_a = "Da",
  dt_i = "dt or df, then i", k_caret = "k^", j_caret = "j^" }

local function plural(n, word) return ("%s %s%s"):format(tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""), word, n == 1 and "" or "s") end

-- Adds up the days from `first` to `last`.
local function period(days, mode, first, last)
  local sum = { commands = 0, days = 0, slow = {}, good = {} }
  for day = first, last do
    local d = (days[tostring(day)] or {})[mode]
    if d then
      sum.commands, sum.days = sum.commands + (d.commands or 0), sum.days + 1
      for _, kind in ipairs({ "slow", "good" }) do
        for id, n in pairs(d[kind] or {}) do sum[kind][id] = (sum[kind][id] or 0) + n end
      end
    end
  end
  return sum
end

local function rate(n, commands)
  local r = n * 1000 / commands
  return (r >= 10 or r == math.floor(r)) and ("%.0f"):format(r) or ("%.1f"):format(r)
end
local function watched(p) return plural(p.commands, "command") .. " on " .. plural(p.days, "day") end

function M.lines(opts)
  local out, label = {}, opts.label
  local function add(...) for _, l in ipairs({ ... }) do out[#out + 1] = l end end
  local function title(text) if #out > 0 then add("") end; add({ text, "MotionsTitle" }) end

  local known, practice, new = {}, {}, {}
  for _, s in ipairs(skills.list) do
    local e = opts.progress.skills[s.id]
    if not opts.blocked[s.id] then
      local list = not e and new or e.box >= 3 and known or practice
      list[#list + 1] = { s = s, days = e and e.due - opts.day }
    end
  end
  local function back(days)
    return days <= 0 and "due now" or days == 1 and "tomorrow" or "in " .. days .. " days"
  end
  for _, group in ipairs({ { "Well known", known }, { "In practice", practice } }) do
    if #group[2] > 0 then title(("%s (%d)"):format(group[1], #group[2])) end
    for _, k in ipairs(group[2]) do add(("  %-18s %s"):format(label(k.s), back(k.days))) end
  end
  if #new > 0 then title(("New (%d)"):format(#new)) end
  for i = 1, #new, 4 do
    local row = {}
    for j = i, math.min(i + 3, #new) do row[#row + 1] = ("%-18s"):format(label(new[j].s)) end
    add("  " .. vim.trim(table.concat(row, " ")))
  end

  local days = activity.sound(opts.activity.days)
  local now = period(days, "normal", opts.day - M.DAYS + 1, opts.day)
  local before = period(days, "normal", opts.day - 2 * M.DAYS + 1, opts.day - M.DAYS)
  local compare = now.commands >= M.ENOUGH and before.commands >= M.ENOUGH
  local slow, good = {}, {}
  for _, id in ipairs(require("motions.habits").IDS) do slow[#slow + 1] = { id, M.NAMES[id] } end
  for _, id in ipairs(activity.GOOD) do
    if not opts.blocked[id] then good[#good + 1] = { id, label(skills.by_id[id]) } end
  end
  local function count(n) return n == 1 and "once" or plural(n, "time") end
  local function rows(names, kind)
    local any = false
    for _, name in ipairs(names) do
      local a, b = before[kind][name[1]] or 0, now[kind][name[1]] or 0
      if a + b > 0 then
        any = true
        add(("  %-18s %s"):format(name[2], compare and rate(a, before.commands) .. " → " .. rate(b, now.commands) or count(a + b)))
      end
    end
    if not any then add("  None seen.") end
  end

  title("In your real work, seen by the coach")
  if now.commands + before.commands == 0 then
    add("  Nothing yet. Turn on the coach while you edit.")
  else
    add(("  Last %d days: %s"):format(M.DAYS, watched(now)), ("  The %d before: %s"):format(M.DAYS, watched(before)))
    if not compare then add(("  Comparing them takes %d commands in each."):format(M.ENOUGH)) end
    title(compare and "Slow habits, for every 1,000 commands" or "Slow habits")
    rows(slow, "slow")
    title(compare and "Good uses, for every 1,000 commands" or "Good uses")
    rows(good, "good")
    add("", { "Fewer slow habits is a good sign, but it doesn't prove that the game did it.", "MotionsDim" })
  end

  local strict = period(days, "strict", opts.day - 2 * M.DAYS + 1, opts.day)
  if strict.commands > 0 then
    title("With strict mode on, which blocks slow repeats")
    add(("  Last %d days: %s"):format(2 * M.DAYS, watched(strict)))
    for _, name in ipairs(slow) do
      if strict.slow[name[1]] then add(("  %-18s %s"):format(name[2], count(strict.slow[name[1]]))) end
    end
  end
  return out
end

return M
