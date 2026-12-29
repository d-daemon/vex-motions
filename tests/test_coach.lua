local T = dofile("tests/t.lua")
local child, habits, store = dofile("tests/child.lua"), require("motions.habits"), require("motions.store")

local function feed(keys, gap)
  local h, at, last = habits.new(), 0, nil
  for k in keys:gmatch("%S+") do at = at + (gap or 100); last = h:feed({ key = k, at = at }) end
  return last
end
T.test("habit rules", function()
  T.eq(feed("j j j j"), nil)
  T.eq(feed("j j j j j j j j").try, "8j")
  T.eq(feed("<Down> <Down> <Down> <Down> <Down>").try, "5j")
  T.eq(feed(("k "):rep(16)).skill, "half_page")
  T.eq(feed("x x x x").skill, "delete")
  T.eq(feed("$ a").try, "A")
  T.eq(feed("d w i").try, "cw")
  T.eq(feed("j j j j j j", 1500), nil, "slow presses aren't a run")
  T.eq(feed("w w j w w"), nil)
end)
-- Everything suggested on the way, not only at the end.
local function all(keys, off)
  local h, at, out = habits.new(off), 0, {}
  for k in keys:gmatch("%S+") do
    at = at + 100
    local f = h:feed({ key = k, at = at })
    if f then out[#out + 1] = f.rule .. ": " .. f.try end
  end
  return out
end
T.test("the newer rules", function()
  T.eq(all("D a"), { "D_a: C" }); T.eq(all("D A"), { "D_a: C" })
  T.eq(all("d t i"), { "dt_i: ct + character" }); T.eq(all("d f i"), { "dt_i: cf + character" })
  T.eq(all("d w d w i"), { "dw_i: cw" })
  T.eq(all("k ^"), { "k_caret: -" }); T.eq(all("j ^"), { "j_caret: +" })
  T.eq(all("d d d d d d d d"), { "dd_run: 3dd or dd then .", "dd_run: 4dd or dd then ." })
end)
T.test("keys that only look like a slow habit get no suggestion", function()
  for _, keys in ipairs({ "d d $", "c c $", "1 0 i", "2 0 i", "y $ a", "d k ^", "3 k ^", "k k ^", "d d d d", "3 d d 3 d d 3 d d",
    "d <Esc> $", "d other $", "$ other a", "2 d w i", "d 2 w i", "f 0 other i", "j 5 j j j j", "d j j j j j" }) do
    T.eq(all(keys), {}, keys)
  end
  T.eq(all("d $ a"), { "d_dollar: D" })
end)
T.test("an operator waits through a pause, unless the editor says it was cancelled", function()
  local h = habits.new()
  h:feed({ key = "d", at = 0, op = false })
  T.eq(h:feed({ key = "$", at = 5000, op = true }).try, "D")
  h:feed({ key = "d", at = 6000, op = false })
  T.eq(h:feed({ key = "$", at = 6100, op = false }), nil)
end)
T.test("a run counts as one habit, however long", function()
  local h, first = habits.new(), 0
  for i = 1, 20 do local f = h:feed({ key = "j", at = i * 100 }); if f and f.first then first = first + 1 end end
  T.eq(first, 1)
end)
T.test("every rule points at a real skill, has an id, and can be turned off", function()
  local by_rule = { jk_run = "j j j j j", l_run = "l l l l l", h_run = "h h h h h", w_run = "w w w w w", b_run = "b b b b b",
    x_run = "x x x x", dd_run = "d d d d d d", zero_i = "0 i", caret_i = "^ i", dollar_a = "$ a", d_dollar = "d $", c_dollar = "c $",
    dw_i = "d w i", D_a = "D a", dt_i = "d t i", k_caret = "k ^", j_caret = "j ^" }
  local ids = vim.tbl_keys(by_rule)
  table.sort(ids)
  T.eq(habits.IDS, ids)
  for id, keys in pairs(by_rule) do
    local f = feed(keys)
    T.eq(f.rule, id)
    T.ok(require("motions.skills").by_id[f.skill], id .. " points at " .. f.skill)
    T.eq(all(keys, { [id] = true }), {}, id .. " turned off")
  end
  T.eq(feed(("k "):rep(16)).skill, "half_page")
end)

local file = vim.fn.tempname()
local lines = {}
for i = 1, 40 do lines[i] = "line " .. i .. " zebra (inside) end" end
vim.fn.writefile(lines, file)
-- EDITOR_BIN runs the editor in another Neovim version than the coach.
local function editor() return child(T, { "--clean", file }, nil, vim.env.EDITOR_BIN) end
local function coach(ed)
  local c = child(T, { "--clean", "-u", "nvim/coach.lua" },
    { MOTIONS_PID = tostring(ed.pid), MOTIONS_STATE = store.dir(), MOTIONS_QUIET_MS = "80" })
  T.wait("attach", function() return c.lua("return Motions.status == nil") end)
  c.lua([[_G.seen = {}; local real = MotionsEvent; function MotionsEvent(e) seen[#seen + 1] = e.key; real(e) end]])
  return c
end
local function row(ed) return ed.lua("return vim.api.nvim_win_get_cursor(0)[1]") end

T.test("notices a run, suggests once you pause, and saves only the skill and a count", function()
  local ed = editor(); local c = coach(ed)
  ed.type("jjjjjjjj")
  T.wait("suggestion", function() return c.lua("return Motions.shown and Motions.shown.try") == "8j" end)
  T.eq(row(ed), 9, "quiet mode must not touch keys")
  local saved = store.load("habits.json")
  T.eq(vim.tbl_keys(saved.skills), { "count" })
  T.eq(vim.tbl_keys(saved), { "skills" })
  c.stop(); ed.stop()
end)

T.test("a rule turned off in the options stays quiet", function()
  local ed = editor()
  local c = child(T, { "--clean", "-u", "nvim/coach.lua" },
    { MOTIONS_PID = tostring(ed.pid), MOTIONS_STATE = store.dir(), MOTIONS_QUIET_MS = "80", MOTIONS_COACH_OFF = "jk_run,dd_run" })
  T.wait("attach", function() return c.lua("return Motions.status == nil") end)
  ed.type("jjjjjjj"); vim.wait(250)
  T.eq(c.lua("return Motions.shown == nil"), true)
  ed.type("$a<Esc>")
  T.wait("other rules still work", function() return c.lua("return Motions.shown and Motions.shown.try") == "A" end)
  c.stop(); ed.stop()
end)
T.test("doesn't suggest - or + where they do something else", function()
  for lhs, keys in pairs({ ["-"] = "Gk^", ["+"] = "ggj^" }) do
    local ed = editor()
    ed.lua("vim.keymap.set('n', ..., '<cmd>echo 1<cr>')", lhs)
    local c = coach(ed)
    ed.type(keys); vim.wait(250)
    T.eq(c.lua("return Motions.shown == nil"), true, lhs)
    ed.type(lhs == "-" and "ggj^" or "Gk^")
    T.wait("the other one", function() return c.lua("return Motions.shown and Motions.shown.try") == (lhs == "-" and "+" or "-") end)
    c.stop(); ed.stop()
  end
end)
T.test("three deletes into registers aren't a run", function()
  T.eq(all('" d d " d d " d d'), {})
end)
T.test("dd then $ is no slow habit in a real editor, but d$ is", function()
  local ed = editor(); local c = coach(ed)
  ed.type("jdd$"); vim.wait(250)
  T.eq(c.lua("return Motions.shown == nil"), true)
  ed.type("0d$")
  T.wait("D", function() return c.lua("return Motions.shown and Motions.shown.try") == "D" end)
  c.stop(); ed.stop()
end)

T.test("ignores the socket a killed Neovim left behind, even if its process id was reused", function()
  local dead, ed = editor(), editor()
  local stale, live = dead.lua("return vim.v.servername"), ed.lua("return vim.v.servername")
  vim.uv.kill(dead.pid, "sigkill")
  T.wait("killed", function() return vim.fn.jobwait({ dead.id }, 0)[1] ~= -1 end)
  local reused = vim.fs.dirname(stale) .. "/nvim." .. ed.pid .. ".0"
  T.ok(vim.uv.fs_rename(stale, reused))
  T.eq(require("motions.editor").sockets(tostring(ed.pid)), { live })
  vim.fn.delete(reused)
  ed.stop()
end)

T.test("private text never leaves the editor", function()
  local ed = editor(); local c = coach(ed)
  -- Q, V, X, Z, # and K stand for private text, in every place a person can type some.
  ed.type("iQVXZ<Esc>/QVX<CR>:let g:a='QVXZ'<CR>fQtVrXFZTQmQ`Qdi(ciwQVX<Esc>\"Qyw")
  ed.type("jjj")
  T.wait("events", function() return c.lua("return seen[#seen]") == "j" end)
  local text = c.lua("return table.concat(seen, ' ')")
  for _, private in ipairs({ "Q", "V", "X", "Z", "/", ":" }) do T.ok(not text:find(private, 1, true), private .. " leaked: " .. text) end
  T.ok(text:find("f") and text:find("d i"), "commands themselves should be seen: " .. text)
  c.stop(); ed.stop()
end)

T.test("plugin keys, macros and special buffers are ignored", function()
  local ed = editor()
  ed.lua("vim.keymap.set('n', 'j', function() end)")
  local c = coach(ed)
  T.eq(c.lua("return Motions.remapped"), "j")
  ed.type("jjjjjjqakkq@a")
  ed.lua("vim.cmd('new'); vim.bo.buftype = 'nofile'")
  ed.type("llllll")
  vim.wait(150)
  local text = c.lua("return table.concat(seen, ' ')")
  T.ok(not text:find("[jkl]"), text)
  c.stop(); ed.stop()
end)

T.test("strict blocks the 4th repeat; turning it off, or losing the coach, gives every key back", function()
  local ed = editor(); local c = coach(ed)
  c.type("s")
  T.wait("strict", function() return c.lua("return Motions.strict") end)
  ed.type("jjjjjjj"); vim.wait(50)
  T.eq(row(ed), 4)
  ed.type("w5j"); vim.wait(50)
  T.eq(row(ed), 9, "other routes still work")
  c.type("s")
  T.wait("off", function() return not c.lua("return Motions.strict") end)
  ed.type("gg6j" .. ("j"):rep(6)); vim.wait(50)
  T.eq(row(ed), 13)
  c.type("s")
  T.wait("strict again", function() return c.lua("return Motions.strict") end)
  vim.uv.kill(c.pid, "sigkill")
  T.wait("killed", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
  ed.type("ggjjjjjjj"); vim.wait(100)
  T.eq(row(ed), 8, "a killed coach must not keep blocking")
  T.eq(ed.lua("return vim.v.errmsg"), "")
  ed.stop()
end)

T.test("pausing removes the observer; the coach closes when the editor does", function()
  local ed = editor(); local c = coach(ed)
  c.type("p")
  T.wait("paused", function() return c.lua("return Motions.paused") end)
  ed.type("jjjjjj"); vim.wait(120)
  T.eq(c.lua("return #seen"), 0)
  ed.type(":qa!<CR>")
  T.wait("coach exit", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
end)
T.done()
