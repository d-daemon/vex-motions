-- Finds and connects to a Neovim that is already running in a pane. Never starts one: starting a
-- person's config can run plugin installs and other side effects.
local M = {}

-- The pane runs Neovim's screen; the editor itself is usually its direct child, and its socket is
-- named after its own process id.
function M.sockets(pid)
  local wanted = { [pid] = true }
  for line in vim.fn.system({ "ps", "-axo", "pid=,ppid=" }):gmatch("[^\n]+") do
    local child, parent = line:match("(%d+)%s+(%d+)")
    if parent == pid then wanted[child] = true end
  end
  local found, seen = {}, {}
  local user = vim.env.USER or ""
  for _, dir in ipairs({ vim.fn.fnamemodify(vim.fn.stdpath("run"), ":h"), vim.fn.stdpath("run"), vim.env.XDG_RUNTIME_DIR or "",
    (vim.env.TMPDIR or "/tmp"):gsub("/$", "") .. "/nvim." .. user, "/tmp/nvim." .. user }) do
    for _, pattern in ipairs({ "/nvim.*.0", "/*/nvim.*.0" }) do
      for _, path in ipairs(dir ~= "" and vim.fn.glob(dir .. pattern, true, true) or {}) do
        local owner = path:match("nvim%.(%d+)%.0$")
        if owner and wanted[owner] and not seen[path] then seen[path] = true; found[#found + 1] = path end
      end
    end
  end
  -- A killed Neovim leaves its socket behind, and its process id can be reused: keep the ones that answer.
  if #found > 1 then
    found = vim.tbl_filter(function(path)
      local chan = M.connect(path)
      if chan then vim.fn.chanclose(chan) end
      return chan ~= nil
    end, found)
  end
  return found
end

-- Returns a channel, only if the program behind the socket is the one its name says.
function M.connect(path)
  local ok, chan = pcall(vim.fn.sockconnect, "pipe", path, { rpc = true })
  if not ok or chan == 0 then return nil end
  local fine, pid = pcall(vim.rpcrequest, chan, "nvim_call_function", "getpid", {})
  if fine and tostring(pid) == path:match("nvim%.(%d+)%.0$") then return chan end
  pcall(vim.fn.chanclose, chan)
end

return M
