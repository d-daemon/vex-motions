-- Which keys count as using a skill. Keys are really typed, and recorded as the game records them.
local T = dofile("tests/t.lua")
local challenges, judge = require("motions.challenges"), require("motions.judge")
local credit, skills = require("motions.credit"), require("motions.skills")
local keymaps = require("motions.keymaps")

local events
vim.on_key(function(_, typed)
  if events and typed and typed ~= "" then
    events[#events + 1] = { key = vim.fn.keytrans(typed), mode = vim.api.nvim_get_mode().mode }
  end
end)
-- Returns whether the goal was reached, and whether the skill's own keys were used.
local function play(ch, keys, maps)
  vim.cmd("enew!")
  judge.setup(0, 0, ch)
  events = {}
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, true, true), "tx", false)
  local typed = events
  events = nil
  return judge.reached(0, 0, ch), credit.used(ch.skill, typed, maps)
end
local function find(skill, solution)
  for _, ch in ipairs(challenges.for_skill(skill)) do if ch.solution == solution then return ch end end
  error("no challenge " .. skill .. " " .. solution)
end

T.test("every skill has a rule", function()
  for _, s in ipairs(skills.list) do T.ok(credit.RULES[s.id], s.id) end
end)
T.test("every written solution uses its own skill", function()
  for _, ch in ipairs(challenges.all) do T.eq({ play(ch, ch.solution) }, { true, true }, ch.id .. " " .. ch.solution) end
end)
T.test("other routes reach the goal without using the skill", function()
  for _, c in ipairs({
    { "search", "/needle<CR>", "7w" }, { "find", "f.", "w" }, { "count", "4w", "wwww" }, { "paragraph", "}", "4j" },
    { "count", "6j", "8G" }, { "hjkl", "jj", "G" }, { "hjkl", "l", "<Right>" }, { "words", "e", "8l" },
    { "delete", "dw", "daw" }, { "delete", "dw", "vwhd" }, { "change", "cwblue<Esc>", "ciwblue<Esc>" },
    { "to_end", "D", "d$" }, { "lines", "dd", "Vd" }, { "insert_ends", "A;<Esc>", "$a;<Esc>" },
    { "find_repeat", "f,;;", "3f," }, { "around_word", "daw", "bdw" }, { "star", "*", "G$b" },
    { "half_page", "<C-d>", "6j" }, { "dot", "dd..", "3dd" }, { "find_operator", "dt,", "dw" },
    { "file_ends", "gg", "26k" }, { "line_above", "-", "k^" },
    { "visual_char", "viwd", "diw" }, { "visual_char", "viwd", "viw<Esc>diw" }, { "visual_line", "V2jd", "3dd" },
    { "visual_line", "V2jd", "v2j$d" }, { "visual_block", "<C-v>jjI#<Esc>", "I#<Esc>j.j." },
    { "undo", "u", "Obeta<Esc>" }, { "redo", "<C-r>", "dd" }, { "replace", "ra", "sa<Esc>" }, { "join", "J", "A two<Esc>jdd" },
    { "case", "~", "rH" }, { "indent", ">>", "I  <Esc>" }, { "indent_motion", ">j", ">>j." },
    { "paragraph_object", "dap", "kd2j" }, { "tag_object", "cithi<Esc>", "T>ct<lt>hi<Esc>" }, { "bracket_object", "di[", "T[dt]" },
    { "marks", "maGA;<Esc>`adw", "GA;<Esc>gg0wdw" }, { "macro", "qaA;<Esc>jq3@a", "A;<Esc>j.j.j." },
    { "macro", "qaA;<Esc>jq3@a", "qaA;<Esc>qj.j.j." }, { "open_line", "otwo<Esc>", "A<CR>two<Esc>" },
  }) do
    T.eq({ play(find(c[1], c[2]), c[3]) }, { true, false }, c[1] .. " with " .. c[3])
  end
end)
T.test("variations on a skill's own keys count", function()
  for _, c in ipairs({
    { "hjkl", "jj", "2j" }, { "words", "ww", "2w" }, { "search", "/cat<CR>nn", "/cat three<CR>" },
    { "search", "/bug<CR>N", "?bug<CR>" }, { "delete", "d2w", "2dw" }, { "inner_pair", "di(", "dib" },
    { "yank", "yiw$p", '"ayiw$"ap' }, { "count", "4w", "2w2w" }, { "visual_char", "viwd", "viwx" }, { "indent_motion", ">j", ">+" }, { "marks", "maGA;<Esc>`adw", "mxGA;<Esc>`xdw" },
    { "macro", "qaA;<Esc>jq3@a", "qbA;<Esc>jq@b@@@@" }, { "inner_pair", "di(", "di)" }, { "visual_line", "V2jd", "Vjjx" },
    { "visual_block", "<C-v>jjI#<Esc>", "<C-v>2jI#<Esc>" },
  }) do
    T.eq({ play(find(c[1], c[2]), c[3]) }, { true, true }, c[1] .. " with " .. c[3])
  end
end)
T.test("reads visual mode, shifts and recordings", function()
  local function read(keys, lines)
    vim.cmd("enew!")
    judge.setup(0, 0, { lines = lines or { "one two", "three", "four" }, cursor = { 1, 0 } })
    events = {}
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, true, true), "tx", false)
    local typed = events
    events = nil
    return vim.tbl_map(function(c) return ("%s%s%s%s"):format(c.count or "", c.op or "", c.key, c.visual and " in " .. vim.fn.keytrans(c.visual) or "") end,
      credit.commands(typed))
  end
  T.eq(read("qaA;<Esc>jq2@a"), { "q", "A", "j", "q", "2@" })
  T.eq(read("ved"), { "v", "e in v", "d in v" })
  T.eq(read("Vjd"), { "V", "j in V", "d in V" })
  T.eq(read("<C-v>jI#<Esc>"), { "<C-V>", "j in <C-V>", "I in <C-V>" })
  T.eq(read("raw"), { "r", "w" }); T.eq(read("ver*w"), { "v", "e in v", "r in v", "w" })
  T.eq(read(">><lt><lt>>j"), { ">line", "<lt>line", ">j" })
end)
T.test("typed text, arguments and cancelled commands don't count", function()
  T.eq({ play(find("hjkl", "l"), "fd") }, { true, false })
  T.eq({ play(find("dot", "A;<Esc>j."), "A;<Esc>jA;<Esc>") }, { true, false })
  T.eq({ play(find("find", "f."), "/.<Esc>w") }, { true, false })
  T.eq({ play(find("search", "/needle<CR>"), "/x<Esc>7w") }, { true, false })
  T.eq({ play(find("delete", "dw"), "d<Esc>daw") }, { true, false })
end)
T.test("your own mappings count as the keys they stand for", function()
  local maps = { n = { n = "j", H = "^", gw = "w", w = "gj" }, o = { l = "i", L = "$" }, i = { jk = "<Esc>" } }
  keymaps.apply(maps)
  T.eq({ play(find("hjkl", "jj"), "nn", maps) }, { true, true })
  T.eq({ play(find("words", "ww"), "gwgw", maps) }, { true, true })
  T.eq({ play(find("line_ends", "^"), "H", maps) }, { true, true })
  T.eq({ play(find("inner_word", "diw"), "dlw", maps) }, { true, true })
  T.eq({ play(find("insert_ends", "A;<Esc>"), "A;jk", maps) }, { true, true })
  T.eq({ play(find("count", "6j"), "6n", maps) }, { true, true })
  T.eq({ play(find("find", "f."), "gw", maps) }, { true, false })
  keymaps.apply(nil)
end)
T.test("a cancelled command proves nothing, and a mark's name isn't a command", function()
  local function used(skill, ...)
    return credit.used(skill, vim.tbl_map(function(k) return { key = k, mode = "n" } end, { ... }))
  end
  T.eq({ used("find", "f", "<Esc>", "w"), used("find", "f", "<C-C>", "w"), used("find", "f", "a") }, { false, false, true })
  T.eq({ used("count", "2", '"', "<Esc>", "j"), used("count", "2", "j") }, { false, true })
  T.eq({ used("words", "m", "a", "g", "`", "w"), used("marks", "g", "`", "a"), used("marks", "g", "'", "a"), used("marks", "`", "<Esc>") },
    { false, true, true, false })
end)
T.test("your own key after a short character code is read as what it stands for", function()
  local events = vim.tbl_map(function(k) return { key = k, mode = "n" } end, { "r", "<C-V>", "6", "5", "H" })
  T.eq(credit.used("line_ends", events, { n = { H = "^" }, o = {}, i = {}, x = {} }) and true, true)
end)
T.test("the counts before and after an operator multiply, and Delete leaves the first", function()
  local function count(keys, ...)
    local cmds = credit.commands(vim.tbl_map(function(k) return { key = k, mode = "n" } end, require("motions.keymaps").tokens(keys)))
    return cmds[#cmds].count
  end
  T.eq({ count("3d2<Del>w"), count("3d2w"), count("3dw"), count("d2w"), count("3gu2<Del>w"), count('3"a2dd'), count("2<Del>w") or 0 }, { 3, 6, 3, 2, 3, 6, 0 })
  local h, last = require("motions.habits").new(), nil
  for i, k in ipairs({ "3", "d", "2", "<Del>", "w" }) do local _, cmd = h:feed({ key = k, at = i * 10, op = i > 2 }); last = cmd or last end
  T.eq(last, { key = "w", count = 3, op = "d" })
end)
T.test("d + any motion is d + motion, by the names Neovim gives the keys", function()
  for _, keys in ipairs({ "d<Bar>", "d<Space>", "d<End>", "d<Down>", "d<CR>", "dgj", "d'a", "dg`a", "d]]", "dgn", "dgN" }) do
    local events = vim.tbl_map(function(k) return { key = k, mode = "n" } end, require("motions.keymaps").tokens(keys))
    T.eq(credit.used("delete", events) and true or false, true, keys)
  end
end)
T.test("q starts a recording only with a register that can hold one", function()
  local function used(keys)
    return credit.used("macro", vim.tbl_map(function(k) return { key = k, mode = "n" } end, require("motions.keymaps").tokens(keys)))
  end
  T.eq({ used("q!qajq@a"), used("qajq@a"), used("qAjq@a"), used('q"jq@"') }, { true, true, true, true })
end)
T.test("a count with an arrow is a count, and gU on a selection acts on it", function()
  local function used(skill, keys, mode)
    return credit.used(skill, vim.tbl_map(function(k) return { key = k, mode = mode } end, require("motions.keymaps").tokens(keys))) and true or false
  end
  T.eq({ used("count", "3<Down>", "n"), used("count", "<Down>", "n"), used("count", "5<Space>", "n") }, { true, false, true })
  for _, keys in ipairs({ "gU", "g~", "=", "gJ" }) do T.eq(used("visual_char", keys, "v"), true, keys) end
  T.eq(used("visual_char", "gj", "v"), false, "only moving isn't acting")
end)
T.done()
