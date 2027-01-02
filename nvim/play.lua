-- The game. Run by init.lua as: nvim --clean -n -i NONE -u play.lua
if vim.fn.has("nvim-0.11") == 0 then
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "Vex Motions needs Neovim 0.11 or newer.", "Type :q to close this." })
  vim.bo.modified = false -- or :q would refuse
  return
end
if vim.o.lines < 6 then -- no room for three windows
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "Vex Motions needs a taller pane. Type :q, then open it in one." })
  vim.bo.modified = false -- or :q would refuse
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
  vim.o.timeoutlen = maps and 300 or 1000 -- typing j shouldn't seem stuck if you've mapped jk
  slow = vim.deepcopy(SLOW)
  for lhs in pairs(maps and maps.n or {}) do slow[lhs] = SLOW[keymaps.meaning(maps, "n", lhs)] end
end
use_keys()

ui.options()
local screen = ui.open()
local show_feedback, show_challenge, end_round, show_summary, show_progress, welcome, start_round, load_text_again

local function map(buf, lhs, fn, modes)
  for _, k in ipairs(type(lhs) == "table" and lhs or { lhs }) do
    vim.keymap.set(modes or "n", k, fn, { buffer = buf, nowait = true, silent = true })
  end
end
local function quit() vim.cmd("qall!") end
local function keys_line() return "m my keys " .. (my_keys() and "on" or "off") end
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
  vim.cmd("stopinsert") -- Ctrl-O from insert mode goes back to it, even if the mode now is n
  if vim.fn.reg_recording() ~= "" then vim.cmd("normal! q") end
end

-- Where the terminal can tell Ctrl-I from Tab, it still jumps, or does what you mapped it to.
local function own(mode, key) return keymaps.meaning(my_keys() or {}, mode, key) end
local function jump_key(buf)
  for _, mode in ipairs({ "n", "x" }) do
    if not own(mode, "<C-I>") then vim.keymap.set(mode, "<C-i>", "<C-i>", { buffer = buf }) end
  end
end

local function load_text()
  settle()
  local e = G.round:current()
  local buf = screen:text(e.challenge)
  G.buf, G.keys, G.typed, G.run, G.run_key = buf, {}, {}, 0, nil
  G.internal = false
  G.before = api.nvim_buf_get_lines(buf, 0, -1, false) -- not e.challenge.lines: some start with edits made
  local function restart() G.restarts = G.restarts + 1; load_text_again() end
  G.reload = restart
  map(buf, "<BS>", restart, { "n", "x", "s" })
  map(buf, "<Tab>", function()
    if G.round.placement and not G.outcome then return G.finish("miss") end
    if e.teach or G.help == 2 then return end
    G.help = G.help + 1
    load_text_again()
  end, { "n", "x", "s" })
  jump_key(buf)
  if not e.challenge.record then -- no accidental macro recording
    for _, mode in ipairs({ "n", "x" }) do
      if not own(mode, "q") then map(buf, "q", function() end, mode) end
    end
  end
end
-- Whether the pane has been made too short for this challenge.
local function too_short() return G.round:current().skill == "half_page" and not screen:has_half_page() end
function load_text_again()
  if too_short() then -- go on to the next one, keeping the result if it was solved before
    if G.outcome then return G.finish(G.outcome) end
    return show_challenge()
  end
  load_text()
  challenge_footer()
end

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
function show_challenge()
  G.outcome = nil
  if too_short() and not G.round:drop("half_page") then return end_round() end
  open_challenge()
end

-- Save the result, then show the next screen.
function G.finish(outcome)
  local more = G.round:finish(outcome)
  store.save("progress.json", progress)
  if more then return show_challenge() end
  end_round()
end
function end_round()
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
  if screen:reading(api.nvim_get_current_win()) then api.nvim_set_current_win(screen.main) end -- or Space wouldn't go on
  show_feedback(e, par, outcome)
end

function show_feedback(e, par, outcome)
  G.state = "feedback"
  local s, mine = skills.by_id[e.skill], ui.pretty(table.concat(G.keys))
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
  screen.solved = true
  local own_q = own("n", "q") or own("x", "q")
  lines[#lines + 1] = { "Space next   Backspace again   " .. (own_q and ":q" or "q") .. " quit", "MotionsDim" }
  screen:footer(lines)
  local after, cursor = api.nvim_buf_get_lines(G.buf, 0, -1, false), api.nvim_win_get_cursor(screen.main)
  G.reload = function()
    G.buf = screen:text(nil, e.challenge)
    api.nvim_buf_set_lines(G.buf, 0, -1, false, after)
    api.nvim_win_set_cursor(screen.main, cursor)
    show_feedback(e, par, outcome)
  end
  vim.bo[G.buf].modifiable = false
  jump_key(G.buf)
  map(G.buf, { "<Space>", "<CR>" }, function() G.finish(G.outcome) end, { "n", "x" })
  map(G.buf, "<BS>", open_challenge, { "n", "x", "s" })
  map(G.buf, "<Tab>", function() end, { "n", "x", "s" })
  map(G.buf, "q", own_q and function() end or quit, { "n", "x" }) -- one press too many of your own q must not quit
end

function show_summary()
  local r, lines = G.round, {}
  settle()
  G.state, G.reload = "summary", show_summary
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
    local scroll = #lines > api.nvim_win_get_height(screen.main) and "j k scroll   " or ""
    screen:footer({ note or "", { scroll .. (r.placement and "Space first round" or "Space another round") .. "   " .. keys_line() .. "   p progress   q quit", "MotionsDim" } })
  end
  footer()
  map(buf, "m", function() footer(toggle_keys()) end)
  map(buf, { "<Space>", "<CR>" }, function() start_round(false) end)
  map(buf, "p", function() show_progress(show_summary) end)
  map(buf, "q", quit)
end

-- back: shows the screen this was opened from.
function show_progress(back)
  G.state, G.reload = "progress", function() show_progress(back) end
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
  if not screen:has_half_page() then skip.half_page = true end
  G.round = rounds.new({ progress = progress, day = G.day, rand = math.random, habits = habits, blocked = skip,
    placement = placement, usable = usable, size = G.round_size })
  show_challenge()
end

function welcome()
  G.state, G.reload = "welcome", welcome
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
  map(buf, "m", function() footer(toggle_keys()) end)
  map(buf, { "<Space>", "<CR>" }, function() start_round(true) end)
  map(buf, "p", function() show_progress(welcome) end)
  map(buf, "s", function() progress.placed = true; start_round(false) end)
  map(buf, "q", quit)
end

-- Count typed keys, and stop hjkl/arrow repeats: having to use another route is what builds the habit.
local dropping, looked_up, repairing = false, false, false
local function tick() return api.nvim_buf_is_valid(G.buf) and api.nvim_buf_get_changedtick(G.buf) end
-- Takes back what was typed since then, along with its effect on the repeat limit.
local function drop_from(from)
  if G.typed[from] then G.run, G.run_key = unpack(G.typed[from].run) end
  for _ = from, #G.typed do
    for _ = 1, table.remove(G.typed).size do table.remove(G.keys) end
  end
end
-- Whether a command such as f takes the next key, whatever it is.
local function waiting() return (select(3, credit.commands(G.typed, my_keys()))) end
-- Whether the cursor isn't where it was before this key. While typing text it can shift by itself.
local function moved_since(ev)
  return ev.mode:find("^[nvV\22]") and not ev.mode:find("^ni") and api.nvim_win_is_valid(screen.main) and api.nvim_win_get_buf(screen.main) == G.buf
    and not vim.deep_equal(ev.at, api.nvim_win_get_cursor(screen.main))
end
-- Looking something up isn't an attempt: forget the command that did it, unless it changed the text or
-- moved the cursor too. If only its selection did, that part stays.
-- from: where it starts, if that isn't the start of the last command or its selection.
local function forget(from)
  -- What a macro does again wasn't typed: the last thing typed is the @a that played it.
  if G.state ~= "challenge" or looked_up or #G.typed == 0 or vim.fn.reg_executing() ~= "" then return end
  local start, own = credit.last_start(G.typed, my_keys())
  from = from or moved_since(G.typed[start]) and own or start
  if G.typed[from].tick ~= tick() or moved_since(G.typed[from]) then return end
  looked_up = true
  drop_from(from)
end
vim.on_key(function(_, typed)
  if G.state ~= "challenge" or api.nvim_get_current_buf() ~= G.buf then
    dropping, G.internal = false, false
    if typed and typed ~= "" and vim.fn.getcmdwintype() ~= "" then
      G.last_there = vim.fn.keytrans(typed)
      -- Enter there runs its line, unless it ends a command such as :q.
      G.ran = keymaps.plain(vim.fn.keytrans(typed)) == "<CR>" and api.nvim_get_mode().mode:find("^[ni]") and vim.fn.getline(".") or nil
    end
    return
  end
  -- The rest of a mapping (the j of gj) arrives with nothing typed: drop it along with its start.
  if not typed or typed == "" then return dropping and "" or nil end
  dropping = false
  local key, mode = vim.fn.keytrans(typed), api.nvim_get_mode().mode
  -- A keypad key is what it stands for, unless you mapped it. A command such as f takes it without mappings.
  local kind = mode:find("^no") and "o" or mode:find("^[vV\22]") and "x" or mode:sub(1, 1)
  -- Your mapping of the key it stands for doesn't apply to it either.
  local plain = false
  if not own(kind, key) or waiting() then
    local name = keymaps.plain(key)
    key, plain = name, name ~= key
  end
  -- From 0.13, leaving the command-line window can feed <Cmd>...<CR> back as if it was typed, along with
  -- the keys after it.
  if key == "<Cmd>" then G.internal = true; return end
  if G.internal then
    local rest = key:match("^.-<CR>(.*)$")
    if rest then G.internal = false end
    if not rest or rest == "" then return end
    key = rest
  end
  -- The game's own keys, and the q that does nothing. Not the ones a command such as f takes first.
  local ours = not mode:find("^no") and not waiting() and ((key == "<Tab>" or key == "<BS>") and mode:find("^[nvV\22sS\19]")
    or key == "q" and mode:find("^[nvV\22]") and not G.round:current().challenge.record and not own(mode:sub(1, 1) == "n" and "n" or "x", "q"))
  -- They aren't part of the answer, unless they cancel a count or register: 2qj isn't 2j.
  if ours and not select(2, credit.commands(G.typed, my_keys())) then return end
  local last = G.typed[#G.typed]
  if last and last.mode:find("^[nvV\22]") and (mode:find("^[nvV\22]") or last.mode:find("^ni")) then -- K that found nothing opened nothing
    local cmds, unfinished = credit.commands(G.typed, my_keys())
    local k = cmds[#cmds]
    if not unfinished and k and k.key == "K" then forget(mode:find("^[vV\22]") and k.from or nil) end -- a selection may still be there
  end
  local run = { G.run, G.run_key }
  if mode == "n" then
    if (plain and SLOW or slow)[key] and G.round:current().skill ~= "hjkl" and not waiting() then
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
  local tokens = keymaps.tokens(key)
  vim.list_extend(G.keys, tokens)
  G.typed[#G.typed + 1] = { key = ours and "<Esc>" or key, mode = mode, plain = plain, size = #tokens, tick = tick(), at = api.nvim_win_get_cursor(0), run = run }
  looked_up = false
end, api.nvim_create_namespace("vex_motions_play"))

-- It went to a help or man page, or was a Ctrl-W that missed it and went to the header or footer. Only
-- entering those counts, as drawing them can fire BufWinEnter.
local function strayed()
  local cmds = credit.commands(G.typed, my_keys())
  local last = cmds[#cmds]
  if not last or last.key ~= "<C-W>" then return end
  if last.visual then screen.reselect = true end
  forget(last.visual and last.from)
end
api.nvim_create_autocmd({ "WinEnter", "BufWinEnter" }, { callback = function(ev)
  local win = api.nvim_get_current_win()
  if screen:reading(win) then forget()
  elseif G.state == "challenge" and ev.event == "WinEnter" and (win == screen.head_win or win == screen.foot_win) then strayed() end
end })
-- It closed one from the text.
api.nvim_create_autocmd("WinClosed", { callback = function(ev)
  screen:closing(tonumber(ev.match))
  if not repairing and api.nvim_get_current_buf() == G.buf and screen:reading(tonumber(ev.match)) then forget() end
end })
-- It found nothing, or was cancelled.
local LOOKUP = { help = true, helpclose = true, helpgrep = true, lhelpgrep = true, Man = true }
local function is_lookup(line)
  local ok, cmd = pcall(api.nvim_parse_cmd, (line:gsub("^[%s:%d,.$%%'<>+-]+", "")), {})
  return ok and LOOKUP[cmd.cmd] and (cmd.nextcmd or "") == ""
end
-- Ctrl-C in the command-line window goes back to the command line. If that's cancelled too, nothing was done.
api.nvim_create_autocmd("CmdwinLeave", { callback = function() G.back_from = G.state == "challenge" and G.last_there == "<C-C>" and #G.typed + 1 or nil end })
api.nvim_create_autocmd("CmdlineLeave", { callback = function()
  local from = G.back_from
  G.back_from = nil
  if G.state ~= "challenge" or not from or not vim.v.event.abort then return end
  drop_from(from)
  looked_up = true
end })
api.nvim_create_autocmd("CmdlineLeave", { pattern = ":", callback = function()
  if api.nvim_get_current_buf() == G.buf and is_lookup(vim.fn.getcmdline()) then forget() end
end })
-- What counts of the command-line window is the command it runs, not what opened it. From 0.13 that command
-- is typed again. Before, add it here.
local CANCELS_OPERATOR = vim.fn.has("nvim-0.13") == 1
api.nvim_create_autocmd("CmdwinEnter", { callback = function()
  G.ran, G.pending = nil, nil
  if G.state ~= "challenge" then return end
  local cmds, unfinished = credit.commands(G.typed, my_keys())
  local cmd, from = unfinished or cmds[#cmds], nil
  -- Before 0.13, an operator or count typed before it still waits: the d of d/. A selection doesn't.
  if not CANCELS_OPERATOR and cmd and cmd.key == vim.fn.getcmdwintype() and not cmd.visual then
    from = #G.typed
    while from > cmd.from and G.typed[from].mode:sub(1, 1) == "c" do from = from - 1 end
    if from > cmd.from then G.pending = cmd.from end
  end
  forget(from)
end })
if not CANCELS_OPERATOR then
  api.nvim_create_autocmd("CmdwinLeave", { callback = function()
    local kind, line, pending = vim.fn.getcmdwintype(), G.ran, G.pending
    G.pending = nil
    if G.state ~= "challenge" then return end
    local back = G.last_there == "<C-C>"
    if back then
      G.back_from, line = pending or G.back_from, ""
    elseif not line or kind == ":" and is_lookup(line) then
      if pending then drop_from(pending) end
      return
    end
    if not kind:find("^[:/?]$") then return end
    local at = api.nvim_win_is_valid(screen.main) and api.nvim_win_get_cursor(screen.main) or { 1, 0 }
    local keys = { kind }
    for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do keys[#keys + 1] = vim.fn.keytrans(ch) end
    if not back then keys[#keys + 1] = "<CR>" end
    for i, key in ipairs(keys) do
      G.keys[#G.keys + 1] = key
      G.typed[#G.typed + 1] = { key = key, mode = i == 1 and "n" or "c", size = 1, tick = tick(), at = at, run = { G.run, G.run_key } }
      G.run, G.run_key = 0, nil
    end
    looked_up = false
  end })
end

api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "InsertLeave", "ModeChanged", "RecordingLeave" }, {
  callback = function()
    vim.schedule(function()
      if G.state == "challenge" and api.nvim_win_is_valid(screen.main) and api.nvim_win_get_buf(screen.main) == G.buf
        and judge.reached(G.buf, screen.main, G.round:current().challenge) then solved() end
    end)
  end,
})
-- A remapped key can still start a recording. Goals don't count during one, so only allow it where it's taught.
api.nvim_create_autocmd("RecordingEnter", { callback = function()
  if G.state == "challenge" and G.round:current().challenge.record then return end
  vim.schedule(function()
    if vim.fn.reg_recording() == "" then return end
    vim.cmd("normal! q")
    if G.state == "challenge" and #G.typed > 0 then G.typed[#G.typed].stopped = true end
  end)
end })
-- The q that ends one in a help window isn't seen above.
api.nvim_create_autocmd("RecordingLeave", { callback = function()
  if G.state == "challenge" and #G.typed > 0 and api.nvim_get_current_buf() ~= G.buf then G.typed[#G.typed].stopped = true end
end })
-- Before Neovim 0.13, startup moves to the top window after this file runs, without firing WinEnter.
api.nvim_create_autocmd("VimEnter", { once = true, callback = function() api.nvim_set_current_win(screen.main) end })
-- Any command may close, split or move the windows, or show something else in them. Put them back after.
local checking = false
local function check()
  if checking then return end
  checking = true
  vim.schedule(function()
    checking = false
    -- The command-line window allows no window changes. Closing it brings us back here.
    if G.state == "quitting" or vim.v.exiting ~= vim.NIL or vim.fn.getcmdwintype() ~= "" then return end
    repairing = true
    local ok, lost = pcall(screen.repair, screen)
    repairing = false
    if not ok then error(lost, 0) end
    if lost then G.reload() end
  end)
end
api.nvim_create_autocmd({ "WinEnter", "WinNew", "WinClosed", "WinResized", "TabEnter", "BufEnter", "BufWinEnter", "BufUnload" }, { callback = check })
api.nvim_create_autocmd("BufUnload", { callback = function(ev) screen:unloaded(ev.buf) end })
-- Swapping windows, as Ctrl-W K does, fires none of those.
local layout
api.nvim_create_autocmd("SafeState", { callback = function()
  local now = vim.fn.winlayout()
  if not vim.deep_equal(now, layout) then layout = now; check() end
end })
api.nvim_create_autocmd("QuitPre", { callback = function()
  -- What was typed in windows the game closed must not stop a :qa that comes from another window.
  for _, b in ipairs(api.nvim_list_bufs()) do vim.bo[b].modified = false end
  if vim.fn.getcmdwintype() ~= "" then return end -- closes only that window
  local win = api.nvim_get_current_win()
  local strip = win == screen.head_win or win == screen.foot_win
  if not strip and (win ~= screen.main or #screen:text_windows() > 1) then return end
  G.state = "quitting" -- goal checks already queued must not touch windows that are closing
  quit() -- directly: a second, scheduled quit would interrupt the first
end })

if progress.placed then start_round(false) else welcome() end
