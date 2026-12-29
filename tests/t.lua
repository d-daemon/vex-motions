-- Tiny test helper. Each test file runs in its own Neovim (see run.sh).
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/nvim/lua/?.lua;" .. root .. "/?.lua;" .. package.path
local T = { root = root, failed = 0, passed = 0 }
-- Don't change the screen size in a test that replays challenges. Neovim 0.12 and older can crash when a
-- headless one that was resized runs a search and then a block insert. A real terminal is fine.
vim.o.showmode = false
vim.opt.shortmess:append("sS")
vim.env.MOTIONS_STATE = vim.fn.tempname()

function T.test(name, fn)
  local ok, err = xpcall(fn, debug.traceback)
  if ok then T.passed = T.passed + 1 else
    T.failed = T.failed + 1
    io.write("FAIL " .. name .. "\n  " .. tostring(err) .. "\n")
  end
end
function T.eq(got, want, what)
  if not vim.deep_equal(got, want) then
    error((what or "values differ") .. "\n  got:  " .. vim.inspect(got) .. "\n  want: " .. vim.inspect(want), 2)
  end
end
function T.ok(v, what) if not v then error(what or "expected something true", 2) end end
function T.rand(seed)
  local s = seed
  return function(n) s = (s * 1103515245 + 12345) % 2147483648; return math.floor(s / 65536) % n + 1 end
end
function T.wait(what, fn, ms)
  if not vim.wait(ms or 3000, fn, 10) then error("timed out waiting for " .. what, 2) end
end
function T.done()
  io.write(("%d passed, %d failed\n"):format(T.passed, T.failed))
  os.exit(T.failed == 0 and 0 or 1)
end
return T
