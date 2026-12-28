local T = dofile("tests/t.lua")
local challenges, judge, skills = require("motions.challenges"), require("motions.judge"), require("motions.skills")
vim.o.lines, vim.o.columns = 30, 90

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
    T.ok(not (play(ch, "ggOwrong<Esc>")), "a wrong edit passed")
  end)
end
T.test("every skill has at least 3 challenges, and prerequisites come first", function()
  for _, s in ipairs(skills.list) do
    T.ok(#challenges.for_skill(s.id) >= 3, s.id)
    for _, n in ipairs(s.needs) do T.ok(skills.by_id[n] and skills.by_id[n].order < s.order, s.id .. " needs " .. n) end
  end
end)
T.test("other routes pass too", function()
  T.ok(play({ lines = { "f(abc)" }, cursor = { 1, 2 }, result = { "f(x)" } }, "ct)x<Esc>"))
  T.ok(play({ lines = { "a b c" }, cursor = { 1, 0 }, target = { 1, 4 } }, "$"))
end)
T.test("par counts keys", function()
  T.eq(judge.par("ci(x<Esc>"), 5)
  T.eq(judge.par("<C-d><C-d>"), 2)
end)
T.done()
