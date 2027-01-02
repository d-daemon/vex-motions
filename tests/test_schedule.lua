local T = dofile("tests/t.lua")
local S, R, store = require("motions.schedule"), require("motions.round"), require("motions.store")
local skills = require("motions.skills")
local function prog(t) return { skills = t or {} } end

T.test("boxes climb 1,3,7,16,35 when clean and due", function()
  local p, day, gaps = prog(), 100, {}
  for _ = 1, 6 do
    local e = S.grade(p, "words", "clean", day)
    gaps[#gaps + 1] = e.due - day
    day = e.due
  end
  T.eq(gaps, { 1, 3, 7, 16, 35, 35 })
end)
T.test("hint and long keep the box; miss resets it", function()
  for outcome, box in pairs({ hint = 3, long = 3, miss = 1 }) do
    local e = S.grade(prog({ words = { box = 3, due = 10, seen = 1 } }), "words", outcome, 10)
    T.eq({ e.box, e.due }, { box, 11 }, outcome)
  end
end)
T.test("only the first attempt each day counts; early practice doesn't climb", function()
  local p = prog({ words = { box = 2, due = 10, seen = 1 }, find = { box = 2, due = 15, seen = 1 } })
  S.grade(p, "words", "miss", 10); S.grade(p, "words", "clean", 10)
  T.eq(p.skills.words.box, 1)
  S.grade(p, "find", "clean", 10)
  T.eq({ p.skills.find.box, p.skills.find.due }, { 2, 15 })
end)
T.test("placement credits prerequisites", function()
  local p = prog()
  S.place(p, "inner_pair", "clean", 5)
  for _, id in ipairs({ "inner_pair", "inner_word", "delete", "words" }) do T.eq(p.skills[id].box, 3, id) end
  T.eq(p.skills.search, nil)
  S.place(p, "search", "miss", 5)
  T.eq(p.skills.search, nil)
end)

local function check_round(p, opts, seed)
  local r = R.new(vim.tbl_extend("force", { progress = p, day = 50, rand = T.rand(seed) }, opts or {}))
  local fresh, prev = {}, nil
  for _, e in ipairs(r.queue) do
    T.ok(e.skill ~= prev, "same skill twice in a row: " .. e.skill)
    prev = e.skill
    if e.teach then fresh[e.skill] = true end
  end
  local size = opts and opts.size or 10
  T.eq(#r.queue, size, "round size")
  T.ok(vim.tbl_count(fresh) <= ((size >= 8 or not next(p.skills)) and 2 or 1), "too many new skills")
  return r, fresh
end
T.test("a complete beginner gets a full, mixed round with two new skills", function()
  for seed = 1, 50 do
    local _, fresh = check_round(prog(), nil, seed)
    T.eq(vim.tbl_count(fresh), 2)
  end
end)
T.test("rounds stay mixed for someone who knows everything", function()
  local p = prog()
  for i, s in ipairs(skills.list) do p.skills[s.id] = { box = 3, due = 40 + i, seen = 1 } end
  for seed = 1, 50 do check_round(p, nil, seed) end
end)
T.test("rounds of any length are full and mixed", function()
  for _, size in ipairs({ 5, 7, 10, 30 }) do
    for known = 0, #skills.list do
      for seed = 1, 5 do
        local p = prog()
        for i = 1, known do p.skills[skills.list[i].id] = { box = 2, due = 40 + i, seen = 1 } end
        check_round(p, { size = size }, seed)
      end
    end
  end
end)
T.test("a skill taught in a round is always asked from memory later in it", function()
  for _, size in ipairs({ 5, 10 }) do for known = 0, #skills.list - 1 do
    for seed = 1, 10 do
      local p = prog()
      for i = 1, known do p.skills[skills.list[i].id] = { box = 2, due = 40 + i, seen = 1 } end
      local r, fresh = check_round(p, { size = size }, seed)
      T.ok(next(fresh), "nothing new with " .. known .. " known")
      for i, e in ipairs(r.queue) do
        if e.teach then
          local asked = false
          for j = i + 1, #r.queue do asked = asked or (r.queue[j].skill == e.skill and not r.queue[j].teach) end
          T.ok(asked, e.skill .. " is never asked, with " .. known .. " known")
        end
      end
    end
  end end
end)
T.test("one perfect round a day meets every skill within a few weeks", function()
  for seed = 1, 30 do
    local p, rand = prog(), T.rand(seed)
    for day = 1, 28 do
      local r = R.new({ progress = p, day = day, rand = rand })
      while r:current() do r:finish("clean") end
    end
    T.eq(vim.tbl_count(p.skills), #skills.list, "seed " .. seed)
  end
end)
T.test("short rounds meet every skill too, one at a time", function()
  for seed = 1, 10 do
    local p, rand = prog(), T.rand(seed)
    for day = 1, #skills.list * 2 do
      local r = R.new({ progress = p, day = day, rand = rand, size = 5 })
      while r:current() do r:finish("clean") end
    end
    T.eq(vim.tbl_count(p.skills), #skills.list, "seed " .. seed)
  end
end)
T.test("someone who finished the first 25 skills gets the newer ones, two a round", function()
  T.eq(#skills.list, 41)
  local p, rand = prog(), T.rand(2)
  for i = 1, 25 do p.skills[skills.list[i].id] = { box = 5, due = 30, seen = 1 } end
  T.eq(skills.list[25].id, "dot")
  for day = 1, 12 do
    local r, taught = R.new({ progress = p, day = day, rand = rand }), 0
    for _, e in ipairs(r.queue) do if e.teach then taught = taught + 1 end end
    T.ok(taught <= 2 and (taught > 0 or vim.tbl_count(p.skills) == 41), "day " .. day .. ": " .. taught)
    while r:current() do r:finish("clean") end
  end
  T.eq(vim.tbl_count(p.skills), 41)
end)
T.test("solving another way is no proof: placement ignores it, and a round asks again tomorrow", function()
  local p = prog({ find = { box = 3, due = 10, seen = 1 } })
  S.place(p, "search", "other", 10)
  T.eq(p.skills.search, nil)
  local e = S.grade(p, "find", "other", 10)
  T.eq({ e.box, e.due }, { 3, 11 })
end)
T.test("coach findings are included, and still respect the new-skill cap", function()
  local p = prog({ hjkl = { box = 5, due = 90, seen = 1 }, words = { box = 5, due = 90, seen = 1 } })
  local r = check_round(p, { habits = { count = true, half_page = true, find = true, words = true } }, 3)
  local has = {}
  for _, e in ipairs(r.queue) do has[e.skill] = true end
  T.ok(has.words and has.count and has.find)
end)
T.test("blocked skills never appear", function()
  local r = check_round(prog(), { blocked = { hjkl = true, half_page = true } }, 4)
  for _, e in ipairs(r.queue) do T.ok(e.skill ~= "hjkl") end
end)
T.test("a miss returns once, at least 3 challenges later", function()
  for _, size in ipairs({ 5, 10 }) do for seed = 1, 60 do
    for miss_at = 1, size do
      local r = R.new({ progress = prog(), day = 50, rand = T.rand(seed), size = size })
      for _ = 2, miss_at do r:finish("clean") end
      local e = r:current()
      if not e.teach then
        r:finish("miss")
        local again
        for i, x in ipairs(r.queue) do if x.again then T.ok(not again, "asked again twice"); again = i end end
        T.eq(r.queue[again].skill, e.skill)
        T.ok(again - miss_at >= 4, "only " .. (again - miss_at - 1) .. " between")
      end
    end
  end end
end)
T.test("a snippet seen lately isn't shown again, in a round or the next", function()
  local all = {}
  for _, s in ipairs(skills.list) do all[s.id] = { box = 1, due = 1, seen = 0 } end
  local choices, last, made = {}, {}, 0
  for _, s in ipairs(skills.list) do choices[s.id] = #require("motions.challenges").for_skill(s.id) end
  local p, rand, written = prog(all), T.rand(5), {}
  for _, ch in ipairs(require("motions.challenges").all) do written[ch.id] = true end
  for day = 1, 120 do
    local r = R.new({ progress = p, day = day, rand = rand })
    while r:current() do
      local e = r:current()
      local before = last[e.skill] or {}
      if choices[e.skill] >= 6 then
        for i = math.max(1, #before - 2), #before do T.ok(before[i] ~= e.challenge.id, e.skill .. " repeats " .. e.challenge.id) end
      end
      before[#before + 1] = e.challenge.id
      last[e.skill] = before
      if not written[e.challenge.id] then made = made + 1 end
      r:finish("clean")
    end
    T.ok(#(p.recent.count or {}) <= 6)
  end
  T.ok(made > 50, "generated snippets are used: " .. made)
end)
T.test("a new skill is taught with a hand-written snippet", function()
  local written = {}
  for _, ch in ipairs(require("motions.challenges").all) do written[ch.id] = true end
  for seed = 1, 100 do
    local p = prog()
    for _, id in ipairs({ "hjkl", "words", "line_ends", "delete", "insert_ends", "inner_word" }) do p.skills[id] = { box = 2, due = 60, seen = 1 } end
    for _, e in ipairs(R.new({ progress = p, day = 50, rand = T.rand(seed) }).queue) do
      if e.teach then T.ok(written[e.challenge.id], e.challenge.id) end
    end
  end
end)
T.test("made-up snippets your keys can't type are left out", function()
  local p = prog()
  for _, s in ipairs(skills.list) do p.skills[s.id] = { box = 2, due = 1, seen = 1 } end
  local written = {}
  for _, ch in ipairs(require("motions.challenges").all) do written[ch] = true end
  for seed = 1, 30 do
    for _, e in ipairs(R.new({ progress = p, day = 50, rand = T.rand(seed), usable = function(ch) return written[ch] end }).queue) do
      T.ok(written[e.challenge])
    end
  end
end)
T.test("saving round-trips, and a damaged file is set aside", function()
  local p = prog({ words = { box = 2, due = 3, seen = 1 } })
  store.save("progress.json", p)
  T.eq(store.load("progress.json"), p)
  for _, junk in ipairs({ "{oops", "3", '{"skills":4}', "" }) do
    vim.fn.writefile({ junk }, store.dir() .. "/progress.json")
    local d, aside = store.load("progress.json", prog())
    T.eq(d, prog())
    T.eq(vim.fn.readfile(aside), { junk })
  end
  store.save("progress.json", prog())
  T.eq(store.load("progress.json").skills, vim.empty_dict())
end)
T.test("taking a skill out of a round leaves no skill twice in a row, and teaches before asking", function()
  local rounds = require("motions.round")
  for seed = 1, 200 do
    math.randomseed(seed)
    local r = rounds.new({ progress = { skills = {} }, day = 1, rand = math.random, size = 10 })
    local function e(s, teach) return { skill = s, teach = teach, challenge = {} } end
    r.queue, r.index, r.ids = { e("a") }, 1 + seed % 2, { "a", "b", "c", "e", "x" }
    for _ = 1, 25 do
      local s = r.ids[math.random(5)]
      if s ~= r.queue[#r.queue].skill then r.queue[#r.queue + 1] = e(s) end
    end
    r.queue[#r.queue + 1] = e("d", true)
    for _, s in ipairs({ "x", "d", "b", "x", "b", "d" }) do r.queue[#r.queue + 1] = e(s) end
    r:drop("x")
    local taught
    for i, q in ipairs(r.queue) do
      T.ok(i < r.index or q.skill ~= "x", "dropped")
      if q.teach then taught = true end
      T.ok(q.skill ~= "d" or taught, "taught first")
      T.ok(i == 1 or i < r.index or r.queue[i - 1].skill ~= q.skill, "twice in a row, seed " .. seed)
    end
  end
end)
T.test("a missed skill still waits its turn when another is taken out of the round", function()
  local rounds = require("motions.round")
  local repeats = 0
  for seed = 1, 300 do
    math.randomseed(seed)
    local progress = { skills = {} }
    for _, sk in ipairs(require("motions.skills").list) do progress.skills[sk.id] = { box = 5, due = 500, seen = 1 } end
    for _, id in ipairs({ "words", "find", "count", "delete", "half_page", "file_ends" }) do progress.skills[id] = { box = 1, due = 1, seen = 1 } end
    local r = rounds.new({ progress = progress, day = 1, rand = math.random, size = 12 })
    if r:current().skill ~= "half_page" then
      local missed = r:current().skill
      r:finish("miss")
      r:drop("half_page")
      for i, e in ipairs(r.queue) do
        if e.again then repeats = repeats + 1; T.ok(e.skill == missed and i >= 1 + rounds.GAP, "back after " .. i - 1 .. ", seed " .. seed) end
      end
    end
  end
  T.ok(repeats > 200, "it was tested")
end)
T.done()
