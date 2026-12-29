-- Where the coach opens, and how it remembers its size. Uses a stand-in for Rex, so it runs anywhere.
local T = dofile("tests/t.lua")
local child, store = dofile("tests/child.lua"), require("motions.store")

-- reset_after: how many short waits pass before the app puts a new split back to half, if it does.
local function open_coach(opts, reset_after)
  local actions, split, ratio, waits = {}, nil, nil, 0
  _G.rex = {
    action = function(a) actions[a.name] = a end, bind = function() end,
    layout = { block = function(b) return b end },
    block = { call = function() return { foreground = { name = "nvim", pid = 42 } } end },
    session = {
      view = function()
        local tree = split and { split = { split_id = "s1", ratio = ratio, before = { block_id = "editor" }, after = { block_id = "new" } } }
        return { windows = { { layers = { { blocks = {}, layout = { split = { split_id = "s0", ratio = 0.3,
          before = { block_id = "other" }, after = tree or { block_id = "editor" } } } } } } } }
      end,
      new_split = function(s) split, ratio = s, s.ratio; return { block_ids = { "new" }, split_ids = { "s1" } } end,
      resize_pane = function(r)
        T.eq({ r.before_block_id, r.after_block_id, r.direction }, { "editor", "new", split.direction })
        ratio = r.ratio
        return { revision = 1 }
      end },
    exec = setmetatable({ start = function() return {} end }, { __call = function(_, cmd)
      if cmd[1] == "mkdir" then return vim.fn.mkdir(cmd[3], "p") end
      T.eq(cmd[1], "sleep"); waits = waits + 1; if waits == reset_after then ratio = 0.5 end
    end }),
    json = { encode = vim.json.encode },
  }
  opts = vim.tbl_extend("force", { state_dir = store.dir() }, opts or {})
  dofile("init.lua").setup(opts)
  actions.vex_motions_coach.run({ block_id = "editor", session_id = "s" })
  local took = waits
  while waits < (reset_after or 0) do rex.exec{ "sleep" } end -- the app does it whether or not the plugin waited
  return split, split.layout.options.env, ratio, took
end
local function near(got, want, what) T.ok(math.abs(got - want) < 0.001, (what or "") .. " got " .. got .. ", want " .. want) end

T.test("opens below at a fifth of the height, without taking focus", function()
  local s, env = open_coach()
  T.eq({ s.direction, s.side, s.focus, s.anchor_id }, { "vertical", "after", false, "editor" })
  near(s.ratio, 0.8)
  T.eq({ env.MOTIONS_POSITION, tonumber(env.MOTIONS_SHARE) }, { "below", 0.2 })
end)
T.test("puts the size back when the Rex app resets a new split to half", function()
  for _, after in ipairs({ 1, 3, 8 }) do
    local _, _, ratio = open_coach({}, after)
    near(ratio, 0.8, "reset after " .. after .. " waits")
  end
  local _, _, ratio, waits = open_coach()
  near(ratio, 0.8); T.ok(waits <= 10, "gives up soon when nothing resets it")
end)
T.test("can still open on the right", function()
  local s = open_coach({ coach_position = "right" })
  T.eq(s.direction, "horizontal"); near(s.ratio, 0.72)
end)
T.test("an unknown position says what is allowed", function()
  local ok, err = pcall(open_coach, { coach_position = "top" })
  T.ok(not ok and err:find("below") and err:find("right"), err)
end)
T.test("round_size reaches the game, and must be a whole number from 5 to 30", function()
  open_coach()
  local actions = {}
  rex.action = function(a) actions[a.name] = a end
  rex.client = { keymap = function() return { bindings = {} } end }
  local env
  rex.session.new_layer = function(l) env = l.layout.options.env; return { block_ids = { "game" } } end
  for _, case in ipairs({ { nil, "10" }, { 5, "5" }, { 30, "30" }, { 7.0, "7" } }) do
    dofile("init.lua").setup({ state_dir = store.dir(), round_size = case[1] })
    actions.vex_motions_play.run({ block_id = "editor" })
    T.eq(env.MOTIONS_ROUND_SIZE, case[2])
  end
  for _, bad in ipairs({ 4, 31, 7.5, "10", 0 / 0, true }) do
    local ok, err = pcall(dofile("init.lua").setup, { state_dir = store.dir(), round_size = bad })
    T.ok(not ok and err:find("round_size") and err:find("5 to 30"), tostring(bad) .. ": " .. tostring(err))
  end
end)
T.test("reopens at the saved size, separately for each position, and ignores a bad file", function()
  store.save("coach_below.json", 0.35)
  near(open_coach().ratio, 0.65)
  near(open_coach({ coach_position = "right" }).ratio, 0.72)
  for _, bad in ipairs({ "nope", "", "0", "0.05", "7", "-1", "nan" }) do
    vim.fn.writefile({ bad }, store.dir() .. "/coach_below.json")
    near(open_coach().ratio, 0.8, vim.inspect(bad))
  end
  vim.fn.delete(store.dir() .. "/coach_below.json")
end)

-- A real coach, with a stand-in `rex` command that reports whatever layout the test sets.
local bin, view = vim.fn.tempname(), vim.fn.tempname()
vim.fn.mkdir(bin)
vim.fn.writefile({ "#!/bin/sh", 'cat "$FAKE_VIEW"' }, bin .. "/rex")
vim.uv.fs_chmod(bin .. "/rex", 493)
local function layout(ratio, direction)
  local coach_split = { split = { direction = direction or "vertical", ratio = ratio,
    before = { block_id = "editor" }, after = { block_id = "me" } } }
  local tree = { split = { direction = "horizontal", ratio = 0.33, before = { block_id = "other" }, after = coach_split } }
  vim.fn.writefile({ vim.json.encode({ windows = { { layers = { { layout = { block_id = "elsewhere" } } } }, { layers = { { layout = tree } } } } }) }, view)
end
local function saved()
  local f = io.open(store.dir() .. "/coach_below.json")
  if not f then return nil end
  local n = tonumber(f:read("*a")); f:close()
  return n
end
local function resize(c, lines) c.lua("vim.o.lines = ...", lines) end
local function pair()
  local ed = child(T, { "--clean" })
  ed.lua("return 1")
  local c = child(T, { "--clean", "--cmd", "set lines=10 columns=80", "-u", "nvim/coach.lua" }, { MOTIONS_PID = tostring(ed.pid),
    MOTIONS_STATE = store.dir(), MOTIONS_POSITION = "below", MOTIONS_SHARE = "0.2", MOTIONS_QUIET_MS = "80",
    PATH = bin .. ":" .. vim.env.PATH, FAKE_VIEW = view, REX_BLOCK = "me" })
  T.wait("attach", function() return c.lua("return Motions.status == nil") end)
  return ed, c
end
T.test("saves the share Rex reports after a resize, but not opening or a move to the side", function()
  layout(0.8)
  local ed, c = pair()
  -- Rex can start a pane at one size and settle on another: neither is a choice.
  resize(c, 36); vim.wait(500); resize(c, 10); vim.wait(500)
  T.eq(saved(), nil, "opening saves nothing")
  layout(0.6, "horizontal"); resize(c, 40); vim.wait(500)
  T.eq(saved(), nil, "beside the editor, it isn't a height")
  layout(0.65); resize(c, 17)
  T.wait("saved", function() return saved() ~= nil end)
  near(saved(), 0.35)
  layout(0.8); resize(c, 10)
  T.wait("back to where it opened", function() return math.abs((saved() or 0) - 0.2) < 0.001 end)
  layout(0.99); resize(c, 2)
  T.wait("never too small to use", function() return math.abs((saved() or 0) - 0.1) < 0.001 end)
  c.stop(); ed.stop()
end)

T.test("the short strip shows the suggestion and every control", function()
  local ed, c = pair()
  ed.lua("vim.api.nvim_buf_set_lines(0, 0, -1, false, ...)", vim.split(("x "):rep(30), " "))
  ed.type("jjjjjjjj")
  T.wait("suggestion", function() return c.lua("return Motions.shown ~= nil") end)
  local function text() return table.concat(c.lua("return vim.api.nvim_buf_get_lines(0, 0, -1, false)"), "\n") end
  local function rows() return c.lua("return vim.api.nvim_buf_line_count(0)") end
  T.ok(rows() <= 6, "fits a small strip: " .. text())
  for _, want in ipairs({ "You pressed", "8j", "a number repeats", "s strict off", "p pause", "q close" }) do
    T.ok(text():find(want, 1, true), want .. " missing from: " .. text())
  end
  resize(c, 30)
  T.wait("full layout when tall", function() return rows() > 6 end)
  c.stop(); ed.stop()
end)
T.done()
