-- Checks for made-up challenges, shared by the generators and the realistic files.
return function(T)
  local judge, credit = require("motions.judge"), require("motions.credit")
  local G, events = {}, nil
  vim.on_key(function(_, typed)
    if events and typed and typed ~= "" then
      events[#events + 1] = { key = vim.fn.keytrans(typed), mode = vim.api.nvim_get_mode().mode }
    end
  end)
  local function press(keys, record)
    events = record and {} or nil
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, true, true), "tx", false)
    local typed = events
    events = nil
    return typed
  end
  -- The goal is reached by the solution and not before it, with the skill's own keys.
  function G.solves(ch, what)
    what = what .. " " .. ch.solution .. "\n" .. table.concat(ch.lines, "\n")
    vim.cmd("enew!")
    judge.setup(0, 0, ch)
    T.ok(not judge.reached(0, 0, ch), "already solved: " .. what)
    local typed = press(ch.solution, true)
    T.ok(judge.reached(0, 0, ch), "solution ends at " .. vim.inspect(vim.api.nvim_win_get_cursor(0)) .. ", want " .. vim.inspect(ch.target) .. ": " .. what)
    T.ok(credit.used(ch.skill, typed), "no credit: " .. what)
    for _, l in ipairs(ch.lines) do T.ok(#l <= 72, "too wide: " .. l) end
  end
  -- Nothing else that is a single motion gets there in fewer keys. A search has to be typed out, so there
  -- the rule is stricter: nothing gets there at all.
  local RIVALS = vim.split("h j k l w b e W B E 0 ^ $ { } G gg %", " ")
  function G.no_shortcut(ch, what)
    vim.cmd("enew!")
    judge.setup(0, 0, ch)
    local par = judge.par(ch.solution)
    for _, motion in ipairs(RIVALS) do
      for n = 1, (motion == "0" or motion == "^") and 1 or 9 do
        local keys = (n > 1 and n or "") .. motion
        if ch.skill == "search" or #keys < par then
          vim.api.nvim_win_set_cursor(0, ch.cursor)
          pcall(vim.cmd.normal, { keys, bang = true })
          if vim.deep_equal(vim.api.nvim_win_get_cursor(0), ch.target) then
            local typed = {}
            for k in keys:gmatch(".") do typed[#typed + 1] = { key = k, mode = "n" } end
            T.ok(credit.used(ch.skill, typed), ("%s: %s beats %s\n%s"):format(what, keys, ch.solution, table.concat(ch.lines, "\n")))
          end
        end
      end
    end
    -- A find with a count is a different skill. Where it's shorter, the game has to say so.
    if ch.target[1] == ch.cursor[1] then
      local char, best = ch.lines[ch.target[1]]:sub(ch.target[2] + 1, ch.target[2] + 1), nil
      for n = 1, 9 do
        local keys = (n > 1 and n or "") .. (ch.target[2] > ch.cursor[2] and "f" or "F") .. char
        vim.api.nvim_win_set_cursor(0, ch.cursor)
        pcall(vim.cmd.normal, { keys, bang = true })
        if not best and #keys < par and vim.deep_equal(vim.api.nvim_win_get_cursor(0), ch.target) then best = keys end
      end
      if best and ch.skill == "find_repeat" then T.eq(ch.shorter, best, what) end
    end
  end
  return G
end
