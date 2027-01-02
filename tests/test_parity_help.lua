-- Help can be opened, moved and returned to in any way without spoiling the challenge.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge, screen = game.state, game.with_challenge, game.layout

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function text(c) return c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, -1, false)") end
T.test("a command from insert mode that loses the text restarts in normal mode", function()
  -- Silent, as Neovim waits 3 seconds after a message before it goes back to insert mode.
  for _, keys in ipairs({ "i<C-o>:bd!<CR>", "i<C-o>:silent %bd!<CR>", "R<C-o>:bd!<CR>" }) do
    local c = new()
    c.type(keys)
    T.wait("restart after " .. keys, function() return c.lua("return Motions.restarts") == 1 end)
    vim.wait(80)
    T.eq({ c.lua("return vim.api.nvim_get_mode().mode"), text(c) }, { "n", { "aa bb", "b", "c" } }, keys)
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.test("the header stays on top and the footer below, however windows move beside help", function()
  for keys, layout in pairs({
    [""] = "col(head help text foot)",
    ["<C-w>j<C-w>H"] = "col(head row(text help) foot)",
    ["<C-w>j<C-w>K"] = "col(head text help foot)",
    ["<C-w>H"] = "col(head row(help text) foot)",
    ["<C-w>K"] = "col(head help text foot)",
    ["<C-w>J"] = "col(head text help foot)",
    ["<C-w>o"] = "col(head help text foot)",
  }) do
    local c = new()
    c.type(":help<CR>"); vim.wait(100)
    c.type(keys); vim.wait(200)
    vim.wait(3000, function() return screen(c).layout == layout end, 20)
    local s = screen(c)
    T.eq({ s.layout, s.head, s.foot }, { layout, { 4, 90 }, { 6, 90 } }, "help, then " .. keys)
    c.type(s.at == "help" and ":q<CR>" or ":helpclose<CR>")
    T.wait("only the game after " .. keys, function() return screen(c).layout == "col(head text foot)" end)
    T.eq(text(c), { "aa bb", "b", "c" }, keys)
    c.stop()
  end
end)
T.test("help in a tab of its own opens beside the text instead", function()
  for _, keys in ipairs({ ":tab help cw<CR>", ":help cw<CR><C-w>T" }) do
    local c = new()
    c.type(keys); vim.wait(200)
    local s = screen(c)
    T.eq({ s.tabs, s.at, s.layout, s.head, s.foot }, { 1, "help", "col(head help text foot)", { 4, 90 }, { 6, 90 } }, keys)
    T.ok(c.lua("return vim.api.nvim_get_current_line()"):find("*cw*", 1, true), "at the same place after " .. keys)
    c.type("<C-]>"); vim.wait(50)
    c.type(":q<CR>")
    T.wait("closed after " .. keys, function() return screen(c).layout == "col(head text foot)" end)
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    T.eq(table.concat(c.lua("return Motions.keys")), "dw", keys)
    c.stop()
  end
end)
T.test("the contents list of a help page stays open and can be used", function()
  local c = new()
  c.type(":help motion.txt<CR>"); vim.wait(100)
  c.type("gO"); vim.wait(200)
  T.eq(c.lua("return vim.fn.win_gettype()"), "loclist")
  local s = screen(c)
  T.eq({ s.head, s.foot }, { { 4, 90 }, { 6, 90 } })
  c.type("jj<CR>"); vim.wait(100)
  T.eq(c.lua("return { vim.bo.buftype, vim.fn.line('.') > 5 }"), { "help", true })
  T.eq({ c.lua("return #Motions.keys"), text(c) }, { 0, { "aa bb", "b", "c" } })
  c.type(":q<CR>")
  T.wait("both closed", function() return screen(c).layout == "col(head text foot)" end)
  c.stop()
end)
T.done()
