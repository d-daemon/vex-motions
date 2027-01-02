-- Looking something up never costs you anything, on any size of screen, whether or not it finds something.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge = game.state, game.with_challenge

local function new()
  local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc"))
  c.lua("Motions.round.queue[1].skill = 'delete'")
  return c
end
local HEIGHTS = [[local o = {}
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local b = vim.api.nvim_win_get_buf(w)
    local all = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), " ")
    local name = b == Motions.buf and "text" or vim.bo[b].buftype == "help" and "help" or all:find("Vex Motions", 1, true) and "head" or all:find("Backspace", 1, true) and "foot" or "list"
    o[name] = vim.api.nvim_win_get_height(w)
  end
  return o]]

T.test("a lookup that fails, is cancelled or is closed from the text isn't part of the answer", function()
  for _, steps in ipairs({ { ":help<CR>", "<C-w>j", ":helpclose<CR>" }, { ":help<CR>", "<C-w>j", ":only<CR>" }, { ":help<CR>", "<C-w>j", "<C-w>o" },
    { ":help nosuchthing<CR>" }, { ":3help dw<CR>" }, { ":help dw<Esc>" }, { ":help dw", "<C-c>" }, { ":vert h nosuchthing<CR>" }, { "v:<C-u>help nosuchthing<CR>" },
    { ":helpclose<CR>" }, { ":Man nosuchthing<CR>" } }) do
    local keys, c = table.concat(steps, " "), new()
    for _, k in ipairs(steps) do c.type(k); vim.wait(100) end
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    T.eq({ c.lua("return Motions.outcome"), table.concat(c.lua("return Motions.keys")) }, { "clean", "dw" }, keys)
    c.stop()
  end
end)
T.test("K that finds nothing isn't part of the answer either, but fK is", function()
  local c = new()
  c.lua("vim.o.keywordprg = ':help'; vim.api.nvim_buf_set_lines(Motions.buf, 0, 1, false, { 'nosuchthing K' })")
  c.type("K"); vim.wait(100)
  c.type("fKl"); vim.wait(50)
  T.eq(table.concat(c.lua("return Motions.keys")), "fKl")
  c.stop()
end)
T.test("other commands still count", function()
  local c = new()
  c.type(":2d<CR>:nohelp<CR>"); vim.wait(80)
  T.eq(table.concat(c.lua("return Motions.keys")), ":2d<CR>:nohelp<CR>")
  c.stop()
end)
T.test("on a small screen, help leaves room for the goal and half a page of text", function()
  for _, lines in ipairs({ 24, 25, 28 }) do
    for _, keys in ipairs({ ":help<CR>", ":vert help<CR>", ":help<CR>gO" }) do
      local c = new()
      c.lua("vim.o.lines = ...", lines); vim.wait(50)
      c.type(keys); vim.wait(200)
      local h, what = c.lua(HEIGHTS), keys .. " with " .. lines .. " lines"
      T.eq({ h.head, h.foot }, { 4, 6 }, what)
      T.ok(h.text >= 6 and h.help >= 1, what .. ": " .. vim.inspect(h))
      c.stop()
    end
  end
  local c = new()
  c.lua("vim.o.lines = 18"); vim.wait(50)
  c.type(":help<CR>"); vim.wait(200)
  local h = c.lua(HEIGHTS)
  T.ok(h.head == 4 and h.text >= 3 and h.foot >= 2, "18 lines: " .. vim.inspect(h))
  c.stop()
end)
T.test("insert mode in a window the game closes doesn't carry over to the text", function()
  for _, keys in ipairs({ ":vnew<CR>i", ":vnew | startinsert<CR>", ":new<CR>R", ":split | terminal<CR>i" }) do
    local c = new()
    c.type(keys); vim.wait(200)
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.test("any number of help windows leaves the game's screen in place, however small it is", function()
  local tabs, splits = ("x"):rep(14):gsub("x", ":tab help<CR>"), ":help<CR>" .. ("x"):rep(9):gsub("x", ":split<CR>")
  for _, case in ipairs({ { 24, tabs }, { 16, tabs }, { 16, ":tab help|tab help|tab help|tab help|tab help|tab help|tab help<CR>" },
    { 16, splits .. "<C-w>K" }, { 16, splits .. "<C-w>j<C-w>c" }, { 12, splits .. "<C-w>o" }, { 16, splits .. "<C-w>b<C-w>c" } }) do
    local c = new()
    c.lua("vim.o.lines = ...", case[1]); vim.wait(50)
    for k in case[2]:gmatch(":[^>]*>") do c.type(k); vim.wait(15) end
    local rest = case[2]:match("<C%-w>.*$")
    if rest then for k in rest:gmatch("<C%-w>.") do c.type(k); vim.wait(60) end end
    vim.wait(150)
    local what = case[1] .. " lines, " .. case[2]:sub(-60)
    local e = c.lua("return vim.v.errmsg")
    T.ok(not e:find("ui.lua"), what .. ": " .. e:sub(1, 200))
    local s = game.layout(c)
    T.ok(s.tabs == 1 and s.head and s.foot and s.layout:find("^col%(head .*text.* foot%)$"), what .. ": " .. vim.inspect(s))
    for _ = 1, 12 do c.type(":silent! helpclose<CR>"); vim.wait(10) end
    c.type("<Esc><BS>"); vim.wait(100); c.type("dw")
    T.wait("solved after " .. what, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.test("help from another tab takes the place of the help already open", function()
  local c = new()
  c.type(":help<CR>"); vim.wait(100)
  c.type(":tab help cw<CR>"); vim.wait(200)
  local s = game.layout(c)
  T.eq({ s.layout, s.at }, { "col(head help text foot)", "help" })
  T.ok(c.lua("return vim.api.nvim_get_current_line()"):find("*cw*", 1, true), "at the page asked for")
  c.stop()
end)
T.done()
