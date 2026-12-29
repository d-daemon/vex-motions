-- Vex Motions
-- Short daily rounds of Vim motion practice, and a coach that watches for slow habits.
--
--   require("plugins.vex-motions").setup{ key = "cmd+shift+m" }
--
-- Options, all optional:
--   key        bind "Play Today's Round" to this key
--   coach_key  bind "Toggle Coach" to this key
--   coach_position  where the coach opens: "below" your editor (default) or to the "right"
--   round_size  challenges in a round, from 5 to 30 (default 10)
--   coach_off  a list of coach suggestions to turn off, such as { "k_caret" }. See the README.
--   nvim       the Neovim to run the game in (default "nvim", found the way your shell finds it)
--   state_dir  where progress is kept (default ~/.local/state/vex-motions)

local M = {}

local ROOT = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/[^/]+$") or "."
local TERMINAL, SHELL = "com.superlogical.terminal", "com.superlogical.terminal.shell"
local PLAY, COACH = "Vex Motions", "Vex Motions Coach"

-- How each coach position splits the pane, and the coach's share of it until you resize it.
local POSITIONS = {
  below = { direction = "vertical", share = 0.2 },
  right = { direction = "horizontal", share = 0.28 },
}

local function must(value, err)
  if value == nil then error(tostring(err), 0) end
  return value
end

-- Our own panes with this label in the current session. With `beside`, only in that pane's tab.
local function find_blocks(label, beside)
  local found = {}
  for _, w in ipairs(must(rex.session.view{}).windows or {}) do
    local here, same_tab = {}, not beside
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == beside then same_tab = true end
        if b.label == label then here[#here + 1] = b.block_id end
      end
    end
    if same_tab then for _, id in ipairs(here) do found[#found + 1] = id end end
  end
  return found
end

-- The Rex app (seen in 1.0.2) puts a new split it is showing back to half, a moment after it appears.
-- Wait for that, then set the size again, which sticks. A split nobody is looking at keeps its size.
local function keep_ratio(split_id, resize)
  local function find(node)
    local s = node and node.split
    if not s then return nil end
    if s.split_id == split_id then return s.ratio end
    return find(s.before) or find(s.after)
  end
  for _ = 1, 10 do
    rex.exec{ "sleep", "0.1" } -- rex.sleep only exists in scripts, not in actions
    for _, w in ipairs((rex.session.view{} or {}).windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        local ratio = find(layer.layout)
        if ratio and math.abs(ratio - resize.ratio) > 0.001 then rex.session.resize_pane(resize); return end
      end
    end
  end
end

-- The process id of the Neovim in the focused pane, or nil.
local function focused_nvim(ctx)
  local p = ctx.block_id and rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  local front = p and (p.foreground or p.child)
  return front and front.name == "nvim" and tostring(front.pid) or nil
end

-- Ctrl shortcuts Rex keeps for itself, so the game doesn't ask for a key that can't arrive.
local function hidden_chords()
  local out = {}
  local ok, map = pcall(rex.client.keymap, {})
  for _, b in ipairs(ok and type(map) == "table" and map.bindings or {}) do
    local keys = type(b.keys) == "table" and b.keys[1]
    if type(keys) == "string" and keys:match("^ctrl%+%a$") then out[#out + 1] = keys end
  end
  return table.concat(out, ",")
end

-- Rex has no notices for plugins, so show one in a small floating pane that closes itself.
local function notice(title, text)
  rex.session.new_layer{ bounds = { 0.62, 0.04, 0.36, 0.12 }, focus = false, layout = rex.layout.block{
    flavor = SHELL, label = "Vex Motions Notice", options = {
      command = { "sh", "-c", [[printf '\033[?25l\n  \033[1m%s\033[0m\n  %s' "$1" "$2"; sleep 2.5]], "sh", title, text } } } }
end

-- What both the plugin and its background script need, worked out from the options.
local function with(opts)
  local P = {}
  local position = opts.coach_position or "below"
  if not POSITIONS[position] then error('vex-motions: coach_position must be "below" or "right"', 0) end
  local round_size = opts.round_size or 10
  if opts.round_size == false or type(round_size) ~= "number" or round_size % 1 ~= 0 or round_size < 5 or round_size > 30 then
    error("vex-motions: round_size must be a whole number from 5 to 30", 0)
  end
  if opts.coach_off ~= nil then
    local ids, known = dofile(ROOT .. "/nvim/lua/motions/habits.lua").IDS, {}
    for _, id in ipairs(ids) do known[id] = true end
    local fine = type(opts.coach_off) == "table"
    for i, id in pairs(fine and opts.coach_off or {}) do fine = fine and type(i) == "number" and known[id] end
    if not fine then error("vex-motions: coach_off must be a list of these: " .. table.concat(ids, ", "), 0) end
  end
  P.round_size = ("%d"):format(round_size)
  local home = os.getenv("HOME") or "~"
  local state_dir = opts.state_dir and opts.state_dir:gsub("^~", home) or nil

  -- The coach saves its share of the space when you resize it. See nvim/coach.lua.
  local function coach_share()
    local f = io.open((state_dir or home .. "/.local/state/vex-motions") .. "/coach_" .. position .. ".json", "r")
    local share = f and tonumber(f:read("*a"))
    if f then f:close() end
    return share and share >= 0.1 and share <= 0.9 and share or POSITIONS[position].share
  end

  -- While the coach is on, this file holds the id of the background script that may open it.
  local on_file = (state_dir or home .. "/.local/state/vex-motions") .. "/coach_on"
  function P.on()
    local f = io.open(on_file, "r")
    local id = f and f:read("*a")
    if f then f:close() end
    return id
  end
  function P.turn_off() os.remove(on_file) end

  -- Rex tells only running scripts, not plugins, when a program starts. So while the coach is on, one runs
  -- in the background: see M.watch. A new one replaces the last. `pid` is a Neovim already taken care of.
  function P.turn_on(pid)
    local id = ("%d %s %s"):format(os.time(), os.clock(), tostring({}))
    rex.exec{ "mkdir", "-p", (on_file:match("^(.*)/")) }
    local f = must(io.open(on_file, "w"))
    f:write(id)
    f:close()
    local args = rex.json.encode{ root = ROOT, id = id, pid = pid, nvim = opts.nvim, state_dir = opts.state_dir, coach_position = opts.coach_position, coach_off = opts.coach_off }
    -- Rex runs this without your shell's PATH, so rex may not be on it. But then its server, which is the
    -- same program, is what started this. Tries again for a while, because Rex may still be starting.
    must(rex.exec.start({ "sh", "-c", [[
      rex=$(command -v rex || readlink "/proc/$PPID/exe" || ps -o comm= -p "$PPID")
      for i in 1 2 3 4 5; do "$rex" "$@" && exit; sleep 2; done]], "sh",
      "do", ROOT .. "/watch.lua", "--all", "--autostart=false", "--args", args }, { detach = true }))
  end

  -- Started through your shell with its interactive startup files (~/.zshrc), because that is where
  -- tools such as mise and Homebrew often put nvim on the PATH.
  function P.pane(label, script, env)
    env.MOTIONS_STATE = state_dir
    return rex.layout.block{ flavor = SHELL, label = label, options = {
      env = env, interactive = true,
      exit = { quick_exit_threshold_ms = 5000 }, -- if nvim is missing, leave the error on screen
      command = { opts.nvim or "nvim", "--clean", "-n", "-i", "NONE", "-u", ROOT .. "/nvim/" .. script },
    } }
  end

  -- Opens the coach for the Neovim with this process id, in this pane.
  function P.open_coach(block_id, pid)
    local share, direction = coach_share(), POSITIONS[position].direction
    local split = must(rex.session.new_split{ anchor_id = block_id, direction = direction, side = "after", ratio = 1 - share,
      focus = false, layout = P.pane(COACH, "coach.lua",
        { MOTIONS_PID = pid, MOTIONS_POSITION = position, MOTIONS_SHARE = tostring(share),
          MOTIONS_COACH_OFF = opts.coach_off and table.concat(opts.coach_off, ",") or nil }) })
    local coach = split.block_ids[#split.block_ids]
    keep_ratio(split.split_ids[1], { direction = direction, before_block_id = block_id, after_block_id = coach, ratio = 1 - share })
    return coach
  end
  return P
end

-- Runs in the background while the coach is on, from watch.lua: opens the coach when a Neovim starts.
local FOR_A_MESSAGE = { git = true, gh = true, lazygit = true, jj = true, hg = true } -- they open Neovim for a commit message
function M.watch(args)
  local P, handled = with(args), {}
  if args.pid then handled[tostring(args.pid)] = true end
  local function current() return P.on() == args.id end -- not turned off, or replaced by a newer script
  rex.every(2, function() if not current() then rex.stop(0) end end)
  rex.on("terminal.process_changed", function(ctx, ev)
    if not current() then return rex.stop(0) end
    local front = ev.foreground
    local pid = type(front) == "table" and front.name == "nvim" and tostring(front.pid)
    -- Once for each Neovim, so closing the coach by hand isn't undone.
    if not pid or handled[pid] then return end
    handled[pid] = true
    for _, a in ipairs(type(ev.ancestors) == "table" and ev.ancestors or {}) do
      if FOR_A_MESSAGE[a.name] then return end
    end
    for _, label in ipairs({ PLAY, COACH }) do
      for _, id in ipairs(find_blocks(label, ctx.block_id)) do if id == ctx.block_id then return end end
    end
    -- Let it start, and let the coach of a Neovim that was just closed go away.
    local taken
    for _ = 1, 4 do
      rex.sleep(0.5)
      taken = #find_blocks(COACH, ctx.block_id) > 0
      if not taken then break end
    end
    if taken or not current() or focused_nvim(ctx) ~= pid then return end
    P.open_coach(ctx.block_id, pid)
  end)
end

function M.setup(opts)
  opts = opts or {}
  local P = with(opts)
  if P.on() then pcall(P.turn_on) end -- it was on before Rex restarted, or its config was reloaded

  rex.action{
    name = "vex_motions_play", title = "Vex Motions: Play Today's Round", category = "Vex Motions",
    description = "A few minutes of Vim motion practice in a floating Neovim.",
    keywords = "vim neovim nvim learn practice game train",
    args = {},
    run = function(ctx)
      local open = find_blocks(PLAY)[1]
      if open then must(rex.session.focus_block{ block_id = open }); return { block_id = open } end
      local layer = must(rex.session.new_layer{ bounds = { 0.15, 0.1, 0.7, 0.78 }, focus = true,
        layout = P.pane(PLAY, "play.lua", { MOTIONS_HIDDEN = hidden_chords(), MOTIONS_PID = focused_nvim(ctx),
          MOTIONS_ROUND_SIZE = P.round_size }) })
      return { block_id = layer.block_ids[1] }
    end,
  }

  rex.action{
    name = "vex_motions_coach", title = "Vex Motions: Toggle Coach", category = "Vex Motions",
    description = "Watch Neovim for slow habits and suggest shorter ways. Stays on for each Neovim you open.",
    keywords = "vim neovim nvim hints habits watch",
    args = {},
    run = function(ctx)
      local pid = focused_nvim(ctx)
      if #find_blocks(COACH, ctx.block_id) > 0 or (P.on() and not pid) then
        P.turn_off()
        for _, id in ipairs(find_blocks(COACH)) do must(rex.call("block.close", { session_id = ctx.session_id, block_id = id })) end
        return notice("Vex Motions coach is off", "Toggle it again to turn it on.")
      end
      if not pid then
        P.turn_on()
        return notice("Vex Motions coach is on", "It opens when you start Neovim.")
      end
      P.turn_on(pid)
      return { block_id = P.open_coach(ctx.block_id, pid) }
    end,
  }

  if opts.key then rex.bind(opts.key, "vex_motions_play") end
  if opts.coach_key then rex.bind(opts.coach_key, "vex_motions_coach") end
end

return M
