-- Starts a second, real Neovim to type into: the one running the tests, unless bin names another.
return function(T, args, env, bin)
  -- Another version must find its own runtime files, not inherit ours.
  local cmd = vim.list_extend({ "env", "-u", "VIMRUNTIME", bin or vim.v.progpath, "--embed", "--headless", "-n", "-i", "NONE" }, args)
  local id = vim.fn.jobstart(cmd, { rpc = true, env = env })
  local C = { id = id, pid = vim.fn.jobpid(id) }
  function C.lua(code, ...) return vim.rpcrequest(id, "nvim_exec_lua", code, { ... }) end
  -- Doesn't wait for a reply: the keys may quit Neovim, and 0.11 then reports the lost reply as an error.
  function C.type(keys) vim.rpcnotify(id, "nvim_input", keys) end
  function C.stop() pcall(vim.fn.jobstop, id) end
  return C
end
