-- The coach panel. Run by the Rex plugin beside your Neovim: MOTIONS_PID is the program in that pane.
if vim.fn.has("nvim-0.11") == 0 then
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "Vex Motions needs Neovim 0.11 or newer.", "Type :q to close this." })
  vim.bo.modified = false -- or :q would refuse
  return
end
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
package.path = here .. "/lua/?.lua;" .. package.path
local store, ui, habits = require("motions.store"), require("motions.ui"), require("motions.habits")
local schedule, activity = require("motions.schedule"), require("motions.activity")
local keymaps, editor = require("motions.keymaps"), require("motions.editor")

ui.options()
local QUIET = tonumber(vim.env.MOTIONS_QUIET_MS) or 1500
local C = { strict = false, paused = false, status = "Looking for Neovim…", noted = 0 }
_G.Motions = C
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_set_current_buf(buf)
vim.wo.wrap, vim.wo.linebreak = true, true
local ns = vim.api.nvim_create_namespace("vex_motions_coach")

local FULL = 14 -- rows the full layout needs; a shorter pane gets the strip
local function draw()
  local strip = vim.o.lines < FULL
  local lines, marks = {}, {}
  local function add(text, hl) lines[#lines + 1] = " " .. text; if hl then marks[#lines] = hl end end
  if not strip then add("") end
  add("Vex Motions coach", "MotionsTitle")
  if not strip then add("") end
  if C.status then add(C.status)
  elseif C.paused then add("Paused")
  elseif C.shown and strip then
    add(("You pressed  %s   →   try  %s"):format(keymaps.label(C.shown.did, C.maps), keymaps.label(C.shown.try, C.maps)), "MotionsGood")
    add(C.shown.why .. ". Added to your next round.")
  elseif C.shown then
    add("You pressed  " .. keymaps.label(C.shown.did, C.maps))
    add("Try          " .. keymaps.label(C.shown.try, C.maps), "MotionsGood")
    add("")
    add(C.shown.why)
    add("")
    add("Added to your next round.", "MotionsDim")
  else add("Watching. Edit as usual.") end
  if C.remapped then if not strip then add("") end; add("Not watching keys a plugin or mapping changed: " .. C.remapped, "MotionsDim") end
  add("")
  local strict, pause = "strict " .. (C.strict and "on: 4th repeat is blocked" or "off"), C.paused and "resume" or "pause"
  if strip then add(("s %s   p %s   q close"):format(strict, pause), "MotionsDim") else
    add("s  " .. strict, "MotionsDim")
    add("p  " .. pause, "MotionsDim")
    add("q  close", "MotionsDim")
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  for row, hl in pairs(marks) do vim.api.nvim_buf_set_extmark(buf, ns, row - 1, 0, { line_hl_group = hl }) end
end

local function inject()
  local f = assert(io.open(here .. "/lua/motions/observer.lua", "rb"))
  local source = f:read("*a")
  f:close()
  local me = vim.rpcrequest(C.chan, "nvim_get_api_info")[1]
  return vim.rpcrequest(C.chan, "nvim_exec_lua", source, { me, C.strict, C.meanings })
end
local function remove()
  pcall(vim.rpcrequest, C.chan, "nvim_exec_lua", "vim.on_key(nil, vim.api.nvim_create_namespace('vex_motions_coach'))", {})
end

local off = {} -- suggestions to leave out
for id in (vim.env.MOTIONS_COACH_OFF or ""):gmatch("[^,]+") do off[id] = true end

local function attach(path)
  local chan = editor.connect(path)
  if not chan then return false end
  C.chan = chan
  -- Your simple remaps: understood while watching, used in suggestions, and offered to the game.
  local got, maps = pcall(vim.rpcrequest, chan, "nvim_exec_lua", keymaps.QUERY, {})
  C.maps = got and maps or { n = {}, o = {}, i = {} }
  if got then store.save("keymaps.json", maps) end
  C.meanings = { n = vim.empty_dict(), o = vim.empty_dict() }
  for mode, m in pairs(C.meanings) do
    for lhs in pairs(C.maps[mode]) do m[lhs] = keymaps.meaning(C.maps, mode, lhs) end
  end
  if not pcall(inject) then remove(); vim.fn.chanclose(chan); C.chan = nil; return false end
  local names = vim.rpcrequest(chan, "nvim_exec_lua", [[
    local out = {}
    for k in ("h j k l w b e x 0 ^ $"):gmatch("%S+") do if vim.fn.maparg(k, "n") ~= "" and not (...)[k] then out[#out + 1] = k end end
    return table.concat(out, " ")]], { C.meanings.n })
  C.remapped = names ~= "" and names or nil
  -- Don't suggest a key that opens a file browser, say, in this editor.
  for key, id in pairs({ ["-"] = "k_caret", ["+"] = "j_caret" }) do
    local mapped = vim.rpcrequest(chan, "nvim_call_function", "maparg", { key, "n" }) ~= ""
    if mapped and not C.meanings.n[key] or not keymaps.translate(key, C.maps) then off[id] = true end
  end
  C.status = nil
  return true
end

local function remember(finding)
  local data = store.load("habits.json", { skills = {} })
  local h = data.skills[finding.skill] or { count = 0 }
  h.count, h.last = h.count + 1, schedule.today()
  data.skills[finding.skill] = h
  store.save("habits.json", data)
  C.noted = C.noted + 1
end

-- Show a finding only once the person pauses, so nothing moves while they type.
local detector, timer = habits.new(off), vim.uv.new_timer()
C.activity = activity.new()
local function save_totals() C.activity:save(schedule.today()) end
local saving, SAVE = vim.uv.new_timer(), tonumber(vim.env.MOTIONS_SAVE_MS) or 30000
saving:start(SAVE, SAVE, vim.schedule_wrap(save_totals))
function MotionsEvent(ev)
  if C.paused then return end
  local finding, cmd = detector:feed(ev)
  C.activity:note(C.strict, finding, cmd)
  C.pending = finding or C.pending
  if not C.pending then return end
  timer:start(QUIET, 0, vim.schedule_wrap(function()
    if not C.pending then return end
    C.shown, C.pending = C.pending, nil
    remember(C.shown)
    draw()
  end))
end

-- Remember the size you drag this pane to, as its share of the split it opened in. Rex knows the exact
-- share. The size in rows would mislead: it changes while the pane opens, and when it's zoomed.
local AXIS = { below = "vertical", right = "horizontal" }
local position, kept = vim.env.MOTIONS_POSITION, tonumber(vim.env.MOTIONS_SHARE)
local settle = vim.uv.new_timer()
local function my_split(node) -- the split this pane is the second half of, or nil
  local s = type(node) == "table" and node.split
  if not s then return nil end
  if s.after.block_id == vim.env.REX_BLOCK then return s end
  return my_split(s.before) or my_split(s.after)
end
local function keep_share(out)
  local ok, view = pcall(vim.json.decode, out.stdout or "", { luanil = { object = true } })
  if out.code ~= 0 or not ok then return end
  for _, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      local s = my_split(layer.layout)
      if s and s.direction == AXIS[position] then
        local share = math.max(0.1, math.min(0.9, 1 - s.ratio))
        if math.abs(share - kept) > 0.002 then kept = share; store.save("coach_" .. position .. ".json", share) end
      end
    end
  end
end
local function measure()
  if not (kept and AXIS[position] and vim.env.REX_BLOCK) then return end
  settle:start(200, 0, vim.schedule_wrap(function()
    pcall(vim.system, { "rex", "api", "call", "-s", vim.env.REX_BLOCK, "session.view" }, { text = true, timeout = 5000 },
      vim.schedule_wrap(keep_share))
  end))
end
vim.api.nvim_create_autocmd("VimResized", { callback = function() draw(); measure() end })

local function key(lhs, fn) vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true }) end
key("q", function() vim.cmd("qall!") end)
key("s", function() if C.chan then C.strict = not C.strict; if not C.paused then pcall(inject) end; draw() end end)
key("p", function()
  if not C.chan then return end
  C.paused = not C.paused
  C.pending = nil
  if C.paused then remove(); save_totals() else pcall(inject) end
  draw()
end)
vim.api.nvim_create_autocmd("VimLeavePre", { callback = function() save_totals(); if C.chan then remove() end end })

-- Close along with the editor.
local function closed() C.chan = nil; vim.schedule(function() vim.cmd("qall!") end) end
local poll
if vim.fn.exists("##ChanClose") == 1 then
  vim.api.nvim_create_autocmd("ChanClose", { callback = function()
    if C.chan and vim.v.event.info.id == C.chan then closed() end
  end })
else -- before Neovim 0.13, nothing announces a closed connection, so look for it
  poll = vim.uv.new_timer()
  poll:start(500, 500, vim.schedule_wrap(function()
    if C.chan and vim.tbl_isempty(vim.api.nvim_get_chan_info(C.chan)) then closed() end
  end))
end

draw()
local function look(tries)
  local paths = editor.sockets(vim.env.MOTIONS_PID or "")
  if #paths == 0 and tries > 1 then return vim.defer_fn(function() look(tries - 1) end, 250) end -- it may still be starting
  if #paths > 1 then
    local menu = { "Which Neovim should I watch?" }
    for i, p in ipairs(paths) do menu[#menu + 1] = i .. ". process " .. p:match("nvim%.(%d+)%.0$") end
    paths = { paths[vim.fn.inputlist(menu)] }
  end
  if not (paths[1] and attach(paths[1])) then
    C.status = "Couldn't connect to that Neovim. It needs version 0.11 or newer, on this machine, started without --listen."
  end
  draw()
end
vim.schedule(function() look(12) end)
