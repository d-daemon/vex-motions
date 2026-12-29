local T = dofile("tests/t.lua")
local child, store = dofile("tests/child.lua"), require("motions.store")
local function start(extra)
  return child(T, { "--clean", "--cmd", "set lines=34 columns=90", "-u", "nvim/play.lua" },
    vim.tbl_extend("force", { MOTIONS_STATE = store.dir(), MOTIONS_SEED = "7", MOTIONS_DAY = "100" }, extra or {}))
end
local function state(c) return c.lua("return Motions.state") end
local function info(c)
  return c.lua([[local e = Motions.round:current(); return { i = Motions.round.index, n = #Motions.round.queue, skill = e.skill,
    solution = e.challenge.solution, teach = e.teach or false, placement = Motions.round.placement }]])
end
local function solve(c)
  c.type(info(c).solution)
  T.wait("solved " .. info(c).skill .. " " .. info(c).solution, function() return state(c) == "feedback" end)
  local outcome = c.lua("return Motions.outcome")
  local before = info(c).i
  c.type("<Space>")
  T.wait("next", function() return state(c) == "summary" or (state(c) == "challenge" and info(c).i == before + 1) end)
  return outcome
end
local function screen_text(c)
  return c.lua([[local o = {} for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    vim.list_extend(o, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)) end return table.concat(o, "\n")]])
end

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

T.test("a round is as long as the options say, and 10 if that makes no sense", function()
  store.save("progress.json", { skills = {}, placed = true })
  for given, want in pairs({ ["5"] = 5, ["30"] = 30, ["3"] = 10, ["x"] = 10, ["7.5"] = 10 }) do
    local c = start({ MOTIONS_ROUND_SIZE = given })
    T.eq(info(c).n, want, "for " .. given)
    c.stop()
  end
end)

-- A game with this challenge in front.
local function with_challenge(ch)
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  store.save("progress.json", { skills = all, placed = true })
  local c = start()
  c.lua("Motions.round.queue[1] = { skill = 'dot', challenge = ... }", ch)
  c.type("<BS>")
  T.wait("loaded", function() return c.lua("return vim.deep_equal(Motions.round:current().challenge.lines, ...) and Motions.restarts > 0", ch.lines) end)
  vim.wait(30)
  c.lua("Motions.restarts = 0")
  return c
end
local make = require("motions.challenges").make

T.test("a macro can be recorded where the challenge asks for one, and only there", function()
  local c = with_challenge(make("dot", "p", "▮a\nb", "qaA;<Esc>jq@a", "a;\nb;", { record = true }))
  c.type("qaA;<Esc>jA;<Esc>")
  vim.wait(80)
  T.eq({ state(c), c.lua("return vim.fn.reg_recording()") }, { "challenge", "a" }, "the goal waits for the recording")
  c.type("q")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.stop()
  c = with_challenge(make("dot", "p", "▮a\nb", "qaA;<Esc>jq@a", "a;\nb;", { record = true }))
  c.type("qaA;<Esc><BS>")
  T.wait("restarted", function() return c.lua("return Motions.restarts") == 1 end)
  T.eq(c.lua("return { vim.fn.reg_recording(), vim.fn.getreg('a') }"), { "", "" }, "a restart ends the recording")
  c.type("qaA;<Esc>jq@a")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.stop()
  c = with_challenge(make("dot", "p", "▮a\nb", "x", "z"))
  c.type("qa"); vim.wait(50)
  T.eq(c.lua("return vim.fn.reg_recording()"), "")
  c.stop()
end)
T.test("Backspace and Tab work from visual mode", function()
  local c = with_challenge(make("dot", "p", "▮a b\nb", "x", "z"))
  c.type("vw<Tab>")
  T.wait("hint", function() return c.lua("return Motions.help") == 1 end)
  T.eq(c.lua("return vim.api.nvim_get_mode().mode"), "n")
  c.type("Vj<BS>")
  T.wait("restart", function() return c.lua("return Motions.restarts") == 1 end)
  T.eq(c.lua("return { vim.api.nvim_get_mode().mode, #Motions.keys }"), { "n", 0 })
  c.stop()
end)
T.test("shows what a prepared text becomes, and a shorter route when there is one", function()
  local c = with_challenge(make("dot", "p", "▮one two\nb", "u", "one two\nb", { prepare = { "x" }, shorter = "U" }))
  T.ok(screen_text(c):find("“one two”", 1, true), screen_text(c))
  c.type("ione<Esc>"); vim.wait(30); c.type("0xxx<Esc>"); vim.wait(30); c.type("io<Esc>")
  T.wait("solved", function() return state(c) == "feedback" end)
  T.ok(screen_text(c):find("shorter +U"), screen_text(c))
  c.stop()
end)

T.test(":q quits cleanly even with a goal check still queued", function()
  for _, keys in ipairs({ "l:q<CR>", "dt, q:q<CR>", "x:q<CR>", "ihello<Esc>:q<CR>" }) do
    local c = start()
    c.type(keys)
    T.wait("exit after " .. keys, function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end, 1500)
  end
end)

T.test("quitting in a real terminal never stops at a prompt", function()
  for _, keys in ipairs({ "q", " :q\r", ":q\r", "sl:q\r", " dt, :q\r" }) do
    vim.fn.delete(store.dir(), "rf")
    local out = {}
    -- NVIM_TEST: this terminal doesn't answer Neovim's startup query, and 0.12 would stop to say so.
    local id = vim.fn.jobstart({ vim.v.progpath, "--clean", "-n", "-i", "NONE", "-u", "nvim/play.lua" }, {
      pty = true, width = 90, height = 34, env = { TERM = "xterm-256color", MOTIONS_STATE = store.dir(), MOTIONS_SEED = "7", NVIM_TEST = "1" },
      on_stdout = function(_, d) vim.list_extend(out, d) end })
    T.wait("first screen", function() return table.concat(out):find("q quit", 1, true) end)
    vim.fn.chansend(id, keys)
    T.wait("exit after " .. vim.inspect(keys), function() return vim.fn.jobwait({ id }, 0)[1] ~= -1 end, 2500)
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
