-- Practice snippets. In the text, ▮ sits just before the character the cursor starts on and ◎ just
-- before the character it must reach. Edits give the finished text instead of a target.
-- Goals are written by hand, never derived from the solution, so tests can check one against the other.
local M = { all = {} }

local START, TARGET = "▮", "◎"

local function add(skill, prompt, text, solution, result)
  local ch = { id = skill .. "/" .. (#M.all + 1), skill = skill, prompt = prompt, solution = solution, lines = {} }
  for i, line in ipairs(vim.split(text, "\n", { plain = true })) do
    -- Marks are removed left to right, so the second one's column is measured without the first.
    for _ = 1, 2 do
      local s, t = line:find(START, 1, true), line:find(TARGET, 1, true)
      if s and (not t or s < t) then
        ch.cursor = { i, s - 1 }
        line = line:sub(1, s - 1) .. line:sub(s + #START)
      elseif t then
        ch.target = { i, t - 1 }
        line = line:sub(1, t - 1) .. line:sub(t + #TARGET)
      end
    end
    ch.lines[i] = line
  end
  if result then ch.result = vim.split(result, "\n", { plain = true }) end
  M.all[#M.all + 1] = ch
end

local GO = "Move to the highlighted character"
local function numbered(n, start, target)
  local out = {}
  for i = 1, n do
    out[i] = (i == start and START or "") .. (i == target and TARGET or "") .. ("item %02d"):format(i)
  end
  return table.concat(out, "\n")
end

add("hjkl", GO, "▮red\ngreen\n◎blue", "jj")
add("hjkl", GO, "one\n◎two\nthree\n▮four", "kk")
add("hjkl", GO, "ab▮c◎d\nefgh", "l")
add("hjkl", GO, "a◎bc▮d\nefgh", "hh")

add("words", GO, "▮open the ◎door slowly", "ww")
add("words", GO, "return first ◎second ▮third", "b")
add("words", GO, "▮catalogu◎e of books", "e")
add("words", GO, "let ▮count = ◎total", "ww")

add("line_ends", GO, "the quick brown ▮fox jumps over the dog◎s", "$")
add("line_ends", GO, "◎name, email, phone, ▮address", "0")
add("line_ends", "Move to the first letter of the line", "    ◎return value or ▮default", "^")

add("delete", "Delete the word “very”", "a ▮very good idea", "dw", "a good idea")
add("delete", "Delete “really quite ”", "it is ▮really quite simple", "d2w", "it is simple")
add("delete", "Delete back to the start of the line", "TODO: ▮ship it", "d0", "ship it")

add("insert_ends", "Add ; to the end of the line", "let ▮x = 10", "A;<Esc>", "let x = 10;")
add("insert_ends", "Put # at the start of the line", "print(▮total)", "I#<Esc>", "#print(total)")
add("insert_ends", "Add , to the end of the line", "  ▮width = 80", "A,<Esc>", "  width = 80,")

add("inner_word", "Change the word under the cursor to “new”", "the o▮ld value", "ciwnew<Esc>", "the new value")
add("inner_word", "Change the word under the cursor to “sum”", "return tot▮al + tax", "ciwsum<Esc>", "return sum + tax")
add("inner_word", "Delete just the word under the cursor (keep both spaces)", "left mid▮dle right", "diw", "left  right")

add("find", GO, "▮total = price ◎* quantity", "f*")
add("find", GO, "▮user◎.name = input", "f.")
add("find", "Move to just before the comma", "▮call(firs◎t, second)", "t,")

add("lines", "Delete the whole line", "keep\ndele▮te me\nkeep too", "dd", "keep\nkeep too")
add("lines", "Duplicate this line below", "alpha\nbe▮ta\ngamma", "yyp", "alpha\nbeta\nbeta\ngamma")
add("lines", "Replace the whole line with “ok”", "start\nfix ▮this line\nend", "ccok<Esc>", "start\nok\nend")

add("count", GO, numbered(9, 2, 8), "6j")
add("count", GO, numbered(9, 9, 4), "5k")
add("count", GO, "▮one two three four ◎five six", "4w")

add("file_ends", "Jump to the last line", numbered(30, 3, 30), "G")
add("file_ends", "Jump to the first line", numbered(30, 27, 1), "gg")
add("file_ends", "Jump to line 14", numbered(30, 1, 14), "14G")

add("inner_pair", "Change what's inside the parentheses to “x”", "local total = compute(▮alpha, beta)", "ci(x<Esc>", "local total = compute(x)")
add("inner_pair", "Empty the parentheses", "print(one, ▮two, three)", "di(", "print()")
add("inner_pair", "Empty the braces", "opts = {a = 1, ▮b = 2}", "di{", "opts = {}")

add("open_line", "Add a line “two” below this one", "o▮ne\nthree", "otwo<Esc>", "one\ntwo\nthree")
add("open_line", "Add a line “one” above this one", "t▮wo\nthree", "Oone<Esc>", "one\ntwo\nthree")
add("open_line", "Add a line “end” below this one", "if ready then\n▮go()", "oend<Esc>", "if ready then\ngo()\nend")

add("to_end", "Delete from the cursor to the end of the line", "keep this▮ but not this part", "D", "keep this")
add("to_end", "Change the rest of the line to “nil”", "result = ▮compute(a, b, c)", "Cnil<Esc>", "result = nil")
add("to_end", "Delete the comment", "x = 1▮ -- remove this comment", "D", "x = 1")

add("inner_quote", "Change the quoted text to “hi”", 'say("good ▮morning all")', 'ci"hi<Esc>', 'say("hi")')
add("inner_quote", "Empty the quotes", "name = 'some ▮old name'", "di'", "name = ''")
add("inner_quote", "Change the quoted text to “no”", 'answer = "yes ▮please"', 'ci"no<Esc>', 'answer = "no"')

add("search", GO, "▮start here\nsome text\nmore words\nthe ◎needle is here\nlast line", "/needle<CR>")
add("search", "Jump to the third “cat”", "▮pets\ncat one\ndog\ncat two\nbird\n◎cat three", "/cat<CR>nn")
add("search", "Jump to the “bug” above you", "a\nb\n◎bug one\nc\n▮here\nd\nbug two", "/bug<CR>N")

add("change", "Change “two words” to “one”", "say ▮two words now", "c2wone<Esc>", "say one now")
add("change", "Change the next word to “blue”", "color ▮red here", "cwblue<Esc>", "color blue here")
add("change", "Change from the cursor back to the line start to “b”", "old name▮ = 1", "c0b<Esc>", "b = 1")

add("find_repeat", "Move to the third comma", "▮one, two, three◎, four, five", "f,;;")
add("find_repeat", "Move to the third dash", "▮2026-12-28◎-draft", "f-;;")
add("find_repeat", "Move to the second dot", "▮app.user◎.name.first", "f.;")

add("around_word", "Delete the word and its space", "a big r▮ed ball", "daw", "a big ball")
add("around_word", "Delete the word and its space", "please do n▮ot stop", "daw", "please do stop")
add("around_word", "Delete the word and its space", "copy the wh▮ole file", "daw", "copy the file")

add("paragraph", "Jump to the next blank line", "▮function one\n  body\n  body\nend\n◎\nfunction two\n  body\nend", "}")
add("paragraph", "Jump to the previous blank line", "intro\n◎\nfirst\nsecond\nthird\nfour▮th", "{")
add("paragraph", "Jump to the second blank line down", "▮a\nb\n\nc\nd\ne\n◎\nf", "2}")

add("star", "Jump to the next “total”", "▮total = 0\nfor x in list\n  sum(x)\nprint(◎total)", "*")
add("star", "Jump to the next “retry”", "def ▮retry():\n  pass\n\nlog()\nwait()\n◎retry()", "*")
add("star", "Jump to the next “path”", "open(▮path)\nread()\nclose()\nreturn ◎path", "*")

add("yank", "Copy this word and put it at the end of the line", "▮ab = x", "yiw$p", "ab = xab")
add("yank", "Copy “key ” and put it on the empty line", "▮key value\n", "ywjp", "key value\nkey ")
add("yank", "Copy to the end of the line and put it on the empty line", "say ▮hello there\n", "y$jp", "say hello there\nhello there")

add("percent", "Jump to the matching bracket", "if ▮(a and (b or c) and d◎) then", "%")
add("percent", "Jump to the matching brace", "▮{\n  one,\n  { two },\n  three\n◎}", "%")
add("percent", "Jump back to the matching bracket", "call◎(one, (two), three▮)", "%")

add("half_page", "Go half a page down (6 lines here)", numbered(40, 1, 7), "<C-d>")
add("half_page", "Go half a page up (6 lines here)", numbered(40, 40, 34), "<C-u>")
add("half_page", "Go a full page down in two halves (12 lines)", numbered(40, 1, 13), "<C-d><C-d>")

add("find_operator", "Delete everything up to the comma", "call(▮first_long_name, second)", "dt,", "call(, second)")
add("find_operator", "Delete through the colon", "▮warning: disk is full", "df:", " disk is full")
add("find_operator", "Change everything up to ) to “0”", "wait(▮timeout + delay)", "ct)0<Esc>", "wait(0)")

add("dot", "Delete all three lines marked x", "▮x\nx\nx\nkeep", "dd..", "keep")
add("dot", "Change both “foo” to “a”", "▮foo and foo", "cwa<Esc>ww.", "a and a")
add("dot", "Add ; to both lines", "o▮ne\ntwo", "A;<Esc>j.", "one;\ntwo;")

function M.for_skill(id)
  return vim.tbl_filter(function(c) return c.skill == id end, M.all)
end

return M
