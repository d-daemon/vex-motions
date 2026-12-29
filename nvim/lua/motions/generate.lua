-- Makes up new snippets, so you learn the motion and not the snippet. Each one picks where the goal is
-- first, then builds text in which the taught keys are the shortest sensible way there.
-- All chance comes from rand(n), which returns 1..n, so a seed always makes the same snippet.
local challenges = require("motions.challenges")
local judge = require("motions.judge")
local M = {}

local START, TARGET = "▮", "◎"
local GO = "Move to the highlighted character"
local WORDS = vim.split("account amber anchor basket bottle branch bridge bright button camera candle carbon castle "
  .. "circle copper corner cotton dinner dragon engine export fabric falcon filter finger forest frozen garden ginger "
  .. "global hammer harbor hidden import island jacket jungle kernel kitten ladder launch lemon letter listen magnet "
  .. "marble market meadow method mirror module monkey nephew number object orange oxygen packet palace pencil pepper "
  .. "planet pocket puzzle rabbit random record ribbon rocket sample shadow signal silver simple socket spring static "
  .. "string sudden summer switch system tablet temple thread ticket timber tunnel turtle update vector velvet violet "
  .. "wallet window winter wizard yellow zipper", " ")

local WIDEST = 9 -- words in a line: with 7 letters at most, that stays within 72 columns

local function between(rand, low, high) return low + rand(high - low + 1) - 1 end
local function word(rand, without)
  local w
  repeat w = WORDS[rand(#WORDS)] until not (without and w:find(without, 1, true))
  return w
end
local function words(rand, n, without)
  local out = {}
  for i = 1, n do out[i] = word(rand, without) end
  return out
end

-- A word with `letter` once, somewhere inside, and the mark `at` in front of it.
local function hiding(rand, letter, at)
  local w, col
  repeat
    w = WORDS[rand(#WORDS)]
    col = w:find(letter, 2, true)
  until col and col < #w and w:sub(1, 1) ~= letter and not w:find(letter, col + 1, true)
  return w:sub(1, col - 1) .. at .. w:sub(col)
end
local LETTERS = vim.split("a b c d e g i k l m n o p r s t u", " ")

function M.find(rand)
  local letter = LETTERS[rand(#LETTERS)]
  local before, after = words(rand, between(rand, 2, 4), letter), words(rand, between(rand, 2, 4), letter)
  local line = { hiding(rand, letter, TARGET) }
  local back = rand(3) == 1
  if back then before, after = after, before end
  line = table.concat(vim.list_extend(vim.list_extend(before, line), after), " ")
  if back then line = line:sub(1, -2) .. START .. line:sub(-1) else line = START .. line end
  return challenges.make("find", GO, line, (back and "F" or "f") .. letter)
end

function M.find_repeat(rand)
  local letter, times = LETTERS[rand(#LETTERS)], between(rand, 2, 4)
  local line = words(rand, 1, letter)
  for i = 1, times do
    line[#line + 1] = hiding(rand, letter, i == times and TARGET or "")
    if i < times and rand(2) == 1 then line[#line + 1] = word(rand, letter) end
  end
  line[#line + 1] = word(rand, letter)
  return challenges.make("find_repeat", GO, START .. table.concat(line, " "), "f" .. letter .. (";"):rep(times - 1),
    nil, { shorter = times > 2 and times .. "f" .. letter or nil })
end

-- `n` lines of a few words, with marks at the start of the given ones.
local function page(rand, n, start, target, blank)
  local out = {}
  for i = 1, n do
    out[i] = (i == start and START or "") .. (i == target and TARGET or "")
      .. (i == blank and "" or table.concat(words(rand, between(rand, 2, 4)), " "))
  end
  return table.concat(out, "\n")
end

function M.count(rand)
  local n = between(rand, 4, 9)
  if rand(3) == 1 then
    n = math.min(n, WIDEST - 2)
    local line = words(rand, n + 2)
    line[1], line[n + 1] = START .. line[1], TARGET .. line[n + 1]
    return challenges.make("count", GO, table.concat(line, " "), n .. "w")
  end
  local lines = between(rand, n + 3, 18)
  local top = between(rand, 2, lines - n - 1)
  if rand(2) == 1 then return challenges.make("count", GO, page(rand, lines, top, top + n), n .. "j") end
  return challenges.make("count", GO, page(rand, lines, top + n, top), n .. "k")
end

function M.file_ends(rand)
  local lines, kind = between(rand, 26, 40), rand(3)
  if kind == 1 then
    return challenges.make("file_ends", "Jump to the last line", page(rand, lines, between(rand, 1, lines - 10), lines), "G")
  elseif kind == 2 then
    local start = between(rand, 12, lines)
    -- Without a blank line on the way, { would be shorter.
    return challenges.make("file_ends", "Jump to the first line", page(rand, lines, start, 1, between(rand, 3, start - 1)), "gg")
  end
  local target = between(rand, 2, lines - 1)
  local start = target > lines / 2 and between(rand, 1, target - 10) or between(rand, target + 10, lines)
  return challenges.make("file_ends", "Jump to line " .. target, page(rand, lines, start, target), target .. "G")
end

function M.half_page(rand)
  local times, down = rand(2), rand(2) == 1
  local far = times * judge.HALF_PAGE
  local top = between(rand, 2, 39 - far)
  local how = times == 1 and "half a page %s (%d lines here)" or "a full page %s in two halves (%d lines)"
  return challenges.make("half_page", "Go " .. how:format(down and "down" or "up", far),
    page(rand, 40, down and top or top + far, down and top + far or top), (down and "<C-d>" or "<C-u>"):rep(times))
end

function M.search(rand)
  local goal, lines = word(rand), {}
  local at = between(rand, 6, 14) -- at least ten words away, so a count of w needs two digits
  for i = 1, between(rand, at + 1, 18) do
    lines[i] = words(rand, between(rand, 2, 5), goal)
  end
  table.insert(lines[at], between(rand, 2, #lines[at]), TARGET .. goal)
  for i, l in ipairs(lines) do lines[i] = table.concat(l, " ") end
  return challenges.make("search", GO, START .. table.concat(lines, "\n"), "/" .. goal .. "<CR>")
end

return M
