-- Your work on a text survives whatever happens to its window.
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

T.test("closing the text's window keeps your edits, your place and your grade", function()
  for _, keys in ipairs({ ":help<CR><C-w>o", ":help<CR>:only<CR>", "<C-w>c", ":close<CR>", ":set nowinfixbuf<CR>:enew<CR>", ":tabnew<CR>:tabonly<CR>" }) do
    local c = new()
    c.type("xjl" .. keys); vim.wait(200)
    becomes(function() return c.lua(LOOK) end, { 1, "a bb", 0, { 2, 0 } }, keys)
    c.type(":helpclose<CR>"); vim.wait(100)
    c.type("u"); vim.wait(50)
    T.eq(c.lua("return vim.api.nvim_get_current_line() .. vim.fn.getline(1)"), "aa bbaa bb", "undo still works after " .. keys)
    c.stop()
  end
end)
T.test("the cursor stays in its column when the text's window is put back", function()
  for _, keys in ipairs({ ":help<CR><C-w>o", "<C-w>c", ":bd<CR>", ":set nowinfixbuf<CR>:enew<CR>", "<C-w>T", "<C-w>s", ":silent %bd!<CR>" }) do
    local c = new()
    c.type("$" .. keys); vim.wait(150)
    -- Where the text itself is lost, it starts again.
    becomes(function() return c.lua(LOOK)[4] end, { 1, keys:find("bd") and 0 or 4 }, keys)
    c.stop()
  end
end)
T.test("the text's window looks the same afterwards", function()
  local get = "local o = vim.wo[vim.fn.win_findbuf(Motions.buf)[1]] return { o.number, o.relativenumber, o.wrap, o.winfixbuf, o.winfixheight, o.scroll, o.winhighlight, o.list, o.signcolumn, o.linebreak }"
  for _, keys in ipairs({ "<C-w>c", ":help<CR><C-w>o", "<C-w>T", "<C-w>s<C-w>j<C-w>c", "<C-w>s" }) do
    local c = long()
    local before = c.lua(get)
    c.type(keys); vim.wait(200)
    becomes(function() return c.lua(get) end, before, keys)
    c.stop()
  end
end)
T.test("nothing replaces the text after its window changed", function()
  for _, keys in ipairs({ "<C-w>T", "<C-w>s", "<C-w>s<C-w>j<C-w>c", "<C-w>c" }) do
    local c = new()
    c.type("x" .. keys); vim.wait(150)
    c.type(":enew<CR>"); vim.wait(150)
    becomes(function() return c.lua(LOOK) end, { 1, "a bb", 0, { 1, 0 } }, keys)
    c.stop()
  end
end)
T.test("keys right after a split count, move the cursor and can't repeat", function()
  local c = new()
  c.lua("Motions.round.queue[1].skill = 'delete'")
  c.type("<C-w>sdw")
  T.wait("solved", function() return state(c) == "feedback" end)
  T.ok(table.concat(c.lua("return Motions.keys")):find("dw$"), "recorded")
  c.stop()
  c = long()
  c.type("<C-w>s9j")
  T.wait("solved by moving", function() return state(c) == "feedback" end)
  c.stop()
  c = long()
  c.type("<C-w>sjjjjjj"); vim.wait(150)
  becomes(function() return c.lua("return vim.fn.line('.')") end, 4)
  c.stop()
end)
T.test("old texts are gone for good", function()
  local c = new()
  for _ = 1, 3 do c.type("x<BS>"); vim.wait(50) end
  T.eq(c.lua([[return #vim.tbl_filter(function(b) return vim.api.nvim_buf_get_lines(b, 0, -1, false)[2] == "b" end, vim.api.nvim_list_bufs())]]), 1)
  c.stop()
end)
T.done()
