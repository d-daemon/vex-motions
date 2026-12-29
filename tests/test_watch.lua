-- The coach staying on: the toggle, and the background script that opens it with each Neovim.
local T = dofile("tests/t.lua")
local store = require("motions.store")

-- A stand-in for Rex with two tabs. `panes` maps a pane to its tab, label and foreground program.
local function rex_with(panes)
  local R = { actions = {}, handlers = {}, started = {}, opened = {}, notices = {}, sleeps = 0, n = 0 }
  _G.rex = {
    action = function(a) R.actions[a.name] = a end, bind = function() end,
    layout = { block = function(b) return b end }, json = { encode = vim.json.encode },
    exec = setmetatable({ start = function(argv, o) R.started[#R.started + 1] = { argv = argv, detach = o.detach }; return {} end },
      { __call = function(_, c) if c[1] == "mkdir" then vim.fn.mkdir(c[3], "p") end; return {} end }),
    on = function(name, fn) R.handlers[name] = fn end,
    every = function(_, fn) R.tick = fn end,
    stop = function() R.stopped = true end,
    sleep = function() R.sleeps = R.sleeps + 1; if R.on_sleep then R.on_sleep(R.sleeps) end end,
    call = function(name, a) T.eq(name, "block.close"); panes[a.block_id] = nil; return {} end,
    block = { call = function(_, _, a) local p = panes[a.block_id]; return { foreground = p.pid and { name = p.name or "nvim", pid = p.pid } } end },
    session = {
      view = function()
        local tabs = { { blocks = {} }, { blocks = {} } }
        for id, p in pairs(panes) do table.insert(tabs[p.tab].blocks, { block_id = id, label = p.label or "shell" }) end
        return { windows = { { layers = { tabs[1] } }, { layers = { tabs[2] } } } }
      end,
      new_layer = function(l)
        T.eq(l.focus, false, "a notice never takes the focus")
        R.notices[#R.notices + 1] = table.concat(l.layout.options.command, " ")
        return R.no_layers and nil or { block_ids = { "notice" } }
      end,
      new_split = function(s)
        R.n = R.n + 1
        local id = "coach" .. R.n
        panes[id] = { tab = panes[s.anchor_id].tab, label = "Vex Motions Coach", name = "nvim", pid = 900 + R.n }
        R.opened[#R.opened + 1] = s.anchor_id
        R.env = s.layout.options.env
        return { block_ids = { id }, split_ids = { "s" .. R.n } }
      end },
  }
  return R
end
local on_file = store.dir() .. "/coach_on"
local function is_on() return vim.uv.fs_stat(on_file) ~= nil end
local function setup(extra) dofile("init.lua").setup(vim.tbl_extend("force", { state_dir = store.dir() }, extra or {})) end
local function toggle(R, pane) return R.actions.vex_motions_coach.run({ block_id = pane, session_id = "s" }) end
-- Runs the script the plugin last started, with the arguments it was given.
local function watch(R)
  local argv = R.started[#R.started].argv
  T.eq(argv[#argv - 1], "--args")
  rex.args = vim.json.decode(argv[#argv])
  dofile("watch.lua")
  return function(pane, pid, ancestors, name)
    R.handlers["terminal.process_changed"]({ block_id = pane, session_id = "s" },
      { foreground = { name = name or "nvim", pid = pid }, ancestors = ancestors })
  end
end
local function fresh() os.remove(on_file) end

T.test("turning it on opens it now, and with each Neovim after that, in any tab", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 }, b = { tab = 2 } }
  local R = rex_with(panes)
  setup()
  T.eq(#R.started, 0, "nothing runs until it's turned on")
  toggle(R, "a")
  T.eq(R.opened, { "a" }); T.ok(is_on()); T.eq(#R.started, 1); T.ok(R.started[1].detach)
  local event = watch(R)
  event("a", 1)
  T.eq(#R.opened, 1, "that one already has it")
  panes.b.pid = 2; event("b", 2)
  T.eq(R.opened, { "a", "b" })
  event("b", 50, nil, "zsh")
  T.eq(#R.opened, 2, "only for Neovim")
end)

T.test("rules turned off stay off, in the coach you open and in the ones that open by themselves", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 }, b = { tab = 2 } }
  local R = rex_with(panes)
  setup({ coach_off = { "k_caret", "dd_run" } }); toggle(R, "a")
  T.eq(R.env.MOTIONS_COACH_OFF, "k_caret,dd_run")
  R.env = nil
  local event = watch(R)
  panes.b.pid = 2; event("b", 2)
  T.eq(R.env.MOTIONS_COACH_OFF, "k_caret,dd_run")
  for _, bad in ipairs({ { "k_carrot" }, "k_caret", { 3 }, { k_caret = true } }) do
    local ok, err = pcall(setup, { coach_off = bad })
    T.ok(not ok and err:find("coach_off") and err:find("k_caret") and err:find("dd_run"), tostring(err))
  end
end)

T.test("closing it by hand lasts for that Neovim, and the next one gets it again", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 } }
  local R = rex_with(panes)
  setup(); toggle(R, "a")
  local event = watch(R)
  panes.coach1 = nil
  event("a", 1); T.eq(#R.opened, 1, "back from :!cmd, still closed")
  panes.a.pid = 2; event("a", 2); T.eq(#R.opened, 2)
end)

T.test("reopening quickly waits for the last coach to close; one per tab", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 }, c = { tab = 1 } }
  local R = rex_with(panes)
  setup(); toggle(R, "a")
  local event = watch(R)
  R.on_sleep = function(n) if n == 2 then panes.coach1 = nil end end
  panes.a.pid = 2; event("a", 2)
  T.eq(#R.opened, 2)
  panes.c.pid = 3; event("c", 3)
  T.eq(#R.opened, 2, "a second Neovim in the same tab doesn't add another")
end)

T.test("leaves commit messages, the game, itself and short runs alone", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 }, b = { tab = 2 }, game = { tab = 2, label = "Vex Motions", pid = 7 } }
  local R = rex_with(panes)
  setup(); toggle(R, "a")
  local event = watch(R)
  panes.b.pid = 2; event("b", 2, { { name = "git" }, { name = "zsh" } })
  event("game", 7)
  event("coach1", 901)
  panes.b.pid = nil; event("b", 3)
  T.eq(#R.opened, 1)
end)

T.test("turning it off closes it and stops the script", function()
  fresh()
  local panes = { a = { tab = 1, pid = 1 }, b = { tab = 2, pid = 2 }, shell = { tab = 2 } }
  local R = rex_with(panes)
  setup(); toggle(R, "a")
  local event = watch(R)
  event("b", 2); T.eq(#R.opened, 2)
  R.tick(); T.ok(not R.stopped, "keeps running while it's on")
  toggle(R, "coach1")
  T.ok(not is_on()); T.eq({ panes.coach1, panes.coach2 }, {})
  R.tick(); T.ok(R.stopped)
  toggle(R, "a"); T.ok(is_on())
  panes.coach3 = nil
  toggle(R, "shell"); T.ok(not is_on(), "from a shell, it can only mean off")
end)

T.test("says whether it's on or off when there's no pane to show it", function()
  fresh()
  local panes = { shell = { tab = 1 }, a = { tab = 2 } }
  local R = rex_with(panes)
  setup()
  toggle(R, "shell")
  T.ok(is_on(), "turns on without a Neovim"); T.eq(R.opened, {})
  T.eq(#R.notices, 1); T.ok(R.notices[1]:find("coach is on", 1, true), R.notices[1])
  local event = watch(R)
  panes.a.pid = 5; event("a", 5)
  T.eq(R.opened, { "a" }, "and opens with the next Neovim")
  T.eq(#R.notices, 1, "the pane speaks for itself")
  toggle(R, "a")
  T.ok(not is_on()); T.eq(#R.notices, 2); T.ok(R.notices[2]:find("coach is off", 1, true), R.notices[2])
  toggle(R, "a"); T.eq(#R.notices, 2, "opening beside Neovim needs no notice")
  R.no_layers = true
  toggle(R, "a"); T.ok(not is_on(), "works even if the notice can't be shown")
end)

T.test("comes back when Rex loads its config again, replacing the last script", function()
  fresh()
  local R = rex_with({ a = { tab = 1, pid = 1 } })
  setup(); toggle(R, "a"); watch(R)
  local tick = R.tick
  setup()
  T.eq(#R.started, 2)
  tick(); T.ok(R.stopped, "the first script gives way")
  R.stopped = nil; watch(R); R.tick(); T.ok(not R.stopped, "the new one stays")
end)
T.done()
