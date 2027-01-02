-- Which keys count as your answer, and which were only for looking something up.
local T = dofile("tests/t.lua")
local game = dofile("tests/game.lua")(T)
local make = require("motions.challenges").make
local state, with_challenge, screen = game.state, game.with_challenge, game.layout

local function new() return with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "bb\nb\nc")) end
local function text(c) return c.lua("return vim.api.nvim_buf_get_lines(Motions.buf, 0, -1, false)") end
T.test("only the lookup is forgotten, not the commands or typing before it", function()
  for keys, left in pairs({
    ["f3:help<CR>:q<CR>"] = "f3", ["m1:help<CR>:q<CR>"] = "m1", ["fb3<F1>:q<CR>"] = "fb", ["d2w3<F1>:q<CR>"] = "d2w",
    ["cwfoo<F1>"] = "cwfoo", ["Rfoo<F1>"] = "Rfoo", ["cwfoo<C-o>:help<CR>"] = "cwfoo", ["xv:<C-u>help<CR>"] = "x", ["xvlh:<C-u>help<CR>"] = "x", ["$a!<C-o>:help<CR>"] = "$a!",
    ["\"1p:help<CR>"] = "\"1p", ["j<C-w>2k"] = "j", ["r1:help<CR>"] = "r1",
    ["gcc:help<CR>"] = "gcc", ["gqq:help<CR>"] = "gqq", ["g??:help<CR>"] = "g??", ["guiw:help<CR>"] = "guiw", ["gugu:help<CR>"] = "gugu", ["g~w:help<CR>"] = "g~w",
  }) do
    local c = new()
    c.type(keys); vim.wait(150)
    T.eq(table.concat(c.lua("return Motions.keys")), left, keys)
    c.stop()
  end
end)
T.test("a count on the way to help isn't part of the answer, but a 0 motion is", function()
  for keys, left in pairs({ ["1<C-w>k"] = "", ["<C-w>1k"] = "", ["2<C-w>k"] = "", ["10<C-w>k"] = "", ["<C-w>j"] = "", ["x01<C-w>k"] = "x0", ["w0<C-w>k"] = "w0" }) do
    local c = new()
    c.type(":help<CR>"); vim.wait(100)
    c.type("<C-w>j"); vim.wait(80)
    c.type(keys); vim.wait(120)
    T.eq(table.concat(c.lua("return Motions.keys")), left, keys)
    c.stop()
  end
end)
T.test("looking something up doesn't count against you", function()
  for _, keys in ipairs({ ":help dw<CR>:q<CR>", ":help dw<CR><C-w>j", "<F1>:q<CR>", ":help dw<CR><C-w>j:help cw<CR>:q<CR>", ":help dw<CR><C-w>j<C-w>k:q<CR>",
    "v:<C-u>help dw<CR>:q<CR>" }) do
    for _, pause in ipairs({ 0, 80 }) do
      local c = new()
      c.lua("Motions.round.queue[1].skill = 'delete'")
      c.type(keys); vim.wait(pause)
      c.type("dw")
      T.wait("solved after " .. keys, function() return state(c) == "feedback" end)
      T.eq({ c.lua("return Motions.outcome"), table.concat(c.lua("return Motions.keys")) }, { "clean", "dw" }, keys)
      c.stop()
    end
  end
  local c = new()
  c.type("ix<Esc>u:help<CR>:q<CR>"); vim.wait(100)
  T.eq(table.concat(c.lua("return Motions.keys")), "ix<Esc>u", "what came before still counts")
  c.stop()
end)
T.test("a command that also edits isn't forgotten, and other window commands aren't lookups", function()
  for keys, left in pairs({ [":s/aa //|help<CR>"] = ":s/aa<Space>//|help<CR>", ["x:helpclose|s/b/c/<CR>"] = "x:helpclose|s/b/c/<CR>", [":windo set number<CR>"] = ":windo<Space>set<Space>number<CR>" }) do
    local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never"))
    c.type(keys); vim.wait(150)
    T.eq((table.concat(c.lua("return Motions.keys")):gsub("<Bar>", "|")), left, keys)
    c.stop()
  end
end)
T.test("the command-line window adds nothing you didn't type", function()
  for _, steps in ipairs({ { ":", "<C-f>", "<C-c>", "<Esc>" }, { ":", "<C-f>", "ihelp dw<Esc>", "<CR>", ":q<CR>" }, { ":", "<C-f>", ":q<CR>" } }) do
    local c = new()
    c.lua("Motions.round.queue[1].skill = 'delete'")
    for _, s in ipairs(steps) do c.type(s); vim.wait(100) end
    c.type("dw")
    T.wait("solved after " .. table.concat(steps, " "), function() return state(c) == "feedback" end)
    local keys = table.concat(c.lua("return Motions.keys"))
    T.ok(not keys:find("Cmd"), keys)
    T.eq(c.lua("return Motions.outcome"), "clean", table.concat(steps, " ") .. " " .. keys)
    if steps[3]:find("help") then T.eq(keys, "dw") end
    c.stop()
  end
end)
T.test("K on a selection that finds nothing isn't part of the answer", function()
  local c = new()
  c.lua("vim.o.keywordprg = ':help'; vim.api.nvim_buf_set_lines(Motions.buf, 0, 1, false, { 'nosuchthing x' })")
  c.type("veK"); vim.wait(150)
  c.type("l"); vim.wait(50)
  T.ok(not table.concat(c.lua("return Motions.keys")):find("K"), table.concat(c.lua("return Motions.keys")))
  c.stop()
end)
T.test("Backspace and Tab count when a command is waiting for a character", function()
  for keys, left in pairs({ ["f<BS>dw"] = "f<BS>dw", ["r<Tab>"] = "r<Tab>", ["\"<BS>x"] = "\"<BS>x", ["mag`<BS>x"] = "mag`<BS>x" }) do
    local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc", "dw", "never"))
    c.type(keys); vim.wait(100)
    T.eq({ table.concat(c.lua("return Motions.keys")), c.lua("return Motions.restarts") }, { left, 0 }, keys)
    c.stop()
  end
end)
-- Not v4j:help, as : from a selection goes back to where it started.
T.test("keys that moved the cursor still count when help follows them", function()
  for _, case in ipairs({ { { ":help<CR>", "<C-w>j", "v4j", "<C-w>k" }, "v4j", "clean" }, { { ":help<CR>", "<C-w>j", "V4j", "1<C-w>k" }, "V4j", "clean" },
    { { ":5|help<CR>" }, ":5|help<CR>" } }) do
    local lines = {}
    for i = 1, 12 do lines[i] = "line " .. i end
    local c = with_challenge({ id = "x", skill = "count", prompt = "p", solution = "4j", lines = lines, cursor = { 1, 0 }, target = { 5, 0 } })
    c.lua("Motions.round.queue[1].skill = 'count'")
    for _, k in ipairs(case[1]) do c.type(k); vim.wait(120) end
    local what = table.concat(case[1], " ")
    T.wait("solved by " .. what, function() return state(c) == "feedback" end)
    T.eq((table.concat(c.lua("return Motions.keys")):gsub("<Bar>", "|")), case[2], what)
    if case[3] then T.eq(c.lua("return Motions.outcome"), case[3], what) end
    c.stop()
  end
end)
T.test("a count or register cancelled by a key the game ignores isn't credited", function()
  for keys, want in pairs({ ["2qj"] = { 2, "2qj", false }, ["2<Tab>j"] = { 2, "2<Tab>j", false }, ["2j"] = { 3, "2j", true }, ["q2j"] = { 3, "2j", true },
    ["\"aqj"] = { 2, "\"aqj", false }, ["v2qj"] = { 2, "v2qj", false }, ["<Tab>2j"] = { 3, "2j", true } }) do
    local c = with_challenge(make("dot", "p", "▮aa bb\nb\nc\nd", "dw", "never"))
    c.lua("Motions.help = 2") -- so Tab has nothing left to show
    c.type(keys); vim.wait(100)
    T.eq(c.lua([[return { vim.fn.line("."), table.concat(Motions.keys), require("motions.credit").used("count", Motions.typed) and true or false }]]), want, keys)
    c.stop()
  end
end)
T.test("a lookup that a macro repeats doesn't take back the @a that played it", function()
  for _, lookup in ipairs({ { ":help<CR>", ":q<CR>" }, { ":help nosuchtopic<CR>" } }) do
    local ch = make("macro", "p", "▮one\ntwo", "qaA;<Esc>jq@a", "one;\ntwo;")
    ch.record = true
    local c = with_challenge(ch)
    for _, k in ipairs(vim.list_extend(vim.list_extend({ "qa" }, lookup), { "A;<Esc>j", "q", "@a" })) do c.type(k); vim.wait(150) end
    -- One that finds nothing is an error, which stops the macro there.
    if #lookup > 1 then T.wait("solved", function() return state(c) == "feedback" end) end
    T.eq(table.concat(c.lua("return Motions.keys")):sub(-2), "@a", lookup[1])
    c.stop()
  end
end)
T.test("a recording that ends in a help window has ended", function()
  local ch = make("macro", "p", "▮one\ntwo", "qaA;<Esc>jq@a", "never")
  ch.record = true
  local c = with_challenge(ch)
  for _, k in ipairs({ "qa", ":help<CR>", "q", ":q<CR>", "qj" }) do c.type(k); vim.wait(120) end
  T.eq(c.lua("local o = {} for _, cmd in ipairs((require('motions.credit').commands(Motions.typed))) do o[#o + 1] = cmd.key .. (cmd.arg or '') end return o"), { "qa", "qj" })
  c.stop()
end)
T.done()
