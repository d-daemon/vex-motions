-- Draws the three strips of the game window: header, the text you edit, footer.
local judge = require("motions.judge")
local M = {}
local ns = vim.api.nvim_create_namespace("motions_ui")

function M.options()
  local o = vim.o
  o.laststatus, o.showtabline, o.ruler, o.showmode, o.showcmd = 0, 0, false, true, true
  o.swapfile, o.hidden, o.mouse, o.wrap, o.termguicolors = false, true, "", false, true
  o.fillchars, o.shortmess, o.startofline = "horiz:─,stl:─,stlnc:─,eob: ", o.shortmess .. "IcsF", true
  o.statusline = "%#MotionsDim#%=" -- a plain rule between the strips
  o.timeoutlen, o.scrolloff, o.hlsearch = 300, 0, false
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

function M.open()
  local self = { head = scratch(), foot = scratch(), main = vim.api.nvim_get_current_win() }
  self.head_win = vim.api.nvim_open_win(self.head, false, { split = "above", win = self.main, height = 4, style = "minimal" })
  self.foot_win = vim.api.nvim_open_win(self.foot, false, { split = "below", win = self.main, height = 6, style = "minimal" })
  for _, w in ipairs({ self.head_win, self.foot_win }) do
    vim.wo[w].winfixheight, vim.wo[w].wrap = true, true
    vim.wo[w].linebreak = true
  end
  return setmetatable(self, { __index = M })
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

function M:header(lines) draw(self.head, lines) end
function M:footer(lines) draw(self.foot, lines) end

-- A fresh buffer each time, so undo, marks and changes never leak between challenges.
function M:text(ch)
  local buf = scratch()
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_win_set_buf(self.main, buf)
  vim.wo[self.main].number = ch ~= nil and #ch.lines > 5
  vim.wo[self.main].relativenumber = ch ~= nil and ch.skill == "count" and #ch.lines > 5
  if ch then
    judge.setup(buf, self.main, ch)
    self:mark(buf, ch)
  end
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
