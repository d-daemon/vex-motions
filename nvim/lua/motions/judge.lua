-- Sets up a challenge in a real buffer and decides whether its goal has been reached.
local M = {}

M.HALF_PAGE = 6

function M.setup(buf, win, ch)
  vim.bo[buf].modifiable = true
  vim.bo[buf].undolevels = -1 -- so `u` can't undo into an empty buffer
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, ch.lines)
  vim.bo[buf].undolevels = 1000
  vim.api.nvim_win_set_cursor(win, ch.cursor)
  pcall(function() vim.wo[win].scroll = M.HALF_PAGE end)
end

-- Any route counts: only where you end up, or what the text becomes, matters.
function M.reached(buf, win, ch)
  if vim.api.nvim_get_mode().mode ~= "n" then return false end
  if ch.result then
    return vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), ch.result)
  end
  return vim.deep_equal(vim.api.nvim_win_get_cursor(win), ch.target)
    and vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), ch.lines)
end

function M.par(keys)
  return vim.fn.strchars((keys:gsub("<[^>]+>", "X")))
end

return M
