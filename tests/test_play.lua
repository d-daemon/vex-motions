local T = dofile("tests/t.lua")
local game, store = dofile("tests/game.lua")(T), require("motions.store")
local start, state, info, solve, screen_text = game.start, game.state, game.info, game.solve, game.screen_text

T.test("placement, then a round, saves progress and quits", function()
  local c = start()
  T.eq(state(c), "welcome")
  T.eq(c.lua([[local wins, heights = vim.api.nvim_tabpage_list_wins(0), {}
    for i, w in ipairs(wins) do heights[i] = vim.api.nvim_win_get_height(w) end
    return { focus = vim.fn.winnr(), top = heights[1], bottom = heights[3], count = #wins }]]),
    { focus = 2, top = 4, bottom = 6, count = 3 }, "starts in the middle strip, with the header and footer at full height")
  c.type("<Space>")
  T.wait("placement", function() return state(c) == "challenge" end)
  local n = 0
  while state(c) == "challenge" do
    n = n + 1
    if n % 2 == 0 then
      local at = info(c).i
      c.type("<Tab>")
      T.wait("skip", function() return state(c) ~= "challenge" or info(c).i == at + 1 end)
    else
      T.eq(solve(c), "clean")
    end
  end
  T.eq(n, 12)
  T.ok(screen_text(c):find("You already know"), screen_text(c))
  c.type("<Space>")
  T.wait("round", function() return state(c) == "challenge" end)
  T.eq(info(c).n, 10)
  n = 0
  while state(c) == "challenge" do n = n + 1; T.eq(solve(c), "clean") end
  T.eq(n, 10)
  T.ok(screen_text(c):find("from memory"), screen_text(c))
  T.ok(store.load("progress.json").placed)
  c.type("q")
  T.wait("exit", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
end)

vim.env.MOTIONS_STATE = vim.fn.tempname()
T.test("hints, answer, restart, undo and blocked repeats", function()
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  all.count.due = 1 -- longest overdue
  store.save("progress.json", { skills = all, placed = true })
  local c = start({ MOTIONS_HIDDEN = "ctrl+d" })
  T.eq(state(c), "challenge")
  T.ok(not c.lua([[for _, e in ipairs(Motions.round.queue) do if e.skill == "half_page" then return true end end return false]]))
  -- Put a known challenge in front.
  c.lua([[local r = Motions.round; r.queue[1] = { skill = "count", challenge = { skill = "count", prompt = "p", solution = "6j",
    lines = { "a", "b", "c", "d", "e", "f", "g", "h" }, cursor = { 1, 0 }, target = { 7, 0 } } }]])
  c.type("<BS>")
  T.wait("restart", function() return c.lua("return #vim.api.nvim_buf_get_lines(Motions.buf, 0, -1, false)") == 8 end)
  c.type("jjjjjj")
  T.wait("nudge", function() return screen_text(c):find("bigger jump") end)
  T.eq(c.lua("return vim.api.nvim_win_get_cursor(0)[1]"), 4)
  c.type("uu")
  vim.wait(50)
  T.eq(c.lua("return vim.api.nvim_buf_line_count(0)"), 8, "undo must not empty the text")
  c.type("<Tab>")
  T.wait("hint", function() return screen_text(c):find("a number repeats") end)
  T.ok(not screen_text(c):find("6 j", 1, true), "first hint must not show the keys")
  c.type("<Tab>")
  T.wait("answer", function() return screen_text(c):find("6 j", 1, true) end)
  T.eq(solve(c), "miss")
  T.eq(store.load("progress.json").skills.count.box, 1)
  T.ok(c.lua([[for i, e in ipairs(Motions.round.queue) do if e.again then return e.skill == "count" and i >= 5 end end]]))
  c.type(":q<CR>")
  T.wait("exit on :q", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
end)

T.test("another route is accepted, but isn't credited as from memory", function()
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  store.save("progress.json", { skills = all, placed = true })
  local c = start()
  c.lua([[for _, ch in ipairs(require("motions.challenges").all) do
    if ch.solution == "/needle<CR>" then Motions.round.queue[1] = { skill = "search", challenge = ch } end end]])
  c.type("<BS>")
  T.wait("restart", function() return c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, 1, false)[1]") == "start here" end)
  c.lua("Motions.restarts = 0")
  c.type("7w")
  T.wait("solved", function() return state(c) == "feedback" end)
  T.eq(c.lua("return Motions.outcome"), "other")
  T.ok(screen_text(c):find("/ n e e d l e Enter", 1, true), "shows the skill's own keys: " .. screen_text(c))
  c.type("<Space>")
  T.wait("next", function() return state(c) == "challenge" end)
  local e = store.load("progress.json").skills.search
  T.eq({ e.box, e.due }, { 2, 101 })
  c.stop()
end)

T.test("a round is as long as the options say, and 10 if that makes no sense", function()
  store.save("progress.json", { skills = {}, placed = true })
  for given, want in pairs({ ["5"] = 5, ["30"] = 30, ["3"] = 10, ["x"] = 10, ["7.5"] = 10 }) do
    local c = start({ MOTIONS_ROUND_SIZE = given })
    T.eq(info(c).n, want, "for " .. given)
    c.stop()
  end
end)

T.test("damaged progress still starts, and says where it went", function()
  vim.fn.mkdir(store.dir(), "p")
  vim.fn.writefile({ "{nope" }, store.dir() .. "/progress.json")
  local c = start()
  T.eq(state(c), "welcome")
  T.ok(screen_text(c):find("progress.json.damaged"))
  c.type("s")
  T.wait("beginner round", function() return state(c) == "challenge" end)
  T.ok(info(c).teach)
  c.stop()
end)
T.done()
