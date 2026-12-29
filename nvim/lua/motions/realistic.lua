-- Cursor-movement challenges in longer, messier text: excerpts of the files in nvim/samples. For each
-- skill, all the goals in an excerpt that suit it are listed, one is picked, and the keys come last.
-- Returns nil when an excerpt has no such goal. All chance comes from rand(n), as in generate.lua.
local challenges = require("motions.challenges")
local M, made = {}, {}
M.LINES = 18 -- few enough that a goal is always on the screen
M.FILES = { { "tasks.lua", "Lua" }, { "report.py", "Python" }, { "guide.md", "Markdown" }, { "settings.toml", "TOML" } }

local SAMPLES = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h") .. "/samples/"
local read = {}
local function lines_of(name)
  if read[name] == nil then
    local f = io.open(SAMPLES .. name, "rb")
    read[name] = f and vim.split(vim.trim(f:read("*a")), "\n") or false
    if f then f:close() end
  end
  return read[name]
end

local function inside_word(line, col) -- a letter with more of the word on both sides
  return line:sub(col - 1, col + 1):find("^%w%l%w$") ~= nil
end
local function indent(line) return #line:match("^ *") + 1 end

-- Each finds goals in lines: { from = { row, col }, to = { row, col }, keys, word, shorter }, columns from 1.

local function finds(low, high)
  return function(lines)
    local out = {}
    for row, line in ipairs(lines) do
      local start = indent(line)
      for col = start + 10, #line do
        if inside_word(line, col) then
          local char, nth = line:sub(col, col), 0
          for at = start + 1, col do if line:sub(at, at) == char then nth = nth + 1 end end
          if nth >= low and nth <= high then
            out[#out + 1] = { from = { row, start }, to = { row, col }, keys = "f" .. char .. (";"):rep(nth - 1),
              shorter = nth > 2 and nth .. "f" .. char or nil }
          end
        end
      end
    end
    return out
  end
end
made.find, made.find_repeat = finds(1, 1), finds(2, 4)

function made.count(lines)
  local out = {}
  for to = 2, #lines - 1 do
    -- A blank line or a bracket could be one key away, with } or %.
    if lines[to]:find("^[^%(%)%[%]{}]") then
      for from, line in ipairs(lines) do
        local far = math.abs(to - from)
        if far >= 4 and far <= 9 and line ~= "" then
          out[#out + 1] = { from = { from, 1 }, to = { to, 1 }, keys = far .. (to > from and "j" or "k") }
        end
      end
    end
  end
  return out
end

function made.search(lines)
  local out, text = {}, table.concat(lines, "\n")
  for from = 1, 4 do
    local between = 0 -- words by W, the longest step a count can multiply
    for to = from, #lines do
      for col, word in lines[to]:gmatch("()(%a+)") do
        local alone = not lines[to]:sub(col - 1, col - 1):find("[%w_]") and not lines[to]:sub(col + #word, col + #word):find("[%w_]")
        local _, times = text:gsub(word, "")
        if lines[from] ~= "" and between >= 10 and col > indent(lines[to]) and #word >= 4 and alone and times == 1 then
          out[#out + 1] = { from = { from, 1 }, to = { to, col }, keys = "/" .. word .. "<CR>" }
        end
      end
      between = between + select(2, lines[to]:gsub("%S+", ""))
    end
  end
  return out
end

function made.star(lines)
  local out, last = {}, {}
  for row, line in ipairs(lines) do
    for col, word in line:gmatch("()([%w_]+)") do
      if #word >= 3 and word:find("^%a") then
        if last[word] then out[#out + 1] = { from = last[word], to = { row, col }, keys = "*", word = word } end
        last[word] = { row, col }
      end
    end
  end
  return out
end

local CLOSES = { [")"] = "(", ["]"] = "[", ["}"] = "{" }
function made.percent(lines)
  local out, open = {}, {}
  for row, line in ipairs(lines) do
    -- Vim treats brackets in quotes differently, so start again after a line that has any.
    if line:find("[\"'\\`]") then open = {} else
      for col, char in line:gmatch("()([%(%)%[%]{}])") do
        if not CLOSES[char] then open[#open + 1] = { row, col, char }
        else
          local from = table.remove(open)
          if from and from[3] ~= CLOSES[char] then open = {}
          elseif from and (row > from[1] or col - from[2] >= 6) then
            out[#out + 1] = { from = { from[1], from[2] }, to = { row, col }, keys = "%" }
            out[#out + 1] = { from = { row, col }, to = { from[1], from[2] }, keys = "%" }
          end
        end
      end
    end
  end
  return out
end

function made.paragraph(lines)
  local out = {}
  for from, line in ipairs(lines) do
    for _, way in ipairs(line ~= "" and { { 1, "}" }, { -1, "{" } } or {}) do
      local passed, at = 0, from + way[1]
      while lines[at] and passed < 3 do
        if lines[at] == "" and lines[at - way[1]] ~= "" then -- blank lines in a row are one stop
          passed = passed + 1
          if at > 1 and at < #lines and math.abs(at - from) >= 3 then
            out[#out + 1] = { from = { from, 1 }, to = { at, 1 }, keys = (passed > 1 and passed or "") .. way[2] }
          end
        end
        at = at + way[1]
      end
    end
  end
  return out
end

M.SKILLS = {}
for id, goals_in in pairs(made) do
  M.SKILLS[id] = function(rand)
    local file = M.FILES[rand(#M.FILES)]
    local all = lines_of(file[1])
    if not all then return nil end
    local lines = vim.list_slice(all, rand(#all - M.LINES + 1))
    lines = vim.list_slice(lines, 1, M.LINES)
    local goals = goals_in(lines)
    if #goals == 0 then return nil end
    local goal = goals[rand(#goals)]
    -- Put the marks in from the right, so that one doesn't move the other.
    local marks = { { goal.from, "▮" }, { goal.to, "◎" } }
    if goal.from[1] == goal.to[1] and goal.from[2] < goal.to[2] then marks = { marks[2], marks[1] } end
    for _, m in ipairs(marks) do
      local row, col = m[1][1], m[1][2]
      lines[row] = lines[row]:sub(1, col - 1) .. m[2] .. lines[row]:sub(col)
    end
    return challenges.make(id, ("In this %s file, %s"):format(file[2],
      goal.word and "jump to the next “" .. goal.word .. "”" or "move to the highlighted character"),
      table.concat(lines, "\n"), goal.keys, nil, { shorter = goal.shorter })
  end
end
return M
