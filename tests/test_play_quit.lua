-- Leaving the game, from anywhere in it.
local T = dofile("tests/t.lua")
local game, store = dofile("tests/game.lua")(T), require("motions.store")
local start = game.start

T.test(":q quits cleanly even with a goal check still queued", function()
  for _, keys in ipairs({ "l:q<CR>", "dt, q:q<CR>", "x:q<CR>", "ihello<Esc>:q<CR>" }) do
    local c = start()
    c.type(keys)
    T.wait("exit after " .. keys, function() return vim.fn.jobwait({ c.id }, 0)[1] ~= -1 end, 1500)
  end
end)

T.test("quitting in a real terminal never stops at a prompt", function()
  -- Neovim takes a second to leave this terminal, so all of them run at once.
  local runs = {}
  for i, keys in ipairs({ "q", " :q\r", ":q\r", "sl:q\r", " dt, :q\r" }) do
    local out = {}
    -- NVIM_TEST: this terminal doesn't answer Neovim's startup query, and 0.12 would stop to say so.
    local id = vim.fn.jobstart({ vim.v.progpath, "--clean", "-n", "-i", "NONE", "-u", "nvim/play.lua" }, {
      pty = true, width = 90, height = 34, env = { TERM = "xterm-256color", MOTIONS_STATE = store.dir() .. i, MOTIONS_SEED = "7", NVIM_TEST = "1" },
      on_stdout = function(_, d) vim.list_extend(out, d) end })
    runs[i] = { id = id, keys = keys, out = out }
  end
  for _, r in ipairs(runs) do
    T.wait("first screen", function() return table.concat(r.out):find("q quit", 1, true) end)
    vim.fn.chansend(r.id, r.keys)
  end
  for _, r in ipairs(runs) do
    T.wait("exit after " .. vim.inspect(r.keys), function() return vim.fn.jobwait({ r.id }, 0)[1] ~= -1 end, 2500)
  end
end)
T.done()
