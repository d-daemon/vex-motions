-- Draws the three strips of the game window: header, the text you edit, footer.
local judge = require("motions.judge")
local M = {}
local ns = vim.api.nvim_create_namespace("motions_ui")

function M.options()
  local o = vim.o
  o.laststatus, o.showtabline, o.ruler, o.showmode, o.showcmd = 0, 0, false, true, true
  o.swapfile, o.hidden, o.mouse, o.wrap, o.termguicolors = false, true, "", false, true
  o.fillchars, o.shortmess = "horiz:─,stl:─,stlnc:─,eob: ", o.shortmess .. "IcsF"
  -- 'startofline' and the rest stay as Neovim has them. So G and Ctrl-D keep the column, and judge.lua
  -- accepts any column for the skills that teach them.
  o.statusline = "%#MotionsDim#%=" -- a plain rule between the strips
  local hl = vim.api.nvim_set_hl
  hl(0, "MotionsTarget", { reverse = true, bold = true, fg = "#e0a030", ctermfg = 3 })
  hl(0, "MotionsTitle", { bold = true })
  hl(0, "MotionsDim", { link = "Comment" })
  hl(0, "MotionsGood", { bold = true, fg = "#5fae6b", ctermfg = 2 })
end

local function scratch()
  local b = vim.api.nvim_create_buf(false, true)
  vim.bo[b].bufhidden = "hide"
  return b
end

M.HEAD, M.FOOT = 4, 6 -- heights

local function strip(self, name)
  local above = name == "head"
  local win = vim.api.nvim_open_win(self[name], false,
    { split = above and "above" or "below", win = -1, height = above and M.HEAD or M.FOOT, style = "minimal" })
  local wo = vim.wo[win]
  wo.winfixheight, wo.wrap, wo.linebreak = true, true, true
  wo.winhighlight = "Search:Normal,CurSearch:Normal,IncSearch:Normal" -- searches are only about the text
  self[name .. "_win"] = win
end

function M.open()
  local self = setmetatable({ head = scratch(), foot = scratch(), main = vim.api.nvim_get_current_win(), drawn = {} }, { __index = M })
  strip(self, "head")
  strip(self, "foot")
  return self
end

-- lines: strings, or { text, highlight group }
local function draw(buf, lines)
  local text = {}
  for i, l in ipairs(lines) do text[i] = "  " .. (type(l) == "table" and l[1] or l) end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
  vim.bo[buf].modifiable = false
  for i, l in ipairs(lines) do
    if type(l) == "table" then vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, { line_hl_group = l[2] }) end
  end
end

function M:header(lines) self.drawn.head = lines; draw(self.head, lines) end -- the footer, always drawn next, calls fit()
function M:footer(lines) self.drawn.foot = lines; draw(self.foot, lines); self:fit() end

-- Help and man pages may stay open beside the text, to be read and closed as usual. So may the list of
-- contents that gO opens for one.
function M:reading(win)
  if win == self.main or not vim.api.nvim_win_is_valid(win) then return false end
  if vim.fn.win_gettype(win) == "loclist" then
    local page = vim.fn.getloclist(win, { filewinid = 0 }).filewinid
    return page ~= 0 and page ~= win and self:reading(page)
  end
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.bo[buf].buftype == "help" or vim.api.nvim_buf_get_name(buf):find("^man://") ~= nil
end

local function floating(win) return vim.api.nvim_win_get_config(win).relative ~= "" end
local function unfloating(wins) return vim.tbl_filter(function(w) return not floating(w) end, wins) end
local function windows(tab) return unfloating(vim.api.nvim_tabpage_list_wins(tab)) end

-- The windows you can edit the text in. A split makes a second one; a float or the header's window doesn't.
function M:text_windows()
  return vim.tbl_filter(function(w) return w ~= self.head_win and w ~= self.foot_win end, unfloating(vim.fn.win_findbuf(self.buf)))
end

-- Whether the header is the top row, the footer the bottom one, and only the text and help are between.
local function in_order(self, tab)
  local kind, rows = unpack(vim.fn.winlayout(vim.api.nvim_tabpage_get_number(tab)))
  return kind == "col" and #rows > 2 and vim.deep_equal(rows[1], { "leaf", self.head_win }) and vim.deep_equal(rows[#rows], { "leaf", self.foot_win })
end

-- Runs open, which opens a window. On a screen full of help there may be no room, so closes help first then.
local function with_room(self, keep, open)
  local ok, win = pcall(open)
  if ok then return win end
  for _, w in ipairs(windows(0)) do
    if w ~= keep and self:reading(w) then pcall(vim.api.nvim_win_close, w, true) end
  end
  return open()
end

-- Shows the help or man page you're reading in another tab beside the text, and closes the other tabs.
-- As with :help, it takes the place of one that's already there.
local function gather(self, tab)
  local api = vim.api
  local now, focus = api.nvim_get_current_win(), self.main
  if api.nvim_win_get_tabpage(now) ~= tab and self:reading(now) and vim.fn.win_gettype(now) == "" then
    local buf, view = api.nvim_win_get_buf(now), api.nvim_win_call(now, vim.fn.winsaveview)
    for _, w in ipairs(windows(tab)) do
      if self:reading(w) and vim.fn.win_gettype(w) == "" then focus = w end
    end
    if focus ~= self.main then
      vim.wo[focus].winfixbuf = false
      api.nvim_win_set_buf(focus, buf)
    else
      local ok, win = pcall(api.nvim_open_win, buf, false, { split = "above", win = self.main })
      if ok then
        focus = win
        for _, o in ipairs({ "winfixbuf", "number", "relativenumber", "wrap", "linebreak" }) do vim.wo[win][o] = vim.wo[now][o] end
      end
    end
    if focus ~= self.main then api.nvim_win_call(focus, function() vim.fn.winrestview(view) end) end
  end
  api.nvim_set_current_win(focus)
  vim.cmd("silent! tabonly!")
end

-- Shows buf in the text's window. Only the game changes what's there, so other commands can't.
-- Only a window that didn't show it yet gets the game's options: in any other, you may have set your own.
local function show(self, buf, fresh)
  local wo = vim.wo[self.main]
  if not fresh and vim.api.nvim_win_get_buf(self.main) == buf then wo.winfixbuf = true; return end
  if vim.api.nvim_win_get_buf(self.main) ~= buf then
    wo.winfixbuf = false
    vim.api.nvim_win_set_buf(self.main, buf)
  end
  local ch = self.ch
  wo.winfixbuf, wo.winfixheight, wo.wrap, wo.linebreak, wo.winhighlight = true, false, false, false, ""
  wo.number = ch ~= nil and #ch.lines > 5
  wo.relativenumber = ch ~= nil and ch.skill == "count" and #ch.lines > 5
end

-- Neovim remembers only the line when a window opens on a buffer again, but its '" mark has the column too.
-- Its jumps are made again too, without those to other buffers.
-- now: where in the jumps you were, as getjumplist() counts.
local function to_last_place(self, jumps, now)
  local at = vim.api.nvim_buf_get_mark(self.buf, '"')
  vim.api.nvim_win_call(self.main, function()
    vim.cmd("clearjumps")
    local made, back = 0, nil
    for i, j in ipairs(jumps) do
      if j.bufnr == self.buf and pcall(vim.api.nvim_win_set_cursor, 0, { j.lnum, j.col }) then
        vim.cmd("normal! m'")
        if i - 1 == now then back = made end
        made = made + 1
      end
    end
    if back and made > 1 then -- Ctrl-O that many times, then Ctrl-I once
      vim.cmd("normal! " .. made - back .. "\15")
      if back > 0 then vim.cmd("normal! 1\t") end
    end
    if at[1] > 0 then pcall(vim.api.nvim_win_set_cursor, 0, at) end
  end)
end

-- Call when a buffer is unloaded. If that's the text, it's lost even if something shows the buffer again
-- before repair() runs: it's empty then, and its keys are gone.
function M:unloaded(buf)
  if buf == self.buf then self.gone = true end
end

-- Call when a window closes: only then can its jumps still be read.
function M:closing(win)
  if win == self.main then self.jumps = vim.fn.getjumplist(win) end
end

-- Sets the heights. Help makes itself tall, but half a page of text must fit beside it. On a small screen the
-- footer gives way first, down to the lines it's using, then the text, so the goal in the header stays readable.
function M:fit()
  local api = vim.api
  if not api.nvim_win_is_valid(self.main) or vim.fn.getcmdwintype() ~= "" then return end
  local tab = api.nvim_win_get_tabpage(self.main)
  if not in_order(self, tab) then return end -- repair() comes later
  local reading = #vim.tbl_filter(function(w) return self:reading(w) end, windows(tab)) > 0
  local rows = #vim.fn.winlayout(api.nvim_tabpage_get_number(tab))[2]
  local ch = self.ch
  local text = reading and judge.HALF_PAGE + 1 or ch and math.min(#ch.lines, judge.HALF_PAGE) or judge.HALF_PAGE
  local all = vim.o.lines - vim.o.cmdheight - (rows - 1) - (rows - 3) -- for the three strips
  local room = all - M.HEAD
  local least = ch and ch.skill == "half_page" and not self.solved and judge.HALF_PAGE or 3 -- of the text
  local foot = math.max(all > 5 and 2 or 1, math.min(api.nvim_win_text_height(self.foot_win, {}).all, M.FOOT, room - least), math.min(M.FOOT, room - text))
  text = math.max(1, math.min(text, room - foot))
  if least == judge.HALF_PAGE then text = math.max(text, math.min(least, all - foot - 3)) end -- the header can spare its last line
  local function height(win, n) if api.nvim_win_get_height(win) ~= n then api.nvim_win_set_height(win, n) end end
  local head = math.max(1, math.min(M.HEAD, all - foot - text))
  height(self.head_win, head)
  height(self.foot_win, foot)
  if api.nvim_win_get_height(self.main) < text then height(self.main, text) end
  -- The goal is the header's third line.
  api.nvim_win_call(self.head_win, function() vim.fn.winrestview({ lnum = head < 3 and 3 or 1, topline = head < 3 and 3 or 1 }) end)
  -- And the footer's last lines matter most. On a single one, that's the answer or hint above the keys.
  local lines = self.drawn.foot or {}
  local top, used = #lines + 1, 0
  while top > 1 do
    used = used + api.nvim_win_text_height(self.foot_win, { start_row = top - 2, end_row = top - 2 }).all
    if used > foot then break end
    top = top - 1
  end
  if foot == 1 and ch and not self.solved and #lines > 1 then top = #lines - 1 end
  top = math.max(1, math.min(top, #lines))
  api.nvim_win_call(self.foot_win, function() vim.fn.winrestview({ lnum = top, topline = top }) end)
  judge.half_page(self.main)
end
-- Whether half a page of text fits on this screen, with the two lines between the strips and three for the
-- footer: the answer, a note and the keys.
function M:has_half_page() return vim.o.lines - vim.o.cmdheight - 2 - M.HEAD - 3 >= judge.HALF_PAGE end

-- Puts the strips back after a command closed, moved, split or replaced one of the windows. Returns
-- whether the text itself is gone, and must be loaded again.
function M:repair()
  local api = vim.api
  local lost = self.gone or not api.nvim_buf_is_loaded(self.buf)
  -- A split shows the text twice: go on in the one being used.
  -- But not in the header's or footer's window, which gets its own buffer back below.
  local from, opened = api.nvim_get_current_win(), false
  local strayed = from == self.head_win or from == self.foot_win
  if not lost and not strayed and api.nvim_get_current_buf() == self.buf and not floating(0) then self.main = from end
  if not api.nvim_win_is_valid(self.main) then
    -- The text may still be in another window: Ctrl-W T moves it, and a split shows it twice.
    self.main = not lost and self:text_windows()[1] or nil
    if not self.main then
      local beside = api.nvim_win_is_valid(self.head_win) and self.head_win or api.nvim_win_is_valid(self.foot_win) and self.foot_win
        or windows(0)[1]
      local buf = self.buf
      if lost then
        buf = scratch()
        vim.bo[buf].bufhidden = "wipe"
      end
      self.main = with_room(self, beside, function()
        return api.nvim_open_win(buf, false, { split = beside == self.foot_win and "above" or "below", win = beside })
      end)
      opened = true
    end
  end
  if not lost then
    local jumps = opened and (self.jumps or { {} }) or api.nvim_win_get_buf(self.main) ~= self.buf and { vim.fn.getjumplist(self.main)[1] }
    show(self, self.buf, opened)
    if jumps then to_last_place(self, unpack(jumps)) end
  end
  local tab = api.nvim_win_get_tabpage(self.main)
  if #api.nvim_list_tabpages() > 1 then gather(self, tab) end
  for _, w in ipairs(windows(tab)) do
    if not self:reading(w) and w ~= self.main and w ~= self.head_win and w ~= self.foot_win then pcall(api.nvim_win_close, w, true) end
  end
  if not in_order(self, tab) then
    for _, w in ipairs({ self.head_win, self.foot_win }) do
      if api.nvim_win_is_valid(w) then api.nvim_win_close(w, true) end
    end
  end
  for _, name in ipairs({ "head", "foot" }) do
    local win = self[name .. "_win"]
    if not api.nvim_buf_is_loaded(self[name]) then
      self[name] = scratch()
      draw(self[name], self.drawn[name] or {})
    end
    if not api.nvim_win_is_valid(win) then with_room(self, nil, function() strip(self, name) end)
    elseif api.nvim_win_get_buf(win) ~= self[name] then api.nvim_win_set_buf(win, self[name]) end
  end
  self:fit()
  local now = api.nvim_get_current_win()
  if now ~= self.main and not self:reading(now) and not floating(now) then api.nvim_set_current_win(self.main) end
  -- A window command that found no other window leaves you as you were.
  if self.reselect and strayed and api.nvim_get_current_win() == self.main then vim.cmd("normal! gv") end
  self.reselect = false
  -- Insert mode belonged to the window that's gone.
  if from ~= self.main and not strayed and api.nvim_get_current_win() == self.main and api.nvim_get_mode().mode:find("^[iRt]") then vim.cmd("stopinsert") end
  return lost
end

-- A fresh buffer each time, so undo and marks never leak between challenges. Registers, the last search and
-- the last change stay, as they do in Neovim when you open another file.
-- like: a challenge whose line numbers it gets, without the rest.
function M:text(ch, like)
  if not vim.api.nvim_win_is_valid(self.main) then self:repair() end -- keys can get here before it's put back
  local old, buf = self.buf, scratch()
  self.buf, self.ch, self.gone, self.solved = buf, ch or like, false, false
  show(self, buf)
  -- Now nothing can go back to the old text or its keys. Any sooner would close the window with it.
  if old and vim.api.nvim_buf_is_valid(old) then vim.api.nvim_buf_delete(old, { force = true }) end
  self:fit()
  if ch then
    judge.setup(buf, self.main, ch)
    self:mark(buf, ch)
  end
  vim.api.nvim_win_call(self.main, function() vim.cmd("clearjumps") end) -- so Ctrl-O stays in this text
  vim.v.hlsearch = 0 -- an old search shouldn't light up a new text
  return buf
end

function M:page(lines)
  local buf = self:text(nil)
  draw(buf, lines)
  return buf
end

function M:mark(buf, ch)
  if not ch.target then return end
  local row, col = ch.target[1] - 1, ch.target[2]
  if ch.lines[row + 1] == "" then
    vim.api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = { { " ", "MotionsTarget" } }, virt_text_pos = "overlay" })
  else
    vim.api.nvim_buf_set_extmark(buf, ns, row, col, { end_col = col + 1, hl_group = "MotionsTarget" })
  end
end

-- "ci(x<Esc>" -> "c i ( x Esc"
function M.pretty(keys)
  local out = {}
  while keys ~= "" do
    local k = keys:match("^<[^<>]+>") or vim.fn.strcharpart(keys, 0, 1)
    keys = keys:sub(#k + 1)
    local names = { ["<CR>"] = "Enter", ["<lt>"] = "<", ["<Space>"] = "Space" }
    out[#out + 1] = names[k] or k:match("^<(.+)>$") or k
  end
  return table.concat(out, " ")
end

return M
