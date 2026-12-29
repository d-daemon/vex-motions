-- Practicing a question you just solved.
local T = dofile("tests/t.lua")
local game, store = dofile("tests/game.lua")(T), require("motions.store")
local start, state, info, screen_text = game.start, game.state, game.info, game.screen_text

T.test("Backspace after a solve practices the same question, and only the first result counts", function()
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  local function open(progress)
    store.save("progress.json", progress)
    local c = start()
    if state(c) == "welcome" then
      c.type("<Space>")
      T.wait("placement", function() return state(c) == "challenge" end)
    end
    c.lua([[local r = Motions.round; r.queue[1] = { skill = "count", challenge = { skill = "count", prompt = "p", solution = "6j",
      lines = { "a", "b", "c", "d", "e", "f", "g", "h" }, cursor = { 1, 0 }, target = { 7, 0 } } }]])
    c.type("<BS>")
    T.wait("restart", function() return c.lua("return #vim.api.nvim_buf_get_lines(Motions.buf, 0, -1, false)") == 8 end)
    c.lua("Motions.restarts = 0")
    return c
  end
  local function answer(c, keys) c.type(keys); T.wait("solved", function() return state(c) == "feedback" end) end
  local function again(c)
    T.ok(screen_text(c):find("Backspace again", 1, true), screen_text(c))
    c.type("<BS>")
    T.wait("practice", function() return state(c) == "challenge" end)
    T.ok(screen_text(c):find("practice", 1, true), screen_text(c))
    T.eq(info(c).i, 1, "still the same question")
    T.eq(c.lua("return vim.api.nvim_win_get_cursor(0)[1]"), 1)
  end
  local function next_one(c)
    c.type("<Space>")
    T.wait("next", function() return state(c) == "challenge" and info(c).i == 2 end)
    T.ok(not screen_text(c):find("practice", 1, true), "the next question isn't practice")
  end

  -- Clean first, then a messy practice with the answer showing: still clean.
  local c = open({ skills = all, placed = true })
  answer(c, "6j"); again(c)
  T.eq(store.load("progress.json").skills.count.box, 2, "nothing is recorded until you move on")
  c.type("<Tab><Tab>")
  T.wait("answer shown", function() return screen_text(c):find("6 j", 1, true) end)
  c.type("j<BS>"); answer(c, "6j"); again(c); answer(c, "6j")
  T.eq(c.lua("return Motions.outcome"), "clean")
  next_one(c)
  T.eq(store.load("progress.json").skills.count.box, 3, "practice moves the box once, for the first solve")
  c.stop()

  -- Needed the answer first, then a perfect practice: still a miss.
  c = open({ skills = all, placed = true })
  c.type("<Tab><Tab>"); answer(c, "6j"); again(c)
  T.ok(not screen_text(c):find("6 j", 1, true), "practice starts without the answer")
  answer(c, "6j"); next_one(c)
  T.eq(store.load("progress.json").skills.count.box, 1)
  c.stop()

  -- In placement, Tab normally skips and counts as a miss. In practice it only helps.
  c = open({ skills = {} })
  answer(c, "6j"); again(c)
  c.type("<Tab>")
  T.wait("hint", function() return screen_text(c):find("a number repeats", 1, true) end)
  T.eq({ state(c), info(c).i }, { "challenge", 1 })
  answer(c, "6j")
  T.eq(c.lua("return Motions.outcome"), "clean")
  next_one(c); c.stop()
end)
T.done()
