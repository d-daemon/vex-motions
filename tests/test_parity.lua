-- No Neovim command can break the screen, and help can be read beside it.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge, whole = game.state, game.with_challenge, game.whole

local function new() return with_challenge(make("dot", "goal line", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function text(c) return c.lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)") end
local BREAKS = { "<C-w>c", "<C-w>o", "<C-w>s", "<C-w>v", "<C-w>n", "<C-w>T", "<C-w>H", "<C-w>K", "<C-w>J", "<C-w>r", "<C-w>x", "<C-w>_",
  ":close<CR>", ":only<CR>", ":bd<CR>", ":bw!<CR>", ":%bd!<CR>", ":e! foo<CR>", ":Ex<CR>", ":set nowinfixbuf<CR>:enew<CR>", ":tabnew<CR>",
  ":vnew<CR>", ":copen<CR>", ":ball<CR>", ":resize 1<CR>", "<C-w>s<C-w>c", "<C-w>s<C-w>o" }

T.test("no window or buffer command breaks a challenge", function()
  for _, keys in ipairs(BREAKS) do
    local c = new()
    c.type(keys)
    T.wait("screen back after " .. keys, function() return whole(c) end)
    vim.wait(30)
    T.ok(whole(c), "stays whole after " .. keys)
    T.eq(text(c), { "aa bb", "b", "c" }, keys)
    c.type("<Esc><BS>")
    T.wait("restart after " .. keys, function() return c.lua("return #Motions.keys") == 0 end)
    c.type("dw")
    T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
    c.stop()
  end
end)
T.test("a window command that leaves the text alone keeps your work and your count", function()
  for _, keys in ipairs({ "<C-w>o", "<C-w>s", "<C-w>T", "<C-w>H" }) do
    local c = new()
    c.type("x" .. keys); vim.wait(120)
    T.eq({ text(c)[1], c.lua("return Motions.restarts") }, { "a bb", 0 }, keys)
    T.ok(whole(c), keys)
    c.stop()
  end
end)
T.test("help opens, is readable, and :q closes only it", function()
  local c = new()
  c.type(":help motion.txt<CR>")
  T.wait("help", function() return c.lua("return vim.bo.buftype") == "help" end)
  vim.wait(80)
  c.type("jjjjjjj"); vim.wait(50)
  T.eq(c.lua("return { vim.bo.buftype, vim.fn.line('.') }"), { "help", 8 }, "moves there aren't limited")
  T.ok(not table.concat(c.lua("return Motions.keys")):find("j"), "or counted")
  c.type(":q<CR>")
  T.wait("back", function() return whole(c) end)
  T.eq(text(c), { "aa bb", "b", "c" })
  c.type("dw")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.type(":q<CR>")
  T.wait("quit", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
end)
T.test("the command-line window works", function()
  local c = new()
  c.type(":<C-f>"); vim.wait(100)
  T.eq(c.lua("return vim.fn.getcmdwintype()"), ":")
  c.type("i1delete<Esc><CR>")
  T.wait("closed", function() return whole(c) end)
  T.eq(text(c), { "b", "c" })
  c.stop()
end)
T.done()
