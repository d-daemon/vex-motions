local T = dofile("tests/t.lua")
local challenges, judge, skills = require("motions.challenges"), require("motions.judge"), require("motions.skills")

local function play(ch, keys)
  vim.cmd("enew!")
  judge.setup(0, 0, ch)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, true, true), "tx", false)
  return judge.reached(0, 0, ch)
end

for _, ch in ipairs(challenges.all) do
  T.test(ch.id .. " " .. ch.solution, function()
    T.ok(ch.cursor, "no start mark")
    T.ok((ch.target ~= nil) ~= (ch.result ~= nil), "needs a target or a result, not both")
    T.ok(not play(ch, ""), "already solved before any key")
    T.ok(play(ch, ch.solution), "solution ends at " .. vim.inspect(vim.api.nvim_win_get_cursor(0))
      .. " with " .. vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false)) .. " want " .. vim.inspect(ch.target or ch.result))
    if ch.shorter then
      T.ok(play(ch, ch.shorter), "the shorter way doesn't work")
      T.ok(judge.par(ch.shorter) < judge.par(ch.solution), "it isn't shorter")
    end
    T.ok(not (play(ch, "ggOwrong<Esc>")), "a wrong edit passed")
  end)
end
T.test("every skill has at least 3 challenges, and prerequisites come first", function()
  for _, s in ipairs(skills.list) do
    T.ok(#challenges.for_skill(s.id) >= 3, s.id)
    for _, n in ipairs(s.needs) do T.ok(skills.by_id[n] and skills.by_id[n].order < s.order, s.id .. " needs " .. n) end
  end
end)
T.test("ids are unique, and depend only on the challenge itself", function()
  local seen = {}
  for _, ch in ipairs(challenges.all) do T.ok(not seen[ch.id], "twice: " .. ch.id); seen[ch.id] = true end
  local function make() return challenges.make("find", "p", "▮a ◎b", "fb") end
  T.eq(make().id, make().id)
  T.ok(make().id ~= challenges.make("find", "p", "▮a c ◎b", "fb").id)
  local n = #challenges.all
  make()
  T.eq(#challenges.all, n, "make doesn't add to the list")
end)
T.test("editing skills have at least 6 challenges", function()
  for _, id in ipairs({ "delete", "insert_ends", "inner_word", "lines", "inner_pair", "open_line", "to_end", "inner_quote",
    "change", "around_word", "yank", "find_operator", "dot" }) do T.ok(#challenges.for_skill(id) >= 6, id) end
end)
T.test("other routes pass too", function()
  T.ok(play({ lines = { "f(abc)" }, cursor = { 1, 2 }, result = { "f(x)" } }, "ct)x<Esc>"))
  T.ok(play({ lines = { "a b c" }, cursor = { 1, 0 }, target = { 1, 4 } }, "$"))
end)
T.test("prepared edits are undone one at a time, and u can't go back past them", function()
  local ch = challenges.make("dot", "p", "▮a\nb\nc", "u", "a\nb\nc", { prepare = { "dd", "dd" } })
  T.eq(ch.prepare, { "dd", "dd" })
  T.ok(not play(ch, ""))
  T.eq(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "c" })
  T.ok(not play(ch, "u")); T.eq(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "b", "c" })
  T.ok(play(ch, "uu")); T.ok(play(ch, "uuuu"))
end)
T.test("the cursor is placed after the prepared edits", function()
  play(challenges.make("dot", "p", "a\nb▮b\nc", "u", "x", { prepare = { "Gdd" } }), "")
  T.eq(vim.api.nvim_win_get_cursor(0), { 2, 1 })
end)
T.test("indents are two spaces", function()
  T.ok(play(challenges.make("dot", "p", "▮a", ">>", "  a"), ">>"))
end)
T.test("a goal reached while recording doesn't count until the recording ends", function()
  local ch = challenges.make("dot", "p", "▮a", "x", "", { record = true })
  T.ok(not play(ch, "qax"))
  vim.cmd("normal! q")
  T.ok(play(ch, "qaxq"))
  vim.fn.setreg("a", "old")
  play(ch, "")
  T.eq(vim.fn.getreg("a"), "")
end)
T.test("par counts keys", function()
  T.eq(judge.par("ci(x<Esc>"), 5)
  T.eq(judge.par("<C-d><C-d>"), 2)
end)
T.done()
