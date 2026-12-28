-- One sitting: a queue of challenges, mixed so a skill never comes twice in a row, with anything
-- missed asked again a few challenges later.
local skills = require("motions.skills")
local challenges = require("motions.challenges")
local schedule = require("motions.schedule")
local M = {}

M.SIZE, M.PLACEMENT_SIZE, M.GAP = 10, 12, 4
-- Spread across the course, hardest first: solving one also settles what it builds on.
M.PLACEMENT = { "find_operator", "inner_pair", "search", "to_end", "count", "yank", "open_line",
  "inner_quote", "file_ends", "lines", "words", "insert_ends" }

local Round = {}
Round.__index = Round

local function next_challenge(self, id)
  local bag = self.bags[id]
  if not bag or #bag == 0 then
    bag = schedule.shuffle(vim.tbl_filter(self.usable, challenges.for_skill(id)), self.rand)
    self.bags[id] = bag
  end
  return table.remove(bag)
end

local function entry(self, id, fields)
  return vim.tbl_extend("force", { skill = id, challenge = next_challenge(self, id) }, fields or {})
end

-- opts: progress, day, rand, habits, blocked, placement, usable(challenge)
function M.new(opts)
  local self = setmetatable({ progress = opts.progress, day = opts.day, rand = opts.rand, bags = {}, queue = {},
    index = 1, results = {}, requeued = {}, placement = opts.placement or false,
    usable = opts.usable or function() return true end }, Round)
  if self.placement then
    for _, id in ipairs(M.PLACEMENT) do
      if not (opts.blocked or {})[id] then self.queue[#self.queue + 1] = entry(self, id) end
    end
    return self
  end
  local pick = schedule.pick(opts.progress, opts.day,
    { habits = opts.habits, blocked = opts.blocked, size = M.SIZE, rand = opts.rand })
  self.ids = pick.ids
  -- Deal whole passes through the skills, so each comes up about equally often.
  while #self.queue < M.SIZE do
    local pass = schedule.shuffle(vim.deepcopy(pick.ids), self.rand)
    if #pass > 1 and #self.queue > 0 and self.queue[#self.queue].skill == pass[1] then
      pass[1], pass[#pass] = pass[#pass], pass[1]
    end
    for _, id in ipairs(pass) do
      if #self.queue < M.SIZE then
        self.queue[#self.queue + 1] = entry(self, id, { teach = pick.new[id] })
        pick.new[id] = nil -- shown with its answer once, then asked from memory
      end
    end
  end
  return self
end

function Round:current() return self.queue[self.index] end

-- Put `id` back at least 3 challenges later, away from its twin; pad the end if the round is short.
local function requeue(self, id)
  if self.requeued[id] then return end
  self.requeued[id] = true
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
      table.insert(self.queue, at, entry(self, id, { again = true }))
      return
    end
  end
  if self.queue[#self.queue].skill == id then filler() end
  self.queue[#self.queue + 1] = entry(self, id, { again = true })
end

-- Records how the current challenge went and moves on. Returns false when the round is over.
function Round:finish(outcome)
  local e = self:current()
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
