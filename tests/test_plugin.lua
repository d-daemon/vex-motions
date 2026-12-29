-- Loads the plugin the way people do, through a draft config checked by Rex. Skipped without Rex.
local T = dofile("tests/t.lua")
if vim.fn.executable("rex") == 1 then
  -- A home of its own, so this never touches the coach you have running.
  local function check(setup)
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir .. "/plugins", "p")
    vim.uv.fs_symlink(T.root, dir .. "/plugins/vex-motions")
    vim.fn.writefile({ 'require("plugins.vex-motions").setup' .. setup }, dir .. "/init.lua")
    local r = vim.system({ "rex", "config", "check", dir .. "/init.lua" }, { text = true, timeout = 15000, env = { HOME = dir } }):wait()
    return r.code, r.stdout .. r.stderr
  end
  T.test("setup() with no options loads cleanly and binds nothing", function()
    local code, out = check("()")
    T.eq(code, 0, out)
    T.ok(out:find("actions: 2") and out:find("bindings: 0"), out)
    T.ok(not out:find("warning") and not out:find("error"), out)
  end)
  T.test("keys are bound only when asked for", function()
    local code, out = check('{ key = "cmd+shift+m", coach_key = "cmd+shift+k" }')
    T.eq(code, 0, out)
    T.ok(out:find("actions: 2") and out:find("bindings: 2"), out)
  end)
  T.test("the other options are checked by Rex's own Lua", function()
    local code, out = check('{ round_size = 5, coach_off = { "k_caret", "dd_run" }, coach_position = "right" }')
    T.eq(code, 0, out)
    T.ok(out:find("actions: 2") and not out:find("error"), out)
    for setup, want in pairs({ ['{ round_size = 50 }'] = "5 to 30", ['{ coach_off = { "nope" } }'] = "k_caret" }) do
      code, out = check(setup)
      T.ok(code ~= 0 and out:find(want, 1, true), setup .. ": " .. out)
    end
  end)
end
T.done()
