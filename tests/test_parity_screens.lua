-- The screens after a challenge survive window commands too, and half a page stays 6 lines.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge, whole = game.state, game.with_challenge, game.whole

local function new() return with_challenge(make("dot", "goal line", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function text(c) return c.lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)") end

T.test("nor the screens after it", function()
  for _, keys in ipairs({ "<C-w>c", "<C-w>o", "<C-w>T", ":%bd!<CR>", ":e! foo<CR>" }) do
    local c = new()
    c.type("dw")
    T.wait("solved", function() return state(c) == "feedback" end)
    c.type(keys)
    T.wait("feedback back after " .. keys, function() return whole(c) end)
    T.eq({ state(c), text(c), c.lua("return vim.bo.modifiable") }, { "feedback", { "bb", "b", "c" }, false }, keys)
    c.type("<Space>")
    T.wait("next after " .. keys, function() return state(c) == "challenge" and c.lua("return Motions.round.index") == 2 end)
    c.lua("while Motions.state ~= 'summary' do Motions.finish('clean') end")
    c.type(keys)
    vim.wait(100)
    T.ok(game.screen_text(c):find("That's today's practice", 1, true) and game.screen_text(c):find("back ", 1, true), "summary after " .. keys)
    c.type("p")
    T.wait("progress after " .. keys, function() return state(c) == "progress" end)
    c.type(keys); vim.wait(100)
    T.wait("progress still there after " .. keys, function()
      return c.lua("return vim.fn.maparg('p', 'n') ~= '' and #vim.api.nvim_list_wins() == 3")
    end)
    c.type("p")
    T.wait("back after " .. keys, function() return state(c) == "summary" end)
    c.type("<Space>")
    T.wait("another round after " .. keys, function() return state(c) == "challenge" end)
    c.stop()
  end
end)
T.test("Backspace and Tab work from a selection after solving", function()
  for _, keys in ipairs({ "v<BS>", "V<BS>", "<C-v><BS>" }) do
    local c = new()
    c.type("dw")
    T.wait("solved", function() return state(c) == "feedback" end)
    c.type("v<Tab><Esc>"); vim.wait(50)
    T.eq({ state(c), text(c)[1] }, { "feedback", "bb" })
    c.type(keys)
    T.wait("again after " .. keys, function() return state(c) == "challenge" and text(c)[1] == "aa bb" end)
    c.type("dw")
    T.wait("solved again", function() return state(c) == "feedback" end)
    c.type("<Space>")
    T.wait("next", function() return c.lua("return Motions.round.index") == 2 end)
    c.stop()
  end
end)
-- A half-page challenge: 6 lines down, whatever happened to the windows.
local function long()
  local lines = {}
  for i = 1, 30 do lines[i] = "line " .. i end
  return with_challenge({ id = "x", skill = "dot", prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, result = { "never" } })
end
T.test("Ctrl-D still moves 6 lines after a window command, and beside help", function()
  for _, keys in ipairs({ ":help<CR>:q<CR>", "<C-w>s", "<C-w>o", "<C-w>_", ":resize 5<CR>", "<C-w>c", ":help<CR><C-w>j", ":help<CR><C-w>j<BS>" }) do
    local c = long()
    c.type(keys); vim.wait(150)
    c.type("<C-d>"); vim.wait(50)
    T.eq(c.lua("return { vim.api.nvim_get_current_buf() == Motions.buf, vim.fn.line('.'), vim.wo.scroll }"), { true, 7, 6 }, keys)
    c.type("<C-u>"); vim.wait(50)
    T.eq(c.lua("return vim.fn.line('.')"), 1, keys)
    c.stop()
  end
end)
T.test("a small pane still shows some of the text, and a tiny one doesn't break the game", function()
  local HEIGHTS = "return vim.tbl_map(vim.api.nvim_win_get_height, vim.api.nvim_tabpage_list_wins(0))"
  local c = with_challenge(make("dot", "goal line", "▮a\nb\nc\nd\ne\nf\ng\nh", "x", "never"))
  for rows, want in pairs({ [18] = { 4, 6, 5 }, [16] = { 4, 6, 3 }, [14] = { 4, 5, 2 }, [12] = { 4, 3, 2 }, [11] = { 4, 2, 2 } }) do
    c.lua("vim.o.lines = ...", rows); vim.wait(100)
    T.eq(c.lua(HEIGHTS), want, rows .. " rows")
  end
  c.lua("vim.o.lines, vim.o.columns = 14, 30"); vim.wait(100) -- the keys take two lines there
  c.type("<Esc>"); vim.wait(100)
  T.eq(c.lua(HEIGHTS), { 4, 5, 2 })
  c.lua("vim.o.columns = 90 vim.o.lines = 6"); vim.wait(100)
  c.type("<C-w>o"); vim.wait(150)
  T.eq({ c.lua(HEIGHTS), c.lua("return vim.v.errmsg") }, { { 1, 1, 1 }, "" })
  c.lua("vim.o.lines = 34"); vim.wait(100)
  c.type("<Esc>")
  T.wait("whole again", function() return whole(c) end)
  c.stop()
  local out = vim.system({ vim.v.progpath, "--clean", "--headless", "-n", "-i", "NONE", "--cmd", "set lines=5", "-u", "nvim/play.lua",
    "+lua io.stdout:write(vim.v.errmsg, table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), ' '))", "+q", "+lua io.stdout:write('STUCK')", "+qa!" }, { env = { MOTIONS_STATE = require("motions.store").dir() } }):wait(5000)
  T.ok((out.stdout .. out.stderr):find("^Vex Motions needs a taller pane"), out.stdout .. out.stderr)
  T.ok(not out.stdout:find("STUCK"), ":q closes it")
end)
T.test("the goal stays visible in the shortest pane", function()
  local c = with_challenge(make("dot", "goal line", "▮a\nb\nc", "x", "never"))
  local goal = c.lua("return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(vim.fn.win_getid(1)), 2, 3, false)[1]")
  local HEAD = "return vim.api.nvim_win_call(vim.fn.win_getid(1), function() return vim.fn.getline(vim.fn.line('w0'), vim.fn.line('w$')) end)"
  for _, rows in ipairs({ 34, 9, 8, 7, 6, 8, 34 }) do
    c.lua("vim.o.lines = ...", rows); vim.wait(100)
    T.ok(table.concat(c.lua(HEAD), "|"):find(goal, 1, true), rows .. " rows: " .. table.concat(c.lua(HEAD), "|"))
  end
  T.ok(table.concat(c.lua(HEAD), "|"):find("Vex Motions", 1, true), "back at the top")
  c.stop()
end)
T.test("half a page isn't asked again once the pane is too short for it", function()
  local lines = {}
  for i = 1, 40 do lines[i] = (i == 1 and "▮" or i == 7 and "◎" or "") .. "line " .. i end
  for _, keys in ipairs({ { "<BS>" }, { "<Tab>" }, { "<C-d>", "<BS>" } }) do
    local c = with_challenge(make("half_page", "p", table.concat(lines, "\n"), "<C-d>"))
    c.lua("Motions.round.queue[1].skill = 'half_page'")
    if #keys > 1 then c.type(keys[1]); T.wait("solved", function() return state(c) == "feedback" end) end
    c.lua("vim.o.lines = 12"); vim.wait(100)
    c.type(keys[#keys]); vim.wait(150)
    T.eq({ state(c), c.lua("return Motions.round:current().skill ~= 'half_page'") }, { "challenge", true }, table.concat(keys))
    c.stop()
  end
end)
T.test("the footer shows its keys, or the answer, in the shortest pane", function()
  local FOOT = "local w = vim.fn.win_getid(vim.fn.winnr('$')) return vim.api.nvim_win_call(w, function() return table.concat(vim.fn.getline(vim.fn.line('w0'), vim.fn.line('w$')), '|') end)"
  local c = with_challenge(make("dot", "goal line", "▮aa bb", "dw", "bb"))
  c.type("<Tab><Tab>"); vim.wait(100)
  for rows, want in pairs({ [8] = "type:", [9] = "Backspace", [34] = "becomes:" }) do
    c.lua("vim.o.lines = ...", rows); vim.wait(100)
    T.ok(c.lua(FOOT):find(want, 1, true), rows .. " rows: " .. c.lua(FOOT))
  end
  c.lua("vim.o.lines = 8 Motions.finish('clean') while Motions.state ~= 'summary' do Motions.finish('clean') end"); vim.wait(100)
  T.ok(c.lua(FOOT):find("Space another round", 1, true), c.lua(FOOT))
  c.stop()
end)
T.test("Ctrl-D moves 6 lines beside help in the shortest pane it's asked for in", function()
  local lines = {}
  for i = 1, 40 do lines[i] = (i == 1 and "▮" or i == 7 and "◎" or "") .. "line " .. i end
  local c = with_challenge(make("half_page", "p", table.concat(lines, "\n"), "<C-d>"))
  c.lua("vim.o.lines = 16"); vim.wait(100)
  for _, k in ipairs({ ":help<CR>", "<C-w>j", "<C-d>" }) do c.type(k); vim.wait(150) end
  T.eq(state(c), "feedback")
  c.stop()
end)
T.test("Space goes on after a command that solved it and opened help", function()
  local c = new()
  c.type(":exe 'normal! dw' | help<CR>")
  T.wait("solved", function() return state(c) == "feedback" end)
  vim.wait(150)
  c.type("<Space>")
  T.wait("next", function() return state(c) == "challenge" and c.lua("return Motions.round.index") == 2 end)
  c.stop()
end)
T.done()
