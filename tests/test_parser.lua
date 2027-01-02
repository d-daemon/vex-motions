-- The parser of what you typed agrees with Neovim on where each command ends. Neovim says so itself.
local T = dofile("tests/t.lua")
local child, credit = dofile("tests/child.lua"), require("motions.credit")
local events = {}
function _G.EV(key, mode) events[#events + 1] = { key = key, mode = mode } end

T.test("which commands are unfinished", function()
  local c = child(T, { "--clean", "--cmd", "set lines=34 columns=90 hidden" })
  c.lua([[vim.cmd("mapclear | xmapclear | omapclear")
    vim.on_key(function(_, t) if t and t ~= "" then vim.rpcnotify(1, "nvim_exec_lua", "EV(...)", { vim.fn.keytrans(t), vim.api.nvim_get_mode().mode }) end end)]])
  local off = {}
  for _, keys in ipairs(vim.split("d dd 2 2<Del> 23<Del> 2<Del>0 2d d2 dw d2w di dg dgg df dfa dt d' d` d[ dv dV d<C-V> d<C-Q> d<C-Q>j dvj dr dm dq dZ d@ d\" d<C-W> dz1 dzu c c2 cr ci cv y ym yi yv > >m >> >i >v = == =r =i =v ! !m "
    .. "g gg gu guu gug gugu gui guiw gU g~ g~~ g? g?? gq gqq gw gww g` g`a g' g'a gr grx f fa f<Esc> t; r rx r<C-V> r<C-V>a r<C-Q> r<C-Q>a r<C-Q>065 r<C-V>0 r<C-V>06 r<C-V>065 r<C-V>x4 r<C-V>x41 r<C-K> r<C-K>e r<C-K>e: r<C-K><Esc> f<C-K><Esc> f<C-K>e f<C-K>e: r<C-K><Left> f<C-K><Left> f<C-K><F2> f<C-K><Del> f<C-K><C-A> f<C-K><Space> f<C-K><CR> r<Esc> m ma ' 'a ` `a [ [[ ] ]] Z Zx "
    .. "z zz z1 z12 z1<Del> z1u z1y z1f zuy zu0 zqq zu zug zf zfj zy <C-W> <C-W>2 <C-W>2k <C-W>1<Del> <C-W>12<Del> <C-W>0 <C-W>k <C-W>g <C-W>gg <C-W>gx x p J 0 d0 v vj vi viw vf vfa vr vrx vg vgr v\" vd V Vj V> i iabc a<Esc> R Rab R<Esc>", " ")) do
    c.lua([[vim.cmd("silent! only! | enew!"); vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo(bar, baz) end 1", "", "one two  three a", "  x = 'a b c'" })]])
    events = {}
    local toks = {}
    for t in keys:gsub("<[^<>]+>", function(k) toks[#toks + 1] = k; return "\1" end):gmatch(".") do toks[#toks + 1] = t end
    c.type((keys:gsub("^<$", "<lt>")))
    vim.wait(300, function() return #events > 0 and vim.fn.strchars(table.concat(vim.tbl_map(function(e) return e.key end, events))) >= vim.fn.strchars(keys) end, 2)
    local _, open, takes = credit.commands(events)
    local got = open ~= nil and (takes or open.op ~= nil or open.digits ~= nil) -- a finished register or v shows in no mode
    local m
    local same = vim.wait(150, function()
      m = vim.rpcrequest(c.id, "nvim_get_mode")
      return (m.blocking or m.mode:find("^no") ~= nil) == got
    end, 5)
    if not same and m.mode:find("^[nvV\22]") then off[#off + 1] = keys .. (got and " is finished" or " isn't finished") end
    c.type("<C-Bslash><C-n><Esc><Esc>")
    vim.wait(300, function() m = vim.rpcrequest(c.id, "nvim_get_mode"); return m.mode == "n" and not m.blocking end, 2)
  end
  T.eq(off, {}, "the parser is wrong about these")
  c.stop()
end)
T.test("the command after a replace or a cancelled operator is credited", function()
  local function used(skill, ...)
    return credit.used(skill, vim.tbl_map(function(e) return type(e) == "table" and { key = e[1], mode = e[2] } or { key = e, mode = "n" } end, { ... }))
  end
  T.eq({ used("count", "g", "r", { "x", "R" }, "4", "j"), used("count", "g", "r", { "<Esc>", "R" }, "4", "j"), used("count", "d", "r", "4", "j") }, { true, true, true })
  T.eq({ used("words", "r", "<C-K>", "e", ":"), used("count", "r", "<C-V>", "0", "6", "5", "w"), used("words", "r", "<C-V>", "6", "5", "w"), used("words", "<C-W>", "g", "g", "w") },
    { false, false, true, true })
  T.eq({ used("count", "2", "3", "<Del>", "j"), used("count", "2", "<Del>", "j") }, { true, false })
  T.eq({ used("search", "/", { "x", "c" }, { "<NL>", "c" }), used("search", "/", { "x", "c" }, { "<kEnter>", "c" }) }, { true, true })
  T.eq({ used("delete", "d", { "v", "no" }, { "w", "no" }), used("delete", "d", "m", "w"), used("words", "=", { "w", "no" }) }, { true, false, false })
end)
T.done()
