-- Vex Motions
-- Short daily rounds of Vim motion practice, and a coach that watches for slow habits.
--
--   require("plugins.vex-motions").setup{ key = "cmd+shift+m" }
--
-- Options, all optional:
--   key        bind "Play Today's Round" to this key
--   coach_key  bind "Toggle Coach" to this key
--   coach_position  where the coach opens: "below" your editor (default) or to the "right"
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

-- Our own pane with this label in the current session, if it's open.
local function find_block(label)
  for _, w in ipairs(must(rex.session.view{}).windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.label == label then return b.block_id end
      end
    end
  end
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

function M.setup(opts)
  opts = opts or {}
  local position = opts.coach_position or "below"
  if not POSITIONS[position] then error('vex-motions: coach_position must be "below" or "right"', 0) end
  local home = os.getenv("HOME") or "~"
  local state_dir = opts.state_dir and opts.state_dir:gsub("^~", home) or nil

  -- The coach saves its share of the space when you resize it. See nvim/coach.lua.
  local function coach_share()
    local f = io.open((state_dir or home .. "/.local/state/vex-motions") .. "/coach_" .. position .. ".json", "r")
    local share = f and tonumber(f:read("*a"))
    if f then f:close() end
    return share and share >= 0.1 and share <= 0.9 and share or POSITIONS[position].share
  end

  -- Started through your shell with its interactive startup files (~/.zshrc), because that is where
  -- tools such as mise and Homebrew often put nvim on the PATH.
  local function pane(label, script, env)
    env.MOTIONS_STATE = state_dir
    return rex.layout.block{ flavor = SHELL, label = label, options = {
      env = env, interactive = true,
      exit = { quick_exit_threshold_ms = 5000 }, -- if nvim is missing, leave the error on screen
      command = { opts.nvim or "nvim", "--clean", "-n", "-i", "NONE", "-u", ROOT .. "/nvim/" .. script },
    } }
  end

  rex.action{
    name = "vex_motions_play", title = "Vex Motions: Play Today's Round", category = "Vex Motions",
    description = "A few minutes of Vim motion practice in a floating Neovim.",
    keywords = "vim neovim nvim learn practice game train",
    args = {},
    run = function(ctx)
      local open = find_block(PLAY)
      if open then must(rex.session.focus_block{ block_id = open }); return { block_id = open } end
      local layer = must(rex.session.new_layer{ bounds = { 0.15, 0.1, 0.7, 0.78 }, focus = true,
        layout = pane(PLAY, "play.lua", { MOTIONS_HIDDEN = hidden_chords(), MOTIONS_PID = focused_nvim(ctx) }) })
      return { block_id = layer.block_ids[1] }
    end,
  }

  rex.action{
    name = "vex_motions_coach", title = "Vex Motions: Toggle Coach", category = "Vex Motions",
    description = "Watch the focused Neovim for slow habits and suggest shorter ways.",
    keywords = "vim neovim nvim hints habits watch",
    args = {},
    run = function(ctx)
      local open = find_block(COACH)
      if open then must(rex.call("block.close", { session_id = ctx.session_id, block_id = open })); return end
      local pid = focused_nvim(ctx)
      if not pid then error("Focus a pane that is running Neovim, then try again.", 0) end
      local share = coach_share()
      local split = must(rex.session.new_split{ anchor_id = ctx.block_id, direction = POSITIONS[position].direction,
        side = "after", ratio = 1 - share, focus = false, layout = pane(COACH, "coach.lua",
          { MOTIONS_PID = pid, MOTIONS_POSITION = position, MOTIONS_SHARE = tostring(share) }) })
      local coach = split.block_ids[#split.block_ids]
      keep_ratio(split.split_ids[1], { direction = POSITIONS[position].direction, before_block_id = ctx.block_id,
        after_block_id = coach, ratio = 1 - share })
      return { block_id = coach }
    end,
  }

  if opts.key then rex.bind(opts.key, "vex_motions_play") end
  if opts.coach_key then rex.bind(opts.coach_key, "vex_motions_coach") end
end

return M
