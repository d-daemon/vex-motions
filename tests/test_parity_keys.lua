-- Keys do in the game what they do in Neovim, apart from the ones the game takes for itself.
local T = dofile("tests/t.lua")
local game, child = dofile("tests/game.lua")(T), dofile("tests/child.lua")
local make = require("motions.challenges").make
local with_challenge = game.with_challenge

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function text(c) return c.lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)") end

T.test("keys do what they do in Neovim", function()
  local lines = { "  foo(bar, baz) end", "", "one two  three", "  x = 'a b c'", "last (line) here" }
  local off = {}
  local LOOK = [[return { vim.api.nvim_buf_get_lines(0, 0, -1, false), vim.api.nvim_win_get_cursor(0), vim.api.nvim_get_mode().mode, vim.fn.getreg('"') }]]
  local c = with_challenge({ id = "x", skill = "dot", prompt = "p", solution = "x", lines = lines, cursor = { 1, 5 }, result = { "never" } })
  local plain = child(T, { "--clean", "--cmd", "set lines=34 columns=90" })
  for _, keys in ipairs({ "G", "gg", "3G", "4Ggg", "Gkk", "jjdd", "wdwu", "wdwu<C-r>", "ci(x<Esc>", "2jcwz<Esc>w.", "G<C-o>", "G<C-o><C-i>",
    "GmaggG`a", "/on<CR>n", "*", "Vjd", "v$hy", "<C-v>jjI#<Esc>", "yyGp", "yiwGP", "J", "~~~", ">>", ">j", "<lt><lt>", "d<BS>", "fbdT(", "f,;",
    "jjwd}", "rZ", "Rab<BS><Esc>", "gUiw", "guu", "xp", "ddp", "A;<Esc>", "I;<Esc>", "ox<Esc>", "Ox<Esc>", "ix<C-o>0y<Esc>", "ione two<C-w><Esc>",
    "vl<Esc>gvd", "viwd", "vi(d", "%x", "gcc", "gcj", ":2d<CR>", ":%s/o/0/g<CR>", ":2,3m0<CR>", "5|", "gJ", "g~~", "yl3p", "H", "L", "M", "zfj", "ghx<Esc>",
    "<C-a>", "ea!<Esc>b", "3x", "2wD", "wC.<Esc>", "S.<Esc>", "s.<Esc>", "``", "gi.<Esc>", "Gi<C-c>", "g;", "<C-w>w", "Q" }) do
    plain.lua([[vim.cmd("enew!"); vim.bo.shiftwidth = 2; vim.bo.expandtab = true
      vim.bo.undolevels = -1; vim.api.nvim_buf_set_lines(0, 0, -1, false, ...); vim.bo.undolevels = 1000
      vim.cmd("clearjumps"); vim.fn.setreg('"', ''); vim.api.nvim_win_set_cursor(0, { 1, 5 })]], lines)
    c.type("<BS>"); vim.wait(20)
    c.lua([[vim.fn.setreg('"', '')]])
    c.type(keys); plain.type(keys)
    local got, want
    local same = vim.wait(1000, function()
      got, want = c.lua(LOOK), plain.lua(LOOK)
      return vim.deep_equal(got, want)
    end, 15)
    vim.wait(10)
    if not same then off[#off + 1] = { keys, got = got, want = want } end
    c.type("<Esc><Esc>"); plain.type("<Esc><Esc>")
  end
  c.stop(); plain.stop()
  T.eq(off, {}, "these keys differ")
end)
T.test("a finished search doesn't light up the next text", function()
  local c = new()
  c.type("/b<CR>"); vim.wait(50)
  T.eq(c.lua("return { vim.o.hlsearch, vim.v.hlsearch }"), { true, 1 })
  c.type("<BS>")
  T.wait("cleared", function() return c.lua("return vim.v.hlsearch") == 0 end)
  c.stop()
end)
T.test("Backspace after Ctrl-O in insert mode ends in normal mode", function()
  local c = new()
  c.type("i<C-o><BS>"); vim.wait(80)
  T.eq({ c.lua("return vim.api.nvim_get_mode().mode"), text(c)[1] }, { "n", "aa bb" })
  c.stop()
end)
T.test("waits for the rest of a mapping as Neovim does, but not as long with your own", function()
  local store = require("motions.store")
  local c = game.start()
  T.eq(c.lua("return vim.o.timeoutlen"), 1000)
  c.stop()
  store.save("keymaps.json", { n = {}, o = {}, i = { jk = "<Esc>" } })
  store.save("progress.json", { skills = {}, placed = true, settings = { my_keys = true } })
  c = game.start()
  T.eq(c.lua("return vim.o.timeoutlen"), 300)
  c.stop()
  vim.fn.delete(store.dir(), "rf")
end)
T.done()
