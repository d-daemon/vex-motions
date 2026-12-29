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
T.test("every habit points at a real skill", function()
  for _, k in ipairs({ "j", "k", "l", "h", "w", "b", "x", "e" }) do
    T.ok(require("motions.skills").by_id[feed((k .. " "):rep(6)).skill], k)
  end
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
