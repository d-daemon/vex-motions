-- The only code that runs inside your own Neovim. It is sent over your editor's socket by the coach.
--
-- What it reports: the names of normal-mode command keys from the fixed list below, and when they
-- were pressed, and whether an operator such as d was waiting for them. What it never reports: text you type, searches, file names, or the character given
-- to f, t, r, a mark, a register or a macro.
-- It must stay self-contained: the coach sends this file's source, not the module.
local channel, strict, meanings = ...
local NAME = "vex_motions_coach"
local ns = vim.api.nvim_create_namespace(NAME)

local ALLOWED = {}
for k in ("h j k l w b e W B E 0 ^ $ i a I A o O x d c y D C p . ; , n N G { } % * f F t T g 1 2 3 4 5 6 7 8 9 <Up> <Down> <Left> <Right> <C-D> <C-U> <Esc> - +"):gmatch("%S+") do
  ALLOWED[k] = true
end
-- The key after these is an argument: it is dropped, whatever it is.
local TAKES_CHAR = {}
for k in ("f F t T r m ' ` \" q @ z Z [ ] g <C-W>"):gmatch("%S+") do TAKES_CHAR[k] = true end
local SLOW = { h = true, j = true, k = true, l = true, ["<Up>"] = true, ["<Down>"] = true, ["<Left>"] = true, ["<Right>"] = true }

local skip, run_key, run, last = false, nil, 0, 0

local function detach() vim.on_key(nil, ns) end

local function watch(typed)
  if not typed or typed == "" then return end
  if vim.fn.reg_recording() ~= "" or vim.fn.reg_executing() ~= "" then return end
  local mode = vim.api.nvim_get_mode().mode
  if mode ~= "n" and mode:sub(1, 2) ~= "no" then skip, run_key = false, nil; return end
  local key = vim.fn.keytrans(typed)
  if skip then skip = false; return end
  -- A simple remap counts as the built-in key it stands for.
  local typed_key, meaning = key, meanings[mode == "n" and "n" or "o"][key]
  key = meaning or key
  -- After an operator, i and a pick a text object, and its name is an argument too.
  skip = TAKES_CHAR[key] or (mode ~= "n" and (key == "i" or key == "a")) or false
  if vim.bo.buftype ~= "" then return end -- file trees, terminals, pickers
  local map = vim.fn.maparg(typed_key, mode == "n" and "n" or "o", false, true)
  if map.lhs and (map.buffer == 1 or not meaning) then run_key = nil; return end -- it does something else

  local now = vim.uv.hrtime() / 1e6
  run = (key == run_key and now - last < 1000) and run + 1 or 1
  run_key, last = key, now
  vim.rpcnotify(channel, "nvim_exec_lua", "MotionsEvent(...)", { { key = ALLOWED[key] and key or "other", at = now, op = mode ~= "n" } })
  if strict and mode == "n" and SLOW[key] and run > 3 then return true end
end

local dropping = false
vim.on_key(function(_, typed)
  if not typed or typed == "" then return dropping and "" or nil end -- the rest of a blocked mapping
  dropping = false
  local ok, block = pcall(watch, typed)
  if not ok then detach(); return end -- coach gone, or anything unexpected: get out of the way
  if block then dropping = true; return "" end
end, ns)

-- Before Neovim 0.13 there is no ChanClose. There, the next watched key fails to send, which detaches
-- above and lets that key through.
if vim.fn.exists("##ChanClose") == 1 then
  vim.api.nvim_create_autocmd("ChanClose", { pattern = "*", callback = function()
    if vim.v.event.info and vim.v.event.info.id == channel then detach(); return true end
  end })
end
return vim.fn.getpid()
