-- Smaller promises: every key a screen offers works in every mode, and what cost nothing changes nothing.
local T = dofile("tests/t.lua")
local game, store = dofile("tests/game.lua")(T), require("motions.store")
local make = require("motions.challenges").make
local state, with_challenge = game.state, game.with_challenge

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function long(target)
  local lines = {}
  for i = 1, 30 do lines[i] = "line " .. i end
  return with_challenge({ id = "x", skill = "dot", prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, target = target, result = not target and { "never" } or nil })
end
local function keys_of(c) return table.concat(c.lua("return Motions.keys")) end
local function line(c) return c.lua("return vim.fn.line('.')") end
-- After each of the keys, also waits until Neovim answers, which takes longer on a busy machine.
local function each(c, ...)
  for _, k in ipairs({ ... }) do
    c.type(k); vim.wait(100)
    pcall(vim.rpcrequest, c.id, "nvim_get_mode")
    vim.wait(20)
  end
end

T.test("the summary's keys work when the last placement challenge is skipped from insert mode", function()
  vim.fn.delete(store.dir(), "rf")
  local c = game.start()
  c.type("<Space>")
  T.wait("placement", function() return state(c) == "challenge" end)
  c.lua("while Motions.round.index < #Motions.round.queue do Motions.finish('miss') end"); vim.wait(50)
  c.type("i<C-o><Tab>"); vim.wait(150)
  c.type("p")
  T.wait("progress", function() return state(c) == "progress" end)
  c.stop()
end)
T.test("Space, Enter, q and Ctrl-I work on a solved challenge, selected or rebuilt", function()
  for _, keys in ipairs({ "v<Space>", "V<CR>" }) do
    local c = new()
    c.type("dw")
    T.wait("solved", function() return state(c) == "feedback" end)
    c.type(keys)
    T.wait("next after " .. keys, function() return c.lua("return Motions.round.index") == 2 end)
    c.stop()
  end
  local c = new()
  c.type("dw")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.type("vq")
  T.wait("quit", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end)
  c = long({ 10, 0 })
  c.type("9j")
  T.wait("solved by moving", function() return state(c) == "feedback" end)
  each(c, ":bd!<CR>", "20G", "25G", "<C-o>", "<C-i>")
  T.eq(line(c), 25)
  c.stop()
end)
T.test("Backspace restarts from select mode too", function()
  local c = new()
  each(c, "x", "g<BS>", "<BS>")
  T.eq({ c.lua("return vim.api.nvim_get_mode().mode"), c.lua("return vim.fn.getline(1)"), c.lua("return Motions.restarts") }, { "n", "aa bb", 1 })
  c.stop()
end)
T.test("Ctrl-I still goes forward after the text's window was put back", function()
  for keys, want in pairs({ ["5G10G15G<C-o><C-o>"] = 10, ["5G10G15G<C-o>"] = 15 }) do
    local c = long()
    each(c, keys, "<C-w>c", "<C-i>")
    T.eq(line(c), want, keys)
    c.stop()
  end
end)
T.test("q: opens the command-line window where q records, and :q closes only that", function()
  local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc", { record = true }))
  each(c, "q:")
  T.eq(c.lua("return vim.fn.getcmdwintype()"), ":")
  each(c, ":q<CR>")
  T.ok(vim.fn.jobwait({ c.id }, 0)[1] == -1 and game.whole(c), "still open")
  c.type("dw")
  T.wait("solved", function() return state(c) == "feedback" end)
  T.eq(keys_of(c), "dw")
  c.stop()
end)
T.test("a command run from the command-line window is what's recorded", function()
  local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never"))
  each(c, ":", "<C-f>", "i2d<Esc>", "<CR>")
  T.eq({ keys_of(c), c.lua("return vim.fn.line('$')") }, { ":2d<CR>", 2 })
  each(c, ":", "<C-f>", "ihelp nosuch<Esc>", "<CR>")
  T.eq(keys_of(c), ":2d<CR>", "but not a lookup")
  c.stop()
end)
T.test("your own q works", function()
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  store.save("keymaps.json", { n = { q = "w" }, o = {}, i = {} })
  store.save("progress.json", { skills = all, placed = true, settings = { my_keys = true } })
  local c = game.start()
  c.lua("Motions.round.queue[1] = { skill = 'words', challenge = ... }", make("words", "p", "▮aa bb", "w", "never"))
  each(c, "<BS>", "q")
  T.eq({ c.lua("return vim.fn.col('.')"), keys_of(c) }, { 4, "q" })
  each(c, "<BS>", "i<C-o>q", "<Esc>")
  T.eq(keys_of(c), "i<C-O>q<Esc>", "from insert mode too")
  c.stop()
  vim.fn.delete(store.dir(), "rf")
end)
T.test("a lookup doesn't give you more repeats", function()
  for _, steps in ipairs({ { "jjj", "<C-w>j", "jj" }, { "jjj", ":help<CR>", ":q<CR>", "jj" }, { "jjj", ":", "<C-f>", "<C-c>", "<Esc>", "jj" }, { "jjj", "K", "jj" } }) do
    local c = long()
    c.lua("vim.o.keywordprg = ':help'; vim.api.nvim_buf_set_lines(Motions.buf, 0, -1, false, vim.fn['repeat']({ 'nosuchthing' }, 9))")
    each(c, unpack(steps))
    T.eq({ line(c), keys_of(c) }, { 4, "jjj" }, table.concat(steps, " "))
    c.stop()
  end
end)
T.test("K that finds nothing for a selection leaves the rest of it", function()
  local c = long()
  each(c, "vjj", "K", "<Esc>", "d")
  T.eq(keys_of(c), "vjj<Esc>d")
  c.stop()
end)
T.test("q quits a solved challenge at once", function()
  local c = new()
  c.type("dw")
  T.wait("solved", function() return state(c) == "feedback" end)
  c.type("q")
  T.wait("quit", function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end, 500)
end)
T.test("K that finds nothing from insert mode isn't part of the answer", function()
  local c = long()
  c.lua("vim.o.keywordprg = ':help'; vim.api.nvim_buf_set_lines(Motions.buf, 0, 1, false, { 'nosuchthing' })")
  each(c, "i<C-o>K", "<Esc>", "x")
  T.eq(keys_of(c), "i<Esc>x")
  c.stop()
end)
T.test("a goal that names only a line is reached in any column", function()
  local lines = {}
  for i = 1, 30 do lines[i] = "line " .. i end
  for skill, case in pairs({ file_ends = { 30, "wG" }, half_page = { 7, "w<C-d>" }, count = { 7, "w6j" } }) do
    local c = with_challenge({ id = "x", skill = skill, prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, target = { case[1], 0 } })
    c.lua("Motions.round.queue[1].skill = ...", skill)
    c.type(case[2]); vim.wait(120)
    T.eq({ line(c), state(c) }, { case[1], skill == "count" and "challenge" or "feedback" }, skill)
    c.stop()
  end
end)
T.test("a cancelled command-line window adds nothing, and takes nothing else away", function()
  for _, steps in ipairs({ { ":", "<C-f>", "<C-c>", "<Esc>" }, { ":", "<C-f>", "<C-c>", "<C-c>" }, { ":", "<C-f>", "ifoo<Esc>", "<C-c>", "<Esc>" } }) do
    local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never"))
    each(c, "l", unpack(steps)); each(c, "x")
    T.eq(keys_of(c), "lx", table.concat(steps, " "))
    c.stop()
  end
  local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never"))
  each(c, ":", "<C-f>", ":q<CR>", "l", ":set<Esc>")
  T.eq(keys_of(c), "l:set<Esc>", "a command cancelled later still counts")
  c.stop()
end)
T.test("keypad keys count as what they type", function()
  for keys, want in pairs({ ["<k6>j"] = { 7, "6j", "count" }, ["<k1><k2>G"] = { 12, "12G", "file_ends" }, ["<kPlus>"] = { 2, "+", "line_above" }, ["<kDown><kDown><kDown><kDown><kDown>"] = { 4, "<Down><Down><Down>" } }) do
    local c = long()
    each(c, keys)
    T.eq({ line(c), keys_of(c) }, { want[1], want[2] }, keys)
    if want[3] then T.ok(c.lua("return require('motions.credit').used(..., Motions.typed)", want[3]), keys) end
    c.stop()
  end
end)
T.test("the command-line window can be cancelled on the welcome screen", function()
  vim.fn.delete(store.dir(), "rf")
  local c = game.start()
  vim.wait(100)
  each(c, ":", "<C-f>", "<C-c>", "<Esc>")
  T.eq(c.lua("return vim.v.errmsg .. vim.fn.execute('messages')"), "")
  c.stop()
end)
T.test("your own mapping of a keypad key wins over what it stands for", function()
  local all, lines = {}, {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  for i = 1, 40 do lines[i] = "line " .. i end
  store.save("keymaps.json", { n = { ["<kDown>"] = "<C-D>" }, o = {}, i = {} })
  store.save("progress.json", { skills = all, placed = true, settings = { my_keys = true } })
  local c = game.start()
  c.lua("Motions.round.queue[1] = { skill = 'half_page', challenge = ... }", { id = "x", skill = "half_page", prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, result = { "never" } })
  each(c, "<BS>", "<kDown><kDown><kDown><kDown>")
  T.eq({ line(c), keys_of(c), c.lua("return require('motions.credit').used('half_page', Motions.typed, { n = { ['<kDown>'] = '<C-D>' }, o = {}, i = {} }) and true or false") },
    { 25, ("<kDown>"):rep(4), true })
  c.stop()
  vim.fn.delete(store.dir(), "rf")
end)
T.test("your own mapping of a key doesn't apply to its keypad twin", function()
  local all, lines, maps = {}, {}, { n = { ["-"] = "$", ["<Down>"] = "$" }, o = {}, i = {} }
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  for i = 1, 40 do lines[i] = "line " .. i end
  store.save("keymaps.json", maps)
  store.save("progress.json", { skills = all, placed = true, settings = { my_keys = true } })
  local c = game.start()
  c.lua("Motions.round.queue[1] = { skill = 'dot', challenge = ... }", { id = "x", skill = "dot", prompt = "p", solution = "x", lines = lines, cursor = { 1, 0 }, result = { "never" } })
  local USED = "local m, u = ..., require('motions.credit').used return { u('line_ends', Motions.typed, m) and true or false, u('line_above', Motions.typed, m) and true or false }"
  each(c, "<BS>", "j<kMinus>")
  T.eq(c.lua(USED, maps), { false, true })
  each(c, "<BS>", "-")
  T.eq(c.lua(USED, maps), { true, false })
  each(c, "<BS>", "<kDown><kDown><kDown><kDown><kDown>")
  T.eq(line(c), 4)
  c.stop()
  vim.fn.delete(store.dir(), "rf")
end)
T.test("what came before a search stays when it's finished in the command-line window", function()
  for _, case in ipairs({ { { "d/", "<C-f>", "ib<Esc>", "<CR>", "w" }, "a b c d" }, { { "2/", "<C-f>", "i <Esc>", "<CR>" }, "a b c d" } }) do
    local c = with_challenge(make("dot", "p", "▮a b c d", "dw", "never"))
    each(c, unpack(case[1]))
    local cut = c.lua("return vim.fn.getline(1)") ~= case[2] -- from 0.13, the window cancels the operator
    local used = c.lua("return require('motions.credit').used('delete', Motions.typed) and true or false")
    T.ok(cut == (keys_of(c):sub(1, 1) == "d"), keys_of(c) .. (cut and " cut" or " didn't cut"))
    T.eq(used, cut, "d/ is d + motion, unless it was cancelled")
    c.stop()
  end
  local c = with_challenge(make("dot", "p", "▮a b c d", "dw", "never"))
  each(c, "d/", "<C-f>", "ib<Esc>", ":q<CR>", "2/", "<C-f>", "<C-c>", "<Esc>", "x")
  T.eq(keys_of(c), "x", "and goes when it's cancelled")
  each(c, "<BS>", "d/", "<C-f>", "ib<Esc>", "<C-c>", "<Esc>", "x")
  T.eq(keys_of(c), "x", "also from the command line")
  each(c, "<BS>", "/", "<C-f>", "ib<Esc>", "<C-c>", "<CR>")
  T.eq({ keys_of(c), c.lua("return require('motions.credit').used('search', Motions.typed)") }, { "/<CR>", true }, "a search run from there counts")
  c.stop()
end)
T.test("your own q doesn't quit a solved challenge, and doesn't keep recording", function()
  local all, maps = {}, { n = { q = "b", Q = "q" }, o = {}, i = {} }
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  store.save("keymaps.json", maps)
  store.save("progress.json", { skills = all, placed = true, settings = { my_keys = true } })
  local c = game.start()
  local function load(ch) c.lua("Motions.round.queue[1] = { skill = 'words', challenge = ... }", ch); each(c, "<BS>") end
  load(make("words", "p", "◎aa ▮bb cc", "b"))
  each(c, "Qa", "Qf", "w")
  T.eq(c.lua("return require('motions.credit').used('words', Motions.typed, ...)", maps), true, "w isn't the argument of f")
  each(c, "<BS>", "qq")
  each(c, "vq", "<Esc>")
  T.ok(vim.fn.jobwait({ c.id }, 0)[1] == -1 and state(c) == "feedback", "still open")
  T.ok(game.screen_text(c):find(":q quit", 1, true), "the footer says how to quit")
  c.stop()
  vim.fn.delete(store.dir(), "rf")
end)
local function shown_last_line(c)
  return c.lua("local w = vim.fn.win_getid(vim.fn.winnr('$')) local b = vim.api.nvim_win_get_buf(w) return vim.api.nvim_buf_line_count(b) <= vim.api.nvim_win_get_height(w) and vim.api.nvim_buf_get_lines(b, -2, -1, false)[1]:find('Backspace') ~= nil")
end
T.test("Ctrl-D moves 6 lines on a small screen, and isn't asked for on a smaller one", function()
  local lines = {}
  for i = 1, 40 do lines[i] = (i == 1 and "▮" or i == 7 and "◎" or "") .. "line " .. i end
  for _, rows in ipairs({ 16, 18, 24 }) do
    local c = with_challenge(make("half_page", "p", table.concat(lines, "\n"), "<C-d>"))
    c.lua("vim.o.lines = ...", rows); vim.wait(100)
    each(c, "<BS>", "<C-d>")
    T.eq(state(c), "feedback", rows .. " rows")
    T.ok(shown_last_line(c), "the footer's keys are visible at " .. rows .. " rows once it's solved")
    each(c, "<BS>", "jjjj")
    T.ok(shown_last_line(c), "and beside a note")
    c.lua("Motions.finish('clean')"); vim.wait(100)
    if rows == 18 then T.eq(c.lua("return vim.api.nvim_win_get_height(vim.fn.win_getid(vim.fn.winnr('$')))"), 6, "the footer grows back") end
    c.stop()
  end
  store.save("progress.json", { skills = { file_ends = { box = 3, due = 200, seen = 1 }, half_page = { box = 2, due = 1, seen = 1 } }, placed = true })
  local ASKED = "for _, e in ipairs(Motions.round.queue) do if e.skill == 'half_page' then return true end end return false"
  local c = game.start()
  T.eq(c.lua(ASKED), true)
  c.lua("while Motions.state ~= 'summary' do Motions.finish('clean') end Motions.progress.skills.half_page.due = 1 vim.o.lines = 15"); vim.wait(100)
  c.type("<Space>"); T.wait("next round", function() return state(c) == "challenge" end)
  T.eq(c.lua(ASKED), false)
  -- Nor when the pane shrinks during the round.
  local ch = make("half_page", "p", table.concat(lines, "\n"), "<C-d>")
  c.lua("local q, i = Motions.round.queue, Motions.round.index q[i + 1], q[i + 2] = { skill = 'half_page', challenge = ... }, { skill = 'words', challenge = q[i].challenge } for n = #q, i + 3, -1 do q[n] = nil end Motions.finish('clean')", ch); vim.wait(100)
  T.eq(c.lua("return Motions.round:current().skill"), "words")
  c.lua("local q, i = Motions.round.queue, Motions.round.index q[i + 1] = { skill = 'half_page', challenge = ... } Motions.finish('clean')", ch); vim.wait(100)
  T.eq(state(c), "summary")
  c.stop()
end)
T.done()
