-- One sitting: a queue of challenges, mixed so a skill never comes twice in a row, with anything
-- missed asked again a few challenges later.
local skills = require("motions.skills")
local challenges = require("motions.challenges")
local schedule = require("motions.schedule")
local generate, realistic = require("motions.generate"), require("motions.realistic")
local M = {}

M.SIZE, M.PLACEMENT_SIZE, M.GAP = 10, 12, 4
M.RECENT = 6 -- snippets remembered for each skill, so they aren't shown again soon
-- Spread across the course, hardest first: solving one also settles what it builds on.
M.PLACEMENT = { "find_operator", "inner_pair", "search", "to_end", "count", "yank", "open_line",
  "inner_quote", "file_ends", "lines", "words", "insert_ends" }

local Round = {}
Round.__index = Round

-- Adds a snippet to the end of a list of the latest ones.
local function note(list, id)
  list[#list + 1] = id
  while #list > M.RECENT do table.remove(list, 1) end
end

local function made_up(self, id, shown, source)
  for _ = 1, source[id] and 10 or 0 do
    local ch = source[id](self.rand)
    if ch and self.usable(ch) and not vim.tbl_contains(shown, ch.id) then return ch end
  end
end

-- One of the hand-written snippets: any that wasn't shown lately, or else the one shown longest ago.
local function written(self, id, shown)
  local fresh, oldest, age = {}, nil, nil
  for _, ch in ipairs(vim.tbl_filter(self.usable, challenges.for_skill(id))) do
    local at
    for i, seen in ipairs(shown) do if seen == ch.id then at = i end end
    if not at then fresh[#fresh + 1] = ch
    elseif not age or at < age then oldest, age = ch, at end
  end
  return #fresh > 0 and fresh[self.rand(#fresh)] or oldest
end

local function next_challenge(self, id, teach)
  -- The whole round is chosen before any of it is played, so count what is already in it too.
  local shown = self.shown[id] or vim.deepcopy((self.progress.recent or {})[id] or {})
  self.shown[id] = shown
  local known = self.progress.skills[id]
  -- Once you know a skill well, real files are the harder place to use it.
  local ch = known and known.box >= 3 and not self.placement and self.rand(2) == 1 and made_up(self, id, shown, realistic.SKILLS)
  ch = ch or not teach and self.rand(2) == 1 and made_up(self, id, shown, generate) or written(self, id, shown)
  note(shown, ch.id)
  return ch
end

local function entry(self, id, fields)
  fields = fields or {}
  return vim.tbl_extend("force", { skill = id, challenge = next_challenge(self, id, fields.teach) }, fields)
end

-- opts: progress, day, rand, habits, blocked, placement, size, usable(challenge)
function M.new(opts)
  local self = setmetatable({ progress = opts.progress, day = opts.day, rand = opts.rand, shown = {}, queue = {},
    index = 1, results = {}, requeued = {}, placement = opts.placement or false,
    usable = opts.usable or function() return true end }, Round)
  if self.placement then
    for _, id in ipairs(M.PLACEMENT) do
      if not (opts.blocked or {})[id] then self.queue[#self.queue + 1] = entry(self, id) end
    end
    return self
  end
  local size = opts.size or M.SIZE
  -- A short round has room for one new skill, or it would all be new. A first round has nothing else to
  -- mix in, so it always gets two.
  local max_new = (size >= 8 or not next(opts.progress.skills)) and schedule.MAX_NEW or 1
  local pick = schedule.pick(opts.progress, opts.day,
    { habits = opts.habits, blocked = opts.blocked, size = size, max_new = max_new, rand = opts.rand })
  self.ids = pick.ids
  -- Deal whole passes through the skills, so each comes up about equally often. New skills lead the
  -- first two: shown with the answer, then asked from memory before the round runs out of places.
  local passes = 0
  while #self.queue < size do
    passes = passes + 1
    local pass, rest = {}, {}
    for _, id in ipairs(schedule.shuffle(vim.deepcopy(pick.ids), self.rand)) do
      local list = passes <= 2 and pick.new[id] and pass or rest
      list[#list + 1] = id
    end
    vim.list_extend(pass, rest)
    if #pass > 1 and #self.queue > 0 and self.queue[#self.queue].skill == pass[1] then
      pass[1], pass[2] = pass[2], pass[1]
    end
    for _, id in ipairs(pass) do
      if #self.queue < size then
        self.queue[#self.queue + 1] = entry(self, id, { teach = passes == 1 and pick.new[id] or nil })
      end
    end
  end
  return self
end

function Round:current() return self.queue[self.index] end

-- Takes a skill out of the rest of the round. Returns false when nothing is left.
function Round:drop(id)
  for i = #self.queue, self.index, -1 do
    if self.queue[i].skill == id then table.remove(self.queue, i) end
  end
  -- One that was missed must not come back any sooner for it.
  for i = #self.queue, self.index, -1 do
    local e = self.queue[i]
    if e.again and i < e.earliest then table.insert(self.queue, math.min(e.earliest, #self.queue), table.remove(self.queue, i)) end
  end
  -- That can leave a skill twice in a row. Put a later one between them, or the second one further back, but
  -- never a skill before it's taught.
  local q = self.queue
  local function separate(i)
    local skill, untaught = q[i].skill, {}
    for j = i + 1, #q do
      if q[j].skill ~= skill and not untaught[q[j].skill] and not q[j].again then return table.insert(q, i, table.remove(q, j)) end
      if q[j].teach then untaught[q[j].skill] = true end
    end
    for j = i - 1, self.index + 1, -1 do
      if q[j].teach and q[j].skill == skill or q[i].again and j < q[i].earliest then return end
      if q[j].skill ~= skill and q[j - 1].skill ~= skill then return table.insert(q, j, table.remove(q, i)) end
    end
  end
  for i = math.max(2, self.index), #q do
    if q[i].skill == q[i - 1].skill then separate(i) end
  end
  self.ids = vim.tbl_filter(function(other) return other ~= id end, self.ids or {})
  return self:current() ~= nil
end

-- Put `id` back at least 3 challenges later, away from its twin; pad the end if the round is short.
local function requeue(self, id)
  if self.requeued[id] then return end
  self.requeued[id] = true
  local earliest = self.index + M.GAP
  local function filler()
    local last = self.queue[#self.queue].skill
    local options, any = {}, {}
    for _, other in ipairs(self.ids) do
      if other ~= id then
        any[#any + 1] = other
        if other ~= last then options[#options + 1] = other end
      end
    end
    if #options == 0 then options = any end
    if #options == 0 then return false end
    self.queue[#self.queue + 1] = entry(self, options[self.rand(#options)], { filler = true })
    return true
  end
  while #self.queue < self.index + M.GAP - 1 do
    if not filler() then break end
  end
  for at = self.index + M.GAP, #self.queue do
    if self.queue[at].skill ~= id and self.queue[at - 1].skill ~= id then
      table.insert(self.queue, at, entry(self, id, { again = true, earliest = earliest }))
      return
    end
  end
  if self.queue[#self.queue].skill == id then filler() end
  self.queue[#self.queue + 1] = entry(self, id, { again = true, earliest = earliest })
end

-- Records how the current challenge went and moves on. Returns false when the round is over.
function Round:finish(outcome)
  local e = self:current()
  if e.challenge.id then
    self.progress.recent = self.progress.recent or {}
    self.progress.recent[e.skill] = self.progress.recent[e.skill] or {}
    note(self.progress.recent[e.skill], e.challenge.id)
  end
  if self.placement then
    schedule.place(self.progress, e.skill, outcome, self.day)
  elseif not e.teach then
    schedule.grade(self.progress, e.skill, outcome, self.day)
    if outcome == "miss" or outcome == "hint" then requeue(self, e.skill) end
  end
  if not e.teach and not self.results[e.skill] then self.results[e.skill] = outcome end
  self.index = self.index + 1
  return self:current() ~= nil
end

return M
