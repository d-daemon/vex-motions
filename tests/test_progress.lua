-- The progress page: what it says for different histories, and opening it in the real game.
local T = dofile("tests/t.lua")
local game, store = dofile("tests/game.lua")(T), require("motions.store")
local progress, skills = require("motions.progress"), require("motions.skills")
local state, screen_text = game.state, game.screen_text

local function page(p, days, blocked)
  local out = {}
  for _, l in ipairs(progress.lines({ progress = { skills = p or {} }, activity = { days = days or {} }, day = 100, blocked = blocked or {},
    label = function(s) return s.keys end })) do
    out[#out + 1] = type(l) == "table" and l[1] or l
    T.ok(vim.fn.strdisplaywidth(out[#out]) <= 86, "too wide: " .. out[#out])
  end
  return table.concat(out, "\n")
end
local function has(text, want) T.ok(text:find(want, 1, true), ("no %q in:\n%s"):format(want, text)) end
local function lacks(text, want) T.ok(not text:find(want, 1, true), ("%q in:\n%s"):format(want, text)) end

T.test("nothing saved yet", function()
  local t = page()
  has(t, "New (41)"); lacks(t, "Well known"); lacks(t, "In practice")
  has(t, "Nothing yet"); lacks(t, "strict"); lacks(t, "nan")
end)
T.test("skills are grouped, with when they return; blocked and forgotten ones are left out", function()
  local t = page({ words = { box = 3, due = 107, seen = 1 }, find = { box = 5, due = 101, seen = 1 }, delete = { box = 2, due = 90, seen = 1 },
    gone = { box = 4, due = 1, seen = 1 } }, nil, { half_page = true })
  has(t, "Well known (2)"); has(t, "In practice (1)"); has(t, "New (37)")
  T.ok(t:find("w b e +in 7 days"), t); T.ok(t:find("f t +tomorrow"), t); T.ok(t:find("d %+ motion +due now"), t)
  lacks(t, "Ctrl-d"); lacks(t, "gone")
end)
T.test("compares the last 14 days with the 14 before, by commands watched", function()
  local t = page(nil, {
    ["100"] = { normal = { commands = 600, slow = { jk_run = 3 }, good = { count = 30 } } },
    ["87"] = { normal = { commands = 400, slow = { jk_run = 2 } } },
    ["86"] = { normal = { commands = 500, slow = { jk_run = 7, x_run = 1, not_a_rule = 9 }, good = { count = 5, not_a_skill = 9 } } },
    ["73"] = { normal = { commands = 500, slow = { jk_run = 7 } } },
    ["72"] = { normal = { commands = 9000, slow = { jk_run = 900 } } },
  })
  T.ok(t:find("jjjjj or kkkkk +14 → 5"), t); T.ok(t:find("xxxx +1 → 0"), t); T.ok(t:find("3j 5w +5 → 30"), t)
  has(t, "1,000 commands on 2 days"); has(t, "doesn't prove"); lacks(t, "not_a")
end)
T.test("with too little watched, gives counts instead of a comparison", function()
  local t = page(nil, { ["100"] = { normal = { commands = 499, slow = { jk_run = 3 } } }, ["80"] = { normal = { commands = 5000, slow = { jk_run = 1 } } } })
  lacks(t, "→"); has(t, "500 commands"); T.ok(t:find("jjjjj or kkkkk +4 times"), t)
  T.ok(page(nil, { ["100"] = { normal = { commands = 5, slow = { dd_run = 1 } } } }):find("dddddd +once"))
end)
T.test("strict mode has a part of its own", function()
  local t = page(nil, { ["100"] = { strict = { commands = 50, slow = { jk_run = 3 } } } })
  has(t, "strict"); has(t, "50 commands on 1 day"); has(t, "Nothing yet")
end)
T.test("damaged days are left out, on the page and when saving", function()
  local bad = { ["100"] = 5, ["99"] = "x", ["98"] = vim.NIL, ["97"] = { normal = 3 }, ["96"] = { normal = { commands = "many", slow = 4, good = { count = {} } } },
    ["95"] = { normal = { commands = 7, slow = { jk_run = 1 } } } }
  has(page(nil, bad), "7 commands on 1 day")
  local activity = require("motions.activity")
  store.save("activity.json", { days = bad })
  local a = activity.new()
  a:note(false, nil, { key = "w" })
  T.ok(a:save(100))
  local days = store.load("activity.json", nil, "days").days
  T.eq({ days["100"], days["95"].normal.commands, days["99"] }, { { normal = { commands = 1 } }, 7 })
end)
T.test("every rule has a name", function()
  for _, id in ipairs(require("motions.habits").IDS) do T.ok(progress.NAMES[id], id) end
end)

T.test("opens from both screens and goes back, without writing anything", function()
  vim.fn.delete(store.dir(), "rf")
  local c = game.start()
  c.type("p")
  T.wait("page", function() return state(c) == "progress" end)
  has(screen_text(c), "New (41)"); T.eq(vim.uv.fs_stat(store.dir()), nil)
  c.type("jjjjjjjj"); vim.wait(30)
  T.eq(c.lua("return vim.api.nvim_win_get_cursor(0)[1]"), 9, "scrolls freely")
  c.type("p")
  T.wait("back", function() return state(c) == "welcome" end)
  has(screen_text(c), "Learn Vim motions")
  c.type("s")
  T.wait("round", function() return state(c) == "challenge" end)
  c.lua("Motions.round.index = #Motions.round.queue")
  c.lua("Motions.finish('clean')")
  T.eq(state(c), "summary")
  local before = screen_text(c)
  c.type("p")
  T.wait("page", function() return state(c) == "progress" end)
  c.type("<BS>")
  T.wait("back", function() return state(c) == "summary" end)
  T.eq(screen_text(c), before)
  c.type("<Space>")
  T.wait("another round", function() return state(c) == "challenge" end)
  c.stop()
end)
T.done()
