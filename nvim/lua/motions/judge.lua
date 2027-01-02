-- Sets up a challenge in a real buffer and decides whether its goal has been reached.
local M = {}

M.HALF_PAGE = 6

-- Neovim forgets this whenever the window's height changes. A very short window can't have it.
function M.half_page(win) pcall(function() vim.wo[win].scroll = M.HALF_PAGE end) end

function M.setup(buf, win, ch)
  vim.bo[buf].modifiable = true
  vim.bo[buf].undolevels = -1 -- so `u` can't undo into an empty buffer
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, ch.lines)
  vim.bo[buf].undolevels = 1000
  vim.bo[buf].shiftwidth, vim.bo[buf].expandtab = 2, true
  vim.fn.setreg("a", "") -- a macro from the last challenge must not solve this one
  vim.api.nvim_win_call(win, function()
    for _, keys in ipairs(ch.prepare or {}) do
      vim.cmd("silent normal! " .. vim.api.nvim_replace_termcodes(keys, true, true, true))
      vim.cmd("let &l:undolevels = &l:undolevels") -- or u would undo them all at once
    end
  end)
  vim.api.nvim_win_set_cursor(win, ch.cursor)
  M.half_page(win)
end

local BY_LINE = { file_ends = true, half_page = true } -- their prompts name a line, so any column on it will do

-- Any route counts: only where you end up, or what the text becomes, matters.
function M.reached(buf, win, ch)
  if vim.api.nvim_get_mode().mode ~= "n" or vim.fn.reg_recording() ~= "" then return false end
  if ch.result then
    return vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), ch.result)
  end
  local at = vim.api.nvim_win_get_cursor(win)
  return at[1] == ch.target[1] and (at[2] == ch.target[2] or BY_LINE[ch.skill] == true)
    and vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), ch.lines)
end

function M.par(keys)
  return vim.fn.strchars((keys:gsub("<[^>]+>", "X")))
end

return M
