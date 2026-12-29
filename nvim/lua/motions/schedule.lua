-- When each skill comes back, and what goes in today's round. Pure: days and randomness are passed in.
-- progress.skills[id] = { box = 1..5, due = day, seen = day }
local skills = require("motions.skills")
local M = {}

M.INTERVAL = { 1, 3, 7, 16, 35 }
M.MAX_NEW = 2
M.SLACK = 2 -- extra keys allowed before a solve counts as "the long way"

function M.today()
  local t = os.date("*t")
  return math.floor(os.time({ year = t.year, month = t.month, day = t.day, hour = 12 }) / 86400)
end

-- outcome: "clean", "long" (solved, many keys), "other" (solved without the
-- skill's own keys), "hint", or "miss" (needed the answer).
-- Only the first attempt of the day counts, and a box only rises when the skill was due.
function M.grade(progress, id, outcome, day)
  local e = progress.skills[id]
  if e and e.seen == day then return e end
  if not e then
    e = { box = 1, due = day + M.INTERVAL[1] }
  elseif outcome == "miss" then
    e.box, e.due = 1, day + M.INTERVAL[1]
  elseif outcome == "clean" then
    if e.due <= day then
      e.box = math.min(e.box + 1, #M.INTERVAL)
      e.due = day + M.INTERVAL[e.box]
    end
  else
    e.due = day + 1
  end
  e.seen = day
  progress.skills[id] = e
  return e
end

-- Placement: a clean solve means this skill and everything it builds on is already known.
-- "other" says nothing about the skill, so it's left to be taught.
function M.place(progress, id, outcome, day)
  if outcome == "clean" then
    local function known(sid)
      local e = progress.skills[sid]
      if e and e.box >= 3 then return end
      progress.skills[sid] = { box = 3, due = day + M.INTERVAL[3], seen = day }
      for _, need in ipairs(skills.by_id[sid].needs) do known(need) end
    end
    known(id)
  elseif outcome == "long" and not progress.skills[id] then
    progress.skills[id] = { box = 1, due = day + 1, seen = day }
  end
end

local function shuffle(t, rand)
  for i = #t, 2, -1 do
    local j = rand(i)
    t[i], t[j] = t[j], t[i]
  end
  return t
end
M.shuffle = shuffle

-- The skills for a round: { ids = {...}, new = {id = true}, spare = {...} }.
-- A new skill takes two of the round's `size` places: shown with its answer, then asked from memory.
-- opts: habits (id -> true), blocked (id -> true), size, max_new, rand(n)
function M.pick(progress, day, opts)
  local habits, blocked = opts.habits or {}, opts.blocked or {}
  local ids, new, taken, new_count = {}, {}, {}, 0
  local function take(id, is_new)
    if taken[id] or blocked[id] or #ids + new_count + (is_new and 2 or 1) > opts.size then return end
    if is_new then
      if new_count >= (opts.max_new or M.MAX_NEW) then return end
      new_count = new_count + 1
      new[id] = true
    end
    taken[id] = true
    ids[#ids + 1] = id
  end

  -- What the coach saw in real work comes first, then new skills, then whatever is due.
  for _, s in ipairs(skills.list) do
    if habits[s.id] then take(s.id, not progress.skills[s.id]) end
  end
  for _, s in ipairs(skills.list) do
    local ready = not progress.skills[s.id]
    for _, need in ipairs(s.needs) do
      if not progress.skills[need] and not blocked[need] then ready = false end
    end
    if ready then take(s.id, true) end
  end
  local seen = {}
  for _, s in ipairs(skills.list) do
    if progress.skills[s.id] then seen[#seen + 1] = s.id end
  end
  table.sort(seen, function(a, b)
    local x, y = progress.skills[a], progress.skills[b]
    if x.due ~= y.due then return x.due < y.due end
    if x.box ~= y.box then return x.box < y.box end
    return a < b
  end)
  for _, id in ipairs(seen) do
    if progress.skills[id].due <= day then take(id) end
  end
  local spare = {}
  for _, id in ipairs(seen) do
    if not taken[id] and not blocked[id] then spare[#spare + 1] = id end
  end
  for i = 1, #spare do take(spare[i]) end
  return { ids = ids, new = new }
end

return M
