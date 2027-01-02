-- Window commands from insert and visual mode, your own window options, and quitting for good.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local with_challenge = game.with_challenge

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never")) end
local function long()
  local lines = {}
  for i = 1, 30 do lines[i] = "line " .. i end
  return with_challenge({ id = "x", skill = "dot", prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, result = { "never" } })
end
local function first(c) return c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, 1, false)[1]") end
-- Waits until the game has put everything back and the cursor is in the text, in this mode.
local function settled(c, mode)
  vim.wait(5000, function()
    return c.lua([[return vim.api.nvim_get_current_buf() == Motions.buf and vim.api.nvim_get_mode().mode == ...
      and #vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative == "" end, vim.api.nvim_list_wins()) == 3]], mode)
  end, 20)
end
local function keys_of(c) return table.concat(c.lua("return Motions.keys")) end

T.test("a window command from insert mode that goes nowhere goes back to inserting", function()
  for _, keys in ipairs({ "<C-w>k", "<C-w>j", "<C-w>w" }) do
    local c = new()
    c.type("ifoo<C-o>" .. keys); vim.wait(150); settled(c, "i")
    c.type("bar<Esc>")
    vim.wait(2000, function() return keys_of(c):find("<Esc>$") ~= nil end, 20) -- a busy machine needs longer
    T.eq({ first(c), keys_of(c) }, { "foobaraa bb", "ifoobar<Esc>" }, keys)
    c.stop()
  end
end)
T.test("a window command that goes nowhere keeps the selection", function()
  for keys, want in pairs({ ["vl<C-w>k"] = { " bb", "vld" }, ["Vj<C-w>j"] = { "c", "Vjd" }, ["<C-v>j<C-w>k"] = { "a bb", "<C-V>jd" } }) do
    local c = new()
    c.type(keys); vim.wait(150); settled(c, keys:sub(1, 1) == "<" and "\22" or keys:sub(1, 1))
    c.type("d")
    vim.wait(2000, function() return keys_of(c):find("d$") ~= nil end, 20)
    T.eq({ first(c), keys_of(c) }, want, keys)
    c.stop()
  end
end)
T.test("quitting everything works from help, whatever was left behind", function()
  for _, steps in ipairs({ { ":vnew<CR>ihello<Esc>", ":help<CR>", ":qa<CR>" }, { ":vnew<CR>ihello<Esc>", ":qa<CR>" }, { ":new<CR>ihello<Esc>", ":q<CR>" } }) do
    local c = new()
    for _, s in ipairs(steps) do c.type(s); vim.wait(120) end
    T.wait("quit after " .. table.concat(steps, " "), function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
  end
end)
T.test("a window command doesn't use up the repeats you're allowed", function()
  for keys, line in pairs({ ["<C-w>jjjj"] = 4, ["fjjjj"] = 4, ["jj:help<CR>:q<CR>jjj"] = 4, ["jjjjj"] = 4, ["/<BS>jjjjj"] = 4, ["/x<Esc>jjjjj"] = 4, ["qjjjjj"] = 4, ["dmjjjjj"] = 4, ["grxjjjjj"] = 4 }) do
    local c = long()
    for part in keys:gsub("<CR>", "<CR>\0"):gsub("<C%-w>j", "<C-w>j\0"):gmatch("%Z+") do c.type(part); vim.wait(120) end
    T.eq(c.lua("return vim.fn.line('.')"), line, keys)
    c.stop()
  end
end)
T.test("your own window options stay, and help moved from a tab has its own", function()
  local get = "return { vim.wo.wrap, vim.wo.number, vim.wo.linebreak }"
  for _, keys in ipairs({ ":help<CR>:q<CR>", "<C-w>s", "<C-w>T", "<C-w>H" }) do
    local c = long()
    c.type(":set wrap linebreak nonumber<CR>"); vim.wait(50)
    c.type(keys); vim.wait(150)
    T.eq(c.lua(get), { true, false, true }, keys)
    c.type("<BS>"); vim.wait(80)
    T.eq(c.lua(get), { false, true, false }, "a new text has the game's, after " .. keys)
    c.stop()
  end
  for _, keys in ipairs({ ":tab help cw<CR>", ":help cw<CR><C-w>T" }) do
    local c = long()
    c.type(keys); vim.wait(200)
    T.eq(c.lua("return { vim.bo.buftype, vim.wo.number, vim.wo.relativenumber }"), { "help", false, false }, keys)
    c.stop()
  end
end)
T.test("the q that does nothing isn't part of the answer, but others are", function()
  for keys, left in pairs({ ["qx"] = "x", ["fqx"] = "fqx", ["gqqx"] = "gqqx", ["iq<Esc>"] = "iq<Esc>", ["ghq<Esc>"] = "ghq<Esc>", ["vqd"] = "vd" }) do
    local c = new()
    c.type(keys); vim.wait(100)
    T.eq(keys_of(c), left, keys)
    c.stop()
  end
end)
T.test("a floating window on the text leaves the screen alone", function()
  local float = ":lua vim.api.nvim_open_win(0, true, { relative = 'editor', row = 1, col = 1, width = 9, height = 3 })<CR>"
  for _, steps in ipairs({ { float, ":q<CR>" }, { float, "<BS>" }, { float, ":fclose<CR>" }, { float, "<C-w>j", ":fclose<CR>" }, { "<C-w>s", float, ":q<CR>" } }) do
    local c, what = new(), table.concat(steps, " ")
    c.type(steps[1]); vim.wait(150)
    T.eq(c.lua("return vim.v.errmsg"), "", what)
    T.ok(game.screen_text(c):find("Vex Motions", 1, true), "the goal stays, " .. what)
    for i = 2, #steps do c.type(steps[i]); vim.wait(150) end
    T.eq(vim.fn.jobwait({ c.id }, 0)[1], -1, "still open after " .. what)
    T.ok(game.whole(c), "whole after " .. what)
    c.stop()
  end
end)
T.test("showing the text in the header or footer's window leaves the screen alone", function()
  for _, keys in ipairs({ ":wincmd k | b %d<CR>", ":wincmd j | b %d<CR>", ":wincmd k | b %d | wincmd j | close<CR>", ":wincmd k | b %d | only<CR>" }) do
    local c = new()
    c.type("x" .. keys:format(c.lua("return Motions.buf"))); vim.wait(200)
    T.eq(c.lua("return vim.v.errmsg"), "", keys)
    T.ok(game.whole(c), "whole after " .. keys .. " " .. vim.inspect(game.layout(c)))
    T.eq({ first(c), c.lua("return Motions.restarts") }, { "a bb", 0 }, keys)
    c.stop()
  end
end)
T.test("closing the text quits, even if a float or the header's window shows it too", function()
  local float = "vim.api.nvim_open_win(Motions.buf, false, { relative = 'editor', row = 1, col = 1, width = 9, height = 3 })"
  for _, keys in ipairs({ ":q<CR>", "ZZ", ":split<CR>:q<CR>" }) do
    local c = new()
    c.lua(float); vim.wait(100)
    for k in keys:gmatch(":[^>]*>") do
      c.type(k); vim.wait(120)
      if k == ":split<CR>" then settled(c, "n") end
    end
    if keys == "ZZ" then c.type(keys) end
    T.wait("quit with " .. keys, function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
  end
  local c = new()
  c.type(":wincmd k | b " .. c.lua("return Motions.buf") .. " | wincmd j | q<CR>")
  T.wait("quit with the text in the header's window", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
end)
T.done()
