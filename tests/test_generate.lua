-- Made-up snippets: every one is solvable, fair, and can be made again from its seed.
local T = dofile("tests/t.lua")
local check, generate = dofile("tests/generated.lua")(T), require("motions.generate")

T.test("there is a generator for each skill that is easy to vary", function()
  local ids = vim.tbl_keys(generate)
  table.sort(ids)
  T.eq(ids, { "count", "file_ends", "find", "find_repeat", "half_page", "search" })
end)
for id, make in pairs(generate) do
  T.test(id .. ": solvable from its own keys, and nothing shorter works", function()
    local seen = {}
    for seed = 1, 200 do
      local ch = make(T.rand(seed))
      T.eq(ch.skill, id)
      check.solves(ch, id .. " seed " .. seed)
      if seed <= 50 then check.no_shortcut(ch, id .. " seed " .. seed) end
      if id ~= "file_ends" and id ~= "half_page" then T.ok(#ch.lines <= 18, "the goal could be off the screen") end
      seen[ch.id] = true
    end
    T.ok(vim.tbl_count(seen) >= 150, "only " .. vim.tbl_count(seen) .. " different ones")
  end)
  T.test(id .. ": the same seed makes the same one", function()
    T.eq(make(T.rand(9)), make(T.rand(9)))
  end)
end
T.done()
