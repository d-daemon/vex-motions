-- Keys that arrive before the game has put the screen back, and what a put-back text still knows.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge = game.state, game.with_challenge

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function long()
  local lines = {}
  for i = 1, 30 do lines[i] = "line " .. i end
  return with_challenge({ id = "x", skill = "count", prompt = "p", solution = "9j", lines = lines, cursor = { 1, 0 }, target = { 10, 0 } })
end
-- Compares once it's right, or after 3 seconds: a busy machine may need longer to put the screen back.
local function becomes(look, want, what)
  vim.wait(3000, function() local ok, got = pcall(look); return ok and vim.deep_equal(got, want) end, 20)
  T.eq(look(), want, what)
end
local LOOK = [[local w = vim.fn.win_findbuf(Motions.buf)
  return { #w, vim.api.nvim_buf_get_lines(Motions.buf, 0, 1, false)[1], Motions.restarts, w[1] and vim.api.nvim_win_get_cursor(w[1]) }]]

T.test("a restart or hint right after the text's window moved works", function()
  for _, keys in ipairs({ "<C-w>T<BS>", "<C-w>T<Tab>", "<C-w>s<C-w>j<C-w>c<BS>", "<C-w>s<BS>", ":tab split<CR><BS>" }) do
    local c = new()
    c.type(keys); vim.wait(200)
    T.ok(game.whole(c), "whole after " .. keys)
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.test("a key typed before a lost text is back doesn't leave insert mode on", function()
  for _, keys in ipairs({ "i<C-o>:bd!<CR>x", "R<C-o>:bd!<CR>x" }) do
    local c = new()
    c.type(keys); vim.wait(1500) -- the x is an error, which Neovim shows for a second before anything else
    c.type("ccbb<Esc>jj"); vim.wait(100) -- typed at once: asking for the mode first would hide a late return to insert mode
    T.eq(c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, 1, false)[1]"), "bb", "and insert mode still works after " .. keys)
    c.stop()
  end
end)
T.test("Ctrl-O still goes back after the text's window was put back", function()
  for _, keys in ipairs({ "<C-w>c", ":help<CR><C-w>o", ":set nowinfixbuf<CR>:enew<CR>" }) do
    local c = long()
    c.type("12Gfe" .. keys); vim.wait(200)
    c.type(":silent! helpclose<CR>"); vim.wait(100)
    c.type("G"); vim.wait(50)
    c.type("<C-o>"); vim.wait(50)
    T.eq(c.lua("return vim.api.nvim_win_get_cursor(0)"), { 12, 3 }, keys)
    c.type("<C-o>"); vim.wait(50)
    T.eq(c.lua("return vim.fn.line('.')"), 1, "twice after " .. keys)
    c.stop()
  end
end)
T.test("a solved text keeps its line numbers when it has to be rebuilt", function()
  local c = long()
  c.type("9j")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.type(":bw!<CR>"); vim.wait(200)
  T.eq(c.lua("return { vim.wo.number, vim.wo.relativenumber, vim.fn.line('$') }"), { true, true, 30 })
  c.stop()
end)
T.test("an old search doesn't light up the pages after a round", function()
  local c = new()
  c.lua("while Motions.round.index < #Motions.round.queue do Motions.finish('clean') end"); vim.wait(50)
  c.type("/e<CR>"); vim.wait(50)
  c.lua("Motions.finish('clean')"); vim.wait(50)
  T.eq(state(c), "summary")
  T.eq(c.lua("return vim.v.hlsearch"), 0)
  c.stop()
end)
T.test("closing another window doesn't quit the game, but closing the text does", function()
  for _, keys in ipairs({ ":split | q<CR>", ":vnew | q<CR>", ":split<CR><C-w>j:q<CR>" }) do
    local c = new()
    c.type(keys); vim.wait(250)
    T.ok(vim.fn.jobwait({ c.id }, 0)[1] == -1 and game.whole(c), keys)
    c.stop()
  end
  for _, keys in ipairs({ ":q<CR>", "ZZ", ":qa<CR>", ":split | qa<CR>" }) do
    local c = new()
    c.type(keys)
    T.wait("quit with " .. keys, function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
  end
end)
T.test("a lost text that something shows again, empty, before it's back is still lost", function()
  for _, keys in ipairs({ ":bd!<CR>:wincmd k | b BUF<CR>", ":bd! | b BUF<CR>", ":silent %bd!<CR>:help<CR><C-o><C-w>w", ":bd! | sb BUF<CR>" }) do
    local c = new()
    c.type((keys:gsub("BUF", c.lua("return Motions.buf")))); vim.wait(1300)
    c.type(":silent! helpclose<CR>"); vim.wait(100)
    becomes(function() return { game.whole(c), c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, 1, false)[1]"), c.lua("return Motions.restarts") } end,
      { true, "aa bb", 1 }, keys)
    c.type("<BS>"); vim.wait(60); c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.done()
