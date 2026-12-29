-- Challenges cut from the sample files: solvable, fair, and only for skills you know well.
local T = dofile("tests/t.lua")
local check, realistic = dofile("tests/generated.lua")(T), require("motions.realistic")
local skills, R = require("motions.skills"), require("motions.round")

for id in pairs(realistic.SKILLS) do
  T.test(id .. ": solvable from its own keys, and nothing shorter works", function()
    local seen = {}
    for seed = 1, 200 do
      local rand, ch = T.rand(seed), nil
      for _ = 1, 10 do ch = ch or realistic.SKILLS[id](rand) end
      T.ok(ch, id .. " found nothing with seed " .. seed)
      T.eq({ ch.skill, #ch.lines }, { id, 18 })
      check.solves(ch, id .. " seed " .. seed)
      if seed <= 50 then check.no_shortcut(ch, id .. " seed " .. seed) end
      seen[ch.id] = true
    end
    T.ok(vim.tbl_count(seen) >= 50, "only " .. vim.tbl_count(seen) .. " different ones")
    T.eq(realistic.SKILLS[id](T.rand(4)), realistic.SKILLS[id](T.rand(4)))
  end)
end
T.test("there is one for each skill that suits real files", function()
  local ids = vim.tbl_keys(realistic.SKILLS)
  table.sort(ids)
  T.eq(ids, { "count", "find", "find_repeat", "paragraph", "percent", "search", "star" })
end)
T.test("the files are plain text of a sensible size", function()
  for _, f in ipairs(realistic.FILES) do
    local lines = vim.fn.readfile("nvim/samples/" .. f[1])
    T.ok(#lines >= 80 and #lines <= 150, f[1] .. " has " .. #lines .. " lines")
    for i, l in ipairs(lines) do T.ok(#l <= 72 and not l:find("[^\32-\126]"), f[1] .. ":" .. i) end
  end
end)
T.test("they're for well-known skills only, about half the time, and never when teaching or placing", function()
  local function real(e) return e.challenge.prompt:find("^In this %a+ file") ~= nil end
  local function count(box, opts)
    local n, all = 0, 0
    for seed = 1, 60 do
      local p = { skills = {} }
      for _, s in ipairs(skills.list) do p.skills[s.id] = { box = box, due = realistic.SKILLS[s.id] and 1 or 90, seen = 1 } end
      p.skills.star = nil
      for _, e in ipairs(R.new(vim.tbl_extend("force", { progress = p, day = 50, rand = T.rand(seed) }, opts or {})).queue) do
        if e.teach then T.ok(not real(e)) end
        if realistic.SKILLS[e.skill] and e.skill ~= "star" then all = all + 1; if real(e) then n = n + 1 end end
      end
    end
    return n / all
  end
  T.eq(count(2), 0); T.eq(count(5, { placement = true }), 0)
  T.eq(count(5, { usable = function(ch) return not ch.prompt:find("^In this") end }), 0)
  local share = count(3)
  T.ok(share > 0.35 and share < 0.65, "share " .. share)
end)
T.test("a missing file only means there is no such challenge", function()
  local files = realistic.FILES
  realistic.FILES = { { "gone.lua", "Lua" } }
  T.eq(realistic.SKILLS.find(T.rand(1)), nil)
  realistic.FILES = files
end)
T.done()
