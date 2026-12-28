-- Small JSON files, written atomically. A damaged file is moved aside, never deleted.
local M = {}

function M.dir()
  return vim.env.MOTIONS_STATE or (vim.env.HOME .. "/.local/state/vex-motions")
end

-- Returns the saved table (or `default`), and the path a damaged file was moved to, if any.
-- `field` is the table a healthy file must have.
function M.load(name, default, field)
  local path = M.dir() .. "/" .. name
  local f = io.open(path, "rb")
  if not f then return default end
  local text = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  if ok and type(data) == "table" and type(data[field or "skills"]) == "table" then return data end
  local aside = path .. ".damaged-" .. os.time()
  os.rename(path, aside)
  return default, aside
end

function M.save(name, data)
  vim.fn.mkdir(M.dir(), "p")
  local path = M.dir() .. "/" .. name
  local tmp = path .. ".tmp" .. vim.fn.getpid()
  local f = assert(io.open(tmp, "wb"))
  f:write(vim.json.encode(data))
  f:close()
  assert(os.rename(tmp, path))
end

return M
