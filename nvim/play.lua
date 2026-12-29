-- The game. Run by init.lua as: nvim --clean -n -i NONE -u play.lua
if vim.fn.has("nvim-0.11") == 0 then
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "Vex Motions needs Neovim 0.11 or newer.", "Type :q to close this." })
  return
end
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
package.path = here .. "/lua/?.lua;" .. package.path

local judge, schedule = require("motions.judge"), require("motions.schedule")
local rounds, skills = require("motions.round"), require("motions.skills")
local store, ui, credit = require("motions.store"), require("motions.ui"), require("motions.credit")
local keymaps, editor, challenges = require("motions.keymaps"), require("motions.editor"), require("motions.challenges")

local api = vim.api
local MAX_REPEAT = 3
local SLOW = { h = true, j = true, k = true, l = true, ["<Up>"] = true, ["<Down>"] = true, ["<Left>"] = true, ["<Right>"] = true }

math.randomseed(tonumber(vim.env.MOTIONS_SEED) or vim.uv.hrtime() % 2147483647)
local G = { state = "start", day = tonumber(vim.env.MOTIONS_DAY) or schedule.today() }
do -- the plugin checks this too, but the game must never fail to start over it
  local n = tonumber(vim.env.MOTIONS_ROUND_SIZE)
  G.round_size = n and n % 1 == 0 and n >= 5 and n <= 30 and n or rounds.SIZE
end
_G.Motions = G -- the tests look in here

local progress, damaged = store.load("progress.json", { skills = {} })
progress.settings = progress.settings or {}
G.progress = progress

local blocked = {}
G.blocked = blocked
do -- skills whose keys Rex takes before Neovim sees them
  local hidden = {}
  for chord in (vim.env.MOTIONS_HIDDEN or ""):gmatch("[^,]+") do hidden[chord] = true end
  for _, s in ipairs(skills.list) do
    for _, c in ipairs(s.chords or {}) do if hidden[c] then blocked[s.id] = true end end
  end
end

-- Your own keys: read from the Neovim this was opened from, if any, and remembered for next time.
local yours
do
  local path = vim.env.MOTIONS_PID and editor.sockets(vim.env.MOTIONS_PID)[1]
  local chan = path and editor.connect(path)
  if chan then
    local ok, maps = pcall(vim.rpcrequest, chan, "nvim_exec_lua", keymaps.QUERY, {})
    if ok then store.save("keymaps.json", maps) end
    pcall(vim.fn.chanclose, chan)
  end
  yours = store.load("keymaps.json", nil, "n")
  if keymaps.count(yours) == 0 then yours = nil end
end
local function my_keys() return progress.settings.my_keys and yours or nil end
local function in_my_keys(keys)
  local maps = my_keys()
  return maps and keymaps.translate(keys, maps) or keys
end
local function answer(ch) return in_my_keys(ch.solution) end
local function label(s) return keymaps.label(s.keys, my_keys()) end

-- Typed keys that mean h, j, k, l or an arrow, with whichever keys are in use.
local slow
local function use_keys()
  local maps = my_keys()
  keymaps.apply(maps)
  slow = vim.deepcopy(SLOW)
  for lhs in pairs(maps and maps.n or {}) do slow[lhs] = SLOW[keymaps.meaning(maps, "n", lhs)] end
end
use_keys()

ui.options()
local screen = ui.open()
local show_feedback, show_challenge, show_summary, show_progress, welcome, start_round, load_text_again

local function map(buf, lhs, fn, modes)
  for _, k in ipairs(type(lhs) == "table" and lhs or { lhs }) do
    vim.keymap.set(modes or "n", k, fn, { buffer = buf, nowait = true, silent = true })
  end
end
local function quit() vim.cmd("qall!") end
local function speech_line() return "v voice " .. (progress.settings.voice and "on" or "off") end
local function toggle_voice(redraw)
  return function()
    progress.settings.voice = not progress.settings.voice or nil
    store.save("progress.json", progress)
    redraw()
  end
end
local function keys_line() return "k my keys " .. (my_keys() and "on" or "off") end
-- Returns a line to show, explaining what changed.
local function toggle_keys()
  if not yours then
    return "No simple remaps found yet. Open the game from a pane running your Neovim, and I'll read them."
  end
  progress.settings.my_keys = not progress.settings.my_keys or nil
  store.save("progress.json", progress)
  use_keys()
  return my_keys() and ("Using %d of your own mappings."):format(keymaps.count(yours)) or "Using Vim's standard keys."
end
local function speak(text)
  if progress.settings.voice and vim.fn.executable("say") == 1 then vim.fn.jobstart({ "say", text }) end
end

local function challenge_footer(note)
  local e, s = G.round:current(), skills.by_id[G.round:current().skill]
  local ch, lines = e.challenge, {}
  if ch.result and #ch.result == #G.before then
    for i, l in ipairs(ch.result) do
      if l ~= G.before[i] then lines[1] = "becomes:  “" .. l .. "”"; break end
    end
  end
  if e.teach or G.help == 2 then
    lines[#lines + 1] = { "type:     " .. ui.pretty(answer(ch)) .. "     (" .. s.say .. ")", "MotionsGood" }
  elseif G.help == 1 then
    lines[#lines + 1] = "hint:     " .. s.say
  end
  if note then lines[#lines + 1] = note end
  local tab = G.round.placement and not G.outcome and "Tab don't know, skip" or e.teach and "" or G.help == 0 and "Tab hint" or G.help == 1 and "Tab show me" or ""
  lines[#lines + 1] = { "Backspace restart   " .. tab .. (tab ~= "" and "   " or "") .. ":q quit", "MotionsDim" }
  screen:footer(lines)
end

-- Back to plain normal mode, from a selection or a recording.
local function settle()
  if api.nvim_get_mode().mode ~= "n" then vim.cmd("normal! \27") end
  if vim.fn.reg_recording() ~= "" then vim.cmd("normal! q") end
end

local function load_text()
  settle()
  local e = G.round:current()
  local buf = screen:text(e.challenge)
  G.buf, G.keys, G.typed, G.run, G.run_key = buf, {}, {}, 0, nil
  G.before = api.nvim_buf_get_lines(buf, 0, -1, false) -- not e.challenge.lines: some start with edits made
  map(buf, "<BS>", function() G.restarts = G.restarts + 1; load_text_again() end, { "n", "x" })
  map(buf, "<Tab>", function()
    if G.round.placement and not G.outcome then return G.finish("miss") end
    if e.teach or G.help == 2 then return end
    G.help = G.help + 1
    load_text_again()
  end, { "n", "x" })
  if not e.challenge.record then map(buf, "q", function() end) end -- no accidental macro recording
end
function load_text_again() load_text(); challenge_footer() end

local function open_challenge()
  local r = G.round
  local e = r:current()
  G.help, G.restarts, G.state = 0, 0, "challenge"
  local tag = G.outcome and "practice: your first result is kept" or r.placement and "finding your level" or e.teach and "new: " .. label(skills.by_id[e.skill]) or e.again and "once more" or ""
  screen:header({ { ("Vex Motions   %d/%d   %s"):format(r.index, #r.queue, tag), "MotionsDim" }, "", { e.challenge.prompt, "MotionsTitle" } })
  load_text_again()
end
-- G.outcome is how the first solve went, and the only one recorded. While it's set, any more tries at
-- the same challenge are practice.
function show_challenge() G.outcome = nil; open_challenge() end

-- Save the result, then show the next screen.
function G.finish(outcome)
  local more = G.round:finish(outcome)
  store.save("progress.json", progress)
  if more then return show_challenge() end
  if G.round.placement then progress.placed = true else progress.last_round = G.day end
  store.save("progress.json", progress)
  show_summary()
end

local function solved()
  local e = G.round:current()
  local par = judge.par(answer(e.challenge))
  local outcome = G.help == 2 and "miss" or G.help == 1 and "hint"
    or not credit.used(e.skill, G.typed, my_keys()) and "other"
    or (#G.keys > par + schedule.SLACK or G.restarts > 0) and "long" or "clean"
  G.outcome = G.outcome or outcome
  show_feedback(e, par, outcome)
end

function show_feedback(e, par, outcome)
  G.state = "feedback"
  local s, mine = skills.by_id[e.skill], ui.pretty(table.concat(G.keys))
  local function redraw()
    local lines = {}
    if #G.keys <= par and outcome ~= "other" then
      lines[1] = { ("✓  %s     %d key%s"):format(mine, #G.keys, #G.keys == 1 and "" or "s"), "MotionsGood" }
    else
      lines[1] = { ("✓  you   %s     %d key%s"):format(mine, #G.keys, #G.keys == 1 and "" or "s"), "MotionsGood" }
      lines[2] = ("   try   %s     %d key%s"):format(ui.pretty(answer(e.challenge)), par, par == 1 and "" or "s")
    end
    local shorter = e.challenge.shorter and in_my_keys(e.challenge.shorter)
    if shorter and #G.keys > judge.par(shorter) then
      lines[#lines + 1] = ("   shorter   %s     %d key%s"):format(ui.pretty(shorter), judge.par(shorter), judge.par(shorter) == 1 and "" or "s")
    end
    lines[#lines + 1] = "   " .. label(s) .. ":  " .. s.say
    lines[#lines + 1] = { "Space next   Backspace again   " .. speech_line() .. "   q quit", "MotionsDim" }
    screen:footer(lines)
  end
  redraw()
  vim.bo[G.buf].modifiable = false
  map(G.buf, { "<Space>", "<CR>" }, function() G.finish(G.outcome) end)
  map(G.buf, "<BS>", open_challenge)
  map(G.buf, "<Tab>", function() end)
  map(G.buf, "v", toggle_voice(redraw))
  map(G.buf, "q", quit)
  speak(s.say)
end

function show_summary()
  local r, lines = G.round, {}
  G.state = "summary"
  if r.placement then
    local known, names = 0, {}
    for _, s in ipairs(skills.list) do
      if progress.skills[s.id] and progress.skills[s.id].box >= 3 then known = known + 1; names[#names + 1] = label(s) end
    end
    screen:header({ { "Vex Motions   your starting point", "MotionsDim" }, "", { known == 0 and "Starting from the beginning" or ("You already know %d of %d skills"):format(known, #skills.list), "MotionsTitle" } })
    for i = 1, #names, 3 do lines[#lines + 1] = table.concat(vim.list_slice(names, i, i + 2), "    ") end
    if known > 0 then lines[#lines + 1] = ""; lines[#lines + 1] = "These come back now and then, just to check." end
  else
    screen:header({ { "Vex Motions   round done", "MotionsDim" }, "", { "That's today's practice", "MotionsTitle" } })
    local words = { clean = "from memory", long = "solved the long way", other = "solved another way", hint = "needed a hint", miss = "needed the answer" }
    for _, s in ipairs(skills.list) do
      if r.results[s.id] then
        local days = progress.skills[s.id].due - G.day
        lines[#lines + 1] = ("%-16s %-20s back %s"):format(label(s), words[r.results[s.id]],
          days <= 1 and "tomorrow" or "in " .. days .. " days")
      end
    end
  end
  local buf = screen:page(lines)
  local function footer(note)
    screen:footer({ note or "", { (r.placement and "Space first round" or "Space another round") .. "   " .. keys_line() .. "   p progress   q quit", "MotionsDim" } })
  end
  footer()
  map(buf, "k", function() footer(toggle_keys()) end)
  map(buf, { "<Space>", "<CR>" }, function() start_round(false) end)
  map(buf, "p", function() show_progress(show_summary) end)
  map(buf, "q", quit)
end

-- back: shows the screen this was opened from.
function show_progress(back)
  G.state = "progress"
  screen:header({ { "Vex Motions   your progress", "MotionsDim" }, "", { "Skills, and habits in real work", "MotionsTitle" } })
  local buf = screen:page(require("motions.progress").lines({ progress = progress, day = G.day, blocked = blocked, label = label,
    activity = store.load("activity.json", { days = {} }, "days") }))
  screen:footer({ "", { "j k scroll   p back   q quit", "MotionsDim" } })
  map(buf, { "p", "<BS>" }, back)
  map(buf, "q", quit)
end

function start_round(placement)
  local habits = {}
  local since = progress.last_round or 0
  for id, h in pairs(store.load("habits.json", { skills = {} }).skills) do
    if skills.by_id[id] and type(h) == "table" and (h.last or 0) >= since then habits[id] = true end
  end
  -- Some layouts leave a built-in key with no way to press it. Don't ask for those.
  local maps, skip = my_keys(), vim.deepcopy(blocked)
  local function usable(ch) return not maps or keymaps.translate(ch.solution, maps) ~= nil end
  for _, s in ipairs(skills.list) do
    if #vim.tbl_filter(usable, challenges.for_skill(s.id)) == 0 then skip[s.id] = true end
  end
  G.round = rounds.new({ progress = progress, day = G.day, rand = math.random, habits = habits, blocked = skip,
    placement = placement, usable = usable, size = G.round_size })
  show_challenge()
end

function welcome()
  G.state = "welcome"
  screen:header({ { "Vex Motions", "MotionsDim" }, "", { "Learn Vim motions a few minutes a day", "MotionsTitle" } })
  local lines = {
    "First, 12 quick challenges to find your level.",
    "Solve what you can. Press Tab to skip anything you don't know.",
    "",
    "Any keys that reach the goal are right.",
  }
  if damaged then vim.list_extend(lines, { "", "Your saved progress couldn't be read. It was kept as:", damaged }) end
  local buf = screen:page(lines)
  local function footer(note)
    screen:footer({ note or "", { "Space start   s skip, I'm new to Vim   " .. keys_line() .. "   p progress   q quit", "MotionsDim" } })
  end
  footer()
  map(buf, "k", function() footer(toggle_keys()) end)
  map(buf, { "<Space>", "<CR>" }, function() start_round(true) end)
  map(buf, "p", function() show_progress(welcome) end)
  map(buf, "s", function() progress.placed = true; start_round(false) end)
  map(buf, "q", quit)
end

-- Count typed keys, and stop hjkl/arrow repeats: having to use another route is what builds the habit.
local dropping = false
vim.on_key(function(_, typed)
  if G.state ~= "challenge" then dropping = false; return end
  -- The rest of a mapping (the j of gj) arrives with nothing typed: drop it along with its start.
  if not typed or typed == "" then return dropping and "" or nil end
  dropping = false
  local key, mode = vim.fn.keytrans(typed), api.nvim_get_mode().mode
  if (key == "<Tab>" or key == "<BS>") and mode:find("^[nvV\22]") then return end
  if mode == "n" then
    if slow[key] and G.round:current().skill ~= "hjkl" then
      G.run = G.run_key == key and G.run + 1 or 1
      G.run_key = key
      if G.run > MAX_REPEAT then
        vim.schedule(function() if G.state == "challenge" then challenge_footer("There's a bigger jump than " .. key .. ". Which one?") end end)
        dropping = true
        return ""
      end
    else
      G.run, G.run_key = 0, nil
    end
  end
  vim.list_extend(G.keys, keymaps.tokens(key))
  G.typed[#G.typed + 1] = { key = key, mode = mode }
end, api.nvim_create_namespace("vex_motions_play"))

api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "InsertLeave", "ModeChanged", "RecordingLeave" }, {
  callback = function()
    vim.schedule(function()
      if G.state == "challenge" and api.nvim_win_is_valid(screen.main) and api.nvim_win_get_buf(screen.main) == G.buf
        and judge.reached(G.buf, screen.main, G.round:current().challenge) then solved() end
    end)
  end,
})
-- Before Neovim 0.13, startup moves to the top window after this file runs, without firing WinEnter.
api.nvim_create_autocmd("VimEnter", { once = true, callback = function() api.nvim_set_current_win(screen.main) end })
api.nvim_create_autocmd("WinEnter", { callback = function()
  vim.schedule(function() if api.nvim_win_is_valid(screen.main) then api.nvim_set_current_win(screen.main) end end)
end })
api.nvim_create_autocmd("QuitPre", { callback = function()
  G.state = "quitting" -- goal checks already queued must not touch windows that are closing
  quit() -- directly: a second, scheduled quit would interrupt the first
end })

if progress.placed then start_round(false) else welcome() end
