-- The real game in a Neovim of its own, and ways to look at and play it.
return function(T)
local child, store = dofile("tests/child.lua"), require("motions.store")
local function start(extra)
  return child(T, { "--clean", "--cmd", "set lines=34 columns=90", "-u", "nvim/play.lua" },
    vim.tbl_extend("force", { MOTIONS_STATE = store.dir(), MOTIONS_SEED = "7", MOTIONS_DAY = "100" }, extra or {}))
end
local function state(c) return c.lua("return Motions.state") end
local function info(c)
  return c.lua([[local e = Motions.round:current(); return { i = Motions.round.index, n = #Motions.round.queue, skill = e.skill,
    solution = e.challenge.solution, teach = e.teach or false, placement = Motions.round.placement }]])
end
local function solve(c)
  c.type(info(c).solution)
  T.wait("solved " .. info(c).skill .. " " .. info(c).solution, function() return state(c) == "feedback" end)
  local outcome = c.lua("return Motions.outcome")
  local before = info(c).i
  c.type("<Space>")
  T.wait("next", function() return state(c) == "summary" or (state(c) == "challenge" and info(c).i == before + 1) end)
  return outcome
end
local function screen_text(c)
  return c.lua([[local o = {} for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    vim.list_extend(o, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)) end return table.concat(o, "\n")]])
end
-- A game with this challenge in front.
local function with_challenge(ch)
  local all = {}
  for _, s in ipairs(require("motions.skills").list) do all[s.id] = { box = 2, due = 100, seen = 1 } end
  store.save("progress.json", { skills = all, placed = true })
  local c = start()
  c.lua("Motions.round.queue[1] = { skill = 'dot', challenge = ... }", ch)
  c.type("<BS>")
  T.wait("loaded", function() return c.lua("return vim.deep_equal(Motions.round:current().challenge.lines, ...) and Motions.restarts > 0", ch.lines) end)
  vim.wait(30)
  c.lua("Motions.restarts = 0")
  return c
end
local WINDOWS = [[local o = {}
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local b = vim.api.nvim_win_get_buf(w)
    o[#o + 1] = { b == Motions.buf and "text" or vim.bo[b].buftype, vim.api.nvim_win_get_height(w), vim.api.nvim_win_get_width(w),
      table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n") }
  end
  return { o, #vim.api.nvim_list_tabpages(), vim.api.nvim_get_current_buf() == Motions.buf }]]
-- Three full-width strips, one tab, and the cursor in the text.
local function whole(c)
  local ok, got = pcall(c.lua, WINDOWS)
  if not ok then return false end
  local w = got[1]
  return #w == 3 and got[2] == 1 and got[3] and w[2][1] == "text" and w[1][2] == 4 and w[3][2] == 6 and w[1][3] == 90 and w[2][3] == 90
    and w[1][4]:find("Vex Motions", 1, true) and w[3][4]:find("Backspace", 1, true) and true or false
end
-- The windows from top to bottom, with the header and footer as { height, width }.
local function layout(c)
  return c.lua([==[local o = { tabs = #vim.api.nvim_list_tabpages(), at = vim.bo.buftype == "help" and "help" or
      vim.api.nvim_get_current_buf() == Motions.buf and "text" or "strip" }
    local seen, layout = {}, vim.fn.winlayout()
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local b = vim.api.nvim_win_get_buf(w)
      local all = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
      seen[w] = b == Motions.buf and "text" or vim.bo[b].buftype == "help" and "help" or all:find("Vex Motions", 1, true) and "head"
        or all:find("Backspace", 1, true) and "foot" or "other"
      if seen[w] == "head" or seen[w] == "foot" then o[seen[w]] = { vim.api.nvim_win_get_height(w), vim.api.nvim_win_get_width(w) } end
    end
    local function name(l)
      if l[1] == "leaf" then return seen[l[2]] end
      return l[1] .. "(" .. table.concat(vim.tbl_map(name, l[2]), " ") .. ")"
    end
    o.layout = name(layout)
    return o]==])
end
return { start = start, whole = whole, layout = layout, state = state, info = info, solve = solve, screen_text = screen_text, with_challenge = with_challenge }
end
