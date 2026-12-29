-- Daily totals of what the coach saw: only known names, counts and day numbers.
local T = dofile("tests/t.lua")
local activity, habits, store = require("motions.activity"), require("motions.habits"), require("motions.store")
local child = dofile("tests/child.lua")

local function watch(keys, strict, a)
  a = a or activity.new()
  local h, at = habits.new(), 0
  for k in keys:gmatch("%S+") do
    at = at + 100
    local finding, cmd = h:feed({ key = k, at = at })
    a:note(strict or false, finding, cmd)
  end
  return a
end
local function saved(day) return (store.load("activity.json", { days = {} }, "days").days or {})[tostring(day)] end
local function fresh() vim.fn.delete(store.dir(), "rf") end

T.test("counts commands, slow habits once a run, and good uses", function()
  fresh()
  T.ok(watch("j j j j j j j j 6 j A ; . f D d d $"):save(100))
  T.eq(saved(100), { normal = { commands = 16, slow = { jk_run = 1 },
    good = { count = 1, insert_ends = 1, find_repeat = 1, dot = 1, find = 1, to_end = 1 } } })
end)
T.test("each command counts once, whatever it is", function()
  -- As the editor reports >>, >j, guw, "ayy and d/x: keys it doesn't name are "other".
  local a, h, at = activity.new(), habits.new(), 0
  local function press(key, op) at = at + 100; local f, cmd = h:feed({ key = key, at = at, op = op }); a:note(false, f, cmd) end
  press("other", false); press("other", true); T.eq(a.now.normal.commands, 1)
  press("other", false); press("j", true); T.eq(a.now.normal.commands, 2)
  press("g", false); press("w", true); T.eq(a.now.normal.commands, 3)
  press('"', false); press("y", false); press("y", true); T.eq(a.now.normal.commands, 4)
  press("d", false); press("other", true); T.eq(a.now.normal.commands, 5)
end)
T.test("adds to what's there, whoever saved it, and keeps strict apart", function()
  fresh()
  local one, two = watch("w w"), watch("w 3 j")
  one:save(100); two:save(100)
  T.eq(saved(100), { normal = { commands = 4, good = { count = 1 } } })
  watch("j j j j j", true, one); one:save(100)
  T.eq(saved(100).strict, { commands = 5, slow = { jk_run = 1 } })
  T.eq(saved(100).normal.commands, 4)
  one:save(100)
  T.eq(saved(100).strict.commands, 5, "nothing is added twice")
end)
T.test("nothing new writes nothing, and old days are dropped", function()
  fresh()
  activity.new():save(100)
  T.eq(vim.uv.fs_stat(store.dir() .. "/activity.json"), nil)
  watch("w"):save(100); watch("w"):save(279); T.ok(saved(100))
  watch("w"):save(281); T.eq(saved(100), nil); T.ok(saved(279))
end)
T.test("a save that fails keeps the counts for the next one", function()
  fresh()
  vim.fn.writefile({ "in the way" }, store.dir())
  local a = watch("w w w")
  T.eq(a:save(100), false)
  fresh()
  T.ok(a:save(100)); T.eq(saved(100).normal.commands, 3)
end)
T.test("good uses are skills the game teaches", function()
  for _, id in ipairs(activity.GOOD) do T.ok(require("motions.skills").by_id[id], id) end
end)

local file = vim.fn.tempname()
vim.fn.writefile(vim.split(("a line (of text) here\n"):rep(40), "\n"), file)
local function pair(save_ms)
  local ed = child(T, { "--clean", file }, nil, vim.env.EDITOR_BIN)
  local c = child(T, { "--clean", "-u", "nvim/coach.lua" },
    { MOTIONS_PID = tostring(ed.pid), MOTIONS_STATE = store.dir(), MOTIONS_QUIET_MS = "80", MOTIONS_SAVE_MS = save_ms })
  T.wait("attach", function() return c.lua("return Motions.status == nil") end)
  return ed, c
end
local today = require("motions.schedule").today()
local function total() local d = saved(today); return d and d.normal and d.normal.commands end

T.test("two coaches add up, saving on exit, on pause and now and then", function()
  fresh()
  local e1, c1 = pair(); local e2, c2 = pair()
  e1.type("jjjjjjjj"); e2.type("6j")
  T.wait("seen", function() return c1.lua("return Motions.activity.now.normal and Motions.activity.now.normal.commands") == 8 end)
  T.wait("seen", function() return c2.lua("return Motions.activity.now.normal ~= nil") end)
  T.eq(total(), nil)
  c1.type("q")
  T.wait("saved on exit", function() return total() == 8 end)
  c2.type("p")
  T.wait("saved on pause", function() return total() == 9 end)
  T.eq(saved(today).normal, { commands = 9, slow = { jk_run = 1 }, good = { count = 1 } })
  c2.stop(); e1.stop(); e2.stop()
  local e3, c3 = pair("50")
  e3.type("w")
  T.wait("saved while running", function() return total() == 10 end)
  c3.type("s")
  T.wait("strict", function() return c3.lua("return Motions.strict") end)
  e3.type("jjjjj")
  T.wait("strict saved", function() return (saved(today).strict or {}).commands == 5 end)
  T.eq(total(), 10)
  c3.stop(); e3.stop()
end)
T.test("holds nothing private", function()
  fresh()
  local ed, c = pair()
  ed.type("isecret<Esc>/hush<CR>:let g:a='quiet'<CR>fQtVrXmQ`Qdi(ciwhidden<Esc>\"Qywqasecret<Esc>q@ajjjjjj5jA<Esc>")
  T.wait("seen", function() return c.lua("return vim.tbl_get(Motions.activity.now, 'normal', 'good', 'insert_ends')") == 1 end)
  c.type("p")
  T.wait("saved", function() return total() end)
  local known = { normal = true, strict = true, commands = true, slow = true, good = true, days = true }
  for _, id in ipairs(habits.IDS) do known[id] = true end
  for _, id in ipairs(activity.GOOD) do known[id] = true end
  local function check(v)
    if type(v) == "number" then return end
    T.eq(type(v), "table")
    for k, x in pairs(v) do T.ok(known[k] or tonumber(k), "unexpected: " .. k); check(x) end
  end
  check(store.load("activity.json", nil, "days"))
  c.stop(); ed.stop()
end)
T.done()
