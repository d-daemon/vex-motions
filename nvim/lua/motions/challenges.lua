-- Practice snippets. In the text, ▮ sits just before the character the cursor starts on and ◎ just
-- before the character it must reach. Edits give the finished text instead of a target.
-- Goals are written by hand, never derived from the solution, so tests can check one against the other.
local M = { all = {} }

local START, TARGET = "▮", "◎"

-- The id comes from the content, so it stays the same when other challenges are added.
-- extra, all optional: prepare = edits made before you start, each undone on its own; record = true if q
-- may record; shorter = a shorter way that uses other keys.
function M.make(skill, prompt, text, solution, result, extra)
  local id = vim.fn.sha256(table.concat({ text, solution, result or "" }, "\n\n")):sub(1, 8)
  local ch = { id = skill .. "/" .. id, skill = skill, prompt = prompt, solution = solution, lines = {} }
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
  return vim.tbl_extend("error", ch, extra or {})
end
local function add(...) M.all[#M.all + 1] = M.make(...) end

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
add("delete", "Delete the word “old”", "remove the ▮old files", "dw", "remove the files")
add("delete", "Delete the last three words", "send it now▮ or maybe later", "d3e", "send it now")
add("delete", "Delete “not ”", "this is ▮not finished", "dw", "this is finished")

add("insert_ends", "Add ; to the end of the line", "let ▮x = 10", "A;<Esc>", "let x = 10;")
add("insert_ends", "Put # at the start of the line", "print(▮total)", "I#<Esc>", "#print(total)")
add("insert_ends", "Add , to the end of the line", "  ▮width = 80", "A,<Esc>", "  width = 80,")
add("insert_ends", "Put - at the start of the line", "buy ▮milk", "I- <Esc>", "- buy milk")
add("insert_ends", "Add : to the end of the line", "if r▮eady", "A:<Esc>", "if ready:")
add("insert_ends", "Put “not ” before the first word", "  ready ▮to go", "Inot <Esc>", "  not ready to go")

add("inner_word", "Change the word under the cursor to “new”", "the o▮ld value", "ciwnew<Esc>", "the new value")
add("inner_word", "Change the word under the cursor to “sum”", "return tot▮al + tax", "ciwsum<Esc>", "return sum + tax")
add("inner_word", "Delete just the word under the cursor (keep both spaces)", "left mid▮dle right", "diw", "left  right")
add("inner_word", "Change the word under the cursor to “max”", "limit = mini▮mum + 1", "ciwmax<Esc>", "limit = max + 1")
add("inner_word", "Change the word under the cursor to “west”", "go no▮rth today", "ciwwest<Esc>", "go west today")
add("inner_word", "Delete just the name (keep the dots)", "app.conf▮ig.name", "diw", "app..name")

add("find", GO, "▮total = price ◎* quantity", "f*")
add("find", GO, "▮user◎.name = input", "f.")
add("find", "Move to just before the comma", "▮call(firs◎t, second)", "t,")

add("lines", "Delete the whole line", "keep\ndele▮te me\nkeep too", "dd", "keep\nkeep too")
add("lines", "Duplicate this line below", "alpha\nbe▮ta\ngamma", "yyp", "alpha\nbeta\nbeta\ngamma")
add("lines", "Replace the whole line with “ok”", "start\nfix ▮this line\nend", "ccok<Esc>", "start\nok\nend")
add("lines", "Delete both lines marked x", "top\nx▮ one\nx two\nbottom", "2dd", "top\nbottom")
add("lines", "Move this line down by one", "se▮cond\nfirst\nthird", "ddp", "first\nsecond\nthird")
add("lines", "Replace the whole line with “done”", "wash▮ the car\nbuy milk", "ccdone<Esc>", "done\nbuy milk")

add("count", GO, numbered(9, 2, 8), "6j")
add("count", GO, numbered(9, 9, 4), "5k")
add("count", GO, "▮one two three four ◎five six", "4w")

add("file_ends", "Jump to the last line", numbered(30, 3, 30), "G")
add("file_ends", "Jump to the first line", numbered(30, 27, 1), "gg")
add("file_ends", "Jump to line 14", numbered(30, 1, 14), "14G")

add("inner_pair", "Change what's inside the parentheses to “x”", "local total = compute(▮alpha, beta)", "ci(x<Esc>", "local total = compute(x)")
add("inner_pair", "Empty the parentheses", "print(one, ▮two, three)", "di(", "print()")
add("inner_pair", "Empty the braces", "opts = {a = 1, ▮b = 2}", "di{", "opts = {}")
add("inner_pair", "Change what's inside the parentheses to “y”", "if (a ▮and b) then", "ci(y<Esc>", "if (y) then")
add("inner_pair", "Empty the inner parentheses", "max(1, min(▮2, 3))", "di(", "max(1, min())")
add("inner_pair", "Change what's inside the braces to “id”", "import { na▮me, age } from users", "ci{id<Esc>", "import {id} from users")

add("open_line", "Add a line “two” below this one", "o▮ne\nthree", "otwo<Esc>", "one\ntwo\nthree")
add("open_line", "Add a line “one” above this one", "t▮wo\nthree", "Oone<Esc>", "one\ntwo\nthree")
add("open_line", "Add a line “end” below this one", "if ready then\n▮go()", "oend<Esc>", "if ready then\ngo()\nend")
add("open_line", "Add a line “b” below this one", "▮a\nc\nd", "ob<Esc>", "a\nb\nc\nd")
add("open_line", "Add a line “# setup” above this one", "install▮()\nrun()", "O# setup<Esc>", "# setup\ninstall()\nrun()")
add("open_line", "Add a line “milk” below this one", "eggs\nbr▮ead", "omilk<Esc>", "eggs\nbread\nmilk")

add("to_end", "Delete from the cursor to the end of the line", "keep this▮ but not this part", "D", "keep this")
add("to_end", "Change the rest of the line to “nil”", "result = ▮compute(a, b, c)", "Cnil<Esc>", "result = nil")
add("to_end", "Delete the comment", "x = 1▮ -- remove this comment", "D", "x = 1")
add("to_end", "Delete from the cursor to the end of the line", "https://example.com▮/a/long/path", "D", "https://example.com")
add("to_end", "Change the rest of the line to “soon”", "we ship ▮on the first of May", "Csoon<Esc>", "we ship soon")
add("to_end", "Change the rest of the line to “0”", "timeout = ▮60 * 1000 + delay", "C0<Esc>", "timeout = 0")

add("inner_quote", "Change the quoted text to “hi”", 'say("good ▮morning all")', 'ci"hi<Esc>', 'say("hi")')
add("inner_quote", "Empty the quotes", "name = 'some ▮old name'", "di'", "name = ''")
add("inner_quote", "Change the quoted text to “no”", 'answer = "yes ▮please"', 'ci"no<Esc>', 'answer = "no"')
add("inner_quote", "Empty the quotes", 'title = "a long ▮draft title"', 'di"', 'title = ""')
add("inner_quote", "Change the quoted text to “dark”", "theme('ve▮ry light', 2)", "ci'dark<Esc>", "theme('dark', 2)")
add("inner_quote", "Change the quoted text to “ls”", "run `git ▮status` first", "ci`ls<Esc>", "run `ls` first")

add("search", GO, "▮start here\nsome text\nmore words\nthe ◎needle is here\nlast line", "/needle<CR>")
add("search", "Jump to the third “cat”", "▮pets\ncat one\ndog\ncat two\nbird\n◎cat three", "/cat<CR>nn")
add("search", "Jump to the “bug” above you", "a\nb\n◎bug one\nc\n▮here\nd\nbug two", "/bug<CR>N")

add("change", "Change “two words” to “one”", "say ▮two words now", "c2wone<Esc>", "say one now")
add("change", "Change the next word to “blue”", "color ▮red here", "cwblue<Esc>", "color blue here")
add("change", "Change from the cursor back to the line start to “b”", "old name▮ = 1", "c0b<Esc>", "b = 1")
add("change", "Change the next word to “fast”", "a ▮slow train", "cwfast<Esc>", "a fast train")
add("change", "Change “one or two” to “three”", "wait ▮one or two days", "c3wthree<Esc>", "wait three days")
add("change", "Change “size” to “area”", "print(▮size, name)", "cwarea<Esc>", "print(area, name)")

add("find_repeat", "Move to the third comma", "▮one, two, three◎, four, five", "f,;;", nil, { shorter = "3f," })
add("find_repeat", "Move to the third dash", "▮2026-12-28◎-draft", "f-;;", nil, { shorter = "3f-" })
add("find_repeat", "Move to the second dot", "▮app.user◎.name.first", "f.;")

add("around_word", "Delete the word and its space", "a big r▮ed ball", "daw", "a big ball")
add("around_word", "Delete the word and its space", "please do n▮ot stop", "daw", "please do stop")
add("around_word", "Delete the word and its space", "copy the wh▮ole file", "daw", "copy the file")
add("around_word", "Delete the word and its space", "open the fr▮ont door", "daw", "open the door")
add("around_word", "Delete the word and its space", "a real▮ly good plan", "daw", "a good plan")
add("around_word", "Delete the last word and the space before it", "read this tw▮ice", "daw", "read this")

add("paragraph", "Jump to the next blank line", "▮function one\n  body\n  body\nend\n◎\nfunction two\n  body\nend", "}")
add("paragraph", "Jump to the previous blank line", "intro\n◎\nfirst\nsecond\nthird\nfour▮th", "{")
add("paragraph", "Jump to the second blank line down", "▮a\nb\n\nc\nd\ne\n◎\nf", "2}")

add("star", "Jump to the next “total”", "▮total = 0\nfor x in list\n  sum(x)\nprint(◎total)", "*")
add("star", "Jump to the next “retry”", "def ▮retry():\n  pass\n\nlog()\nwait()\n◎retry()", "*")
add("star", "Jump to the next “path”", "open(▮path)\nread()\nclose()\nreturn ◎path", "*")

add("yank", "Copy this word and put it at the end of the line", "▮ab = x", "yiw$p", "ab = xab")
add("yank", "Copy “key ” and put it on the empty line", "▮key value\n", "ywjp", "key value\nkey ")
add("yank", "Copy to the end of the line and put it on the empty line", "say ▮hello there\n", "y$jp", "say hello there\nhello there")
add("yank", "Copy “total” and put it on the empty line", "to▮tal = 5\n", "yiwjp", "total = 5\ntotal")
add("yank", "Copy “red ” and put it on the empty line", "▮red green blue\n", "ywjp", "red green blue\nred ")
add("yank", "Copy what's inside the parentheses and put it on the empty line", "sum(▮a, b)\n", "yi(jp", "sum(a, b)\na, b")

add("percent", "Jump to the matching bracket", "if ▮(a and (b or c) and d◎) then", "%")
add("percent", "Jump to the matching brace", "▮{\n  one,\n  { two },\n  three\n◎}", "%")
add("percent", "Jump back to the matching bracket", "call◎(one, (two), three▮)", "%")

add("half_page", "Go half a page down (6 lines here)", numbered(40, 1, 7), "<C-d>")
add("half_page", "Go half a page up (6 lines here)", numbered(40, 40, 34), "<C-u>")
add("half_page", "Go a full page down in two halves (12 lines)", numbered(40, 1, 13), "<C-d><C-d>")

add("find_operator", "Delete everything up to the comma", "call(▮first_long_name, second)", "dt,", "call(, second)")
add("find_operator", "Delete through the colon", "▮warning: disk is full", "df:", " disk is full")
add("find_operator", "Change everything up to ) to “0”", "wait(▮timeout + delay)", "ct)0<Esc>", "wait(0)")
add("find_operator", "Delete everything up to the semicolon", "run(); ▮old_call(1, 2); stop()", "dt;", "run(); ; stop()")
add("find_operator", "Delete through the slash", "▮usr-local/bin", "df/", "bin")
add("find_operator", "Change everything up to ] to “1”", "list[▮index + offset]", "ct]1<Esc>", "list[1]")

add("dot", "Delete all three lines marked x", "▮x\nx\nx\nkeep", "dd..", "keep")
add("dot", "Change both “foo” to “a”", "▮foo and foo", "cwa<Esc>ww.", "a and a")
add("dot", "Add ; to both lines", "o▮ne\ntwo", "A;<Esc>j.", "one;\ntwo;")
add("dot", "Delete the first three words", "▮so well then we begin", "dw..", "we begin")
add("dot", "Put - at the start of both lines", "on▮e\ntwo", "I- <Esc>j.", "- one\n- two")
add("dot", "Change both “cat” to “dog”", "a ▮cat and a cat", "cwdog<Esc>3w.", "a dog and a dog")

add("line_above", GO, "if ready then\n  ◎start(engine)\n  wait(▮5)\nend", "-")
add("line_above", GO, "def main():\n    load(na▮me)\n    ◎save(name)", "+")
add("line_above", GO, "list:\n  ◎- apples\n  - pears\n  - green pl▮ums", "2-")
add("line_above", GO, "▮steps\n  one\n  two\n    ◎three\n  four", "3+")

add("visual_char", "Cover the number with stars", "card ▮4417 is yours", "ver*", "card **** is yours")
add("visual_char", "Switch both words to capitals", "say ▮hello there now", "v2e~", "say HELLO THERE now")
add("visual_char", "Delete just the word under the cursor", "a bad▮ly placed word", "viwd", "a  placed word", { shorter = "diw" })
add("visual_char", "Change “red green” to “blue”", "a ▮red green light", "v2ecblue<Esc>", "a blue light", { shorter = "c2eblue<Esc>" })

add("visual_line", "Switch the first two lines to capitals", "▮title\nname\ntext", "VjU", "TITLE\nNAME\ntext")
add("visual_line", "Delete the three lines marked x", "keep\n▮x\nx\nx\nkeep", "V2jd", "keep\nkeep", { shorter = "3dd" })
add("visual_line", "Replace both old lines with “new”", "start\no▮ld one\nold two\nend", "Vjcnew<Esc>", "start\nnew\nend", { shorter = "cjnew<Esc>" })

add("visual_block", "Put # at the start of all three lines", "▮one\ntwo\nthree", "<C-v>jjI#<Esc>", "#one\n#two\n#three")
add("visual_block", "Delete the “- ” from all three lines", "▮- one\n- two\n- three", "<C-v>jjld", "one\ntwo\nthree")
add("visual_block", "Change the column of 0 to 1", "a▮0b\nc0d\ne0f", "<C-v>jjr1", "a1b\nc1d\ne1f")
add("visual_block", "Add ; to the end of all three lines", "▮a = 1\nlong = 22\nb = 3", "<C-v>jj$A;<Esc>", "a = 1;\nlong = 22;\nb = 3;")

add("undo", "The line “beta” was deleted by mistake. Bring it back", "alpha\n▮beta\ngamma", "u", "alpha\nbeta\ngamma", { prepare = { "jdd" } })
add("undo", "The first word was deleted by mistake. Bring it back", "▮return total", "u", "return total", { prepare = { "dw" } })
add("undo", "The last two changes were mistakes. Take both back", "▮one two three four", "uu", "one two three four", { prepare = { "wdw", "D" } })
add("undo", "The last change broke this line. Take it back", "▮price = 10", "u", "price = 10", { prepare = { "A00 --<Esc>" } })

add("redo", "Deleting “old” was right, but you undid it. Delete it again", "keep\n▮old\nkeep too", "<C-r>", "keep\nkeep too", { prepare = { "jdd", "u" } })
add("redo", "You undid the ; at the end. Put it back", "▮let x = 10", "<C-r>", "let x = 10;", { prepare = { "A;<Esc>", "u" } })
add("redo", "You undid two deletes. Do both again", "▮one\ntwo\nthree", "<C-r><C-r>", "three", { prepare = { "dd", "dd", "uu" } })

add("replace", "Fix the typo: it should say “cat”", "the c▮ot sleeps", "ra", "the cat sleeps")
add("replace", "Change the 5 to 8", "port = 40▮50", "r8", "port = 4080")
add("replace", "Cover the three digits with -", "code ▮123 ok", "3r-", "code --- ok")

add("join", "Join these two lines", "o▮ne\ntwo\nthree", "J", "one two\nthree")
add("join", "Put the whole condition on one line", "if ready▮ and\n    willing then", "J", "if ready and willing then")
add("join", "Join all three lines", "red▮,\ngreen,\nblue", "3J", "red, green, blue")

add("case", "Start the sentence with a capital", "▮hello there", "~", "Hello there")
add("case", "Make the V small", "local ▮Value = 1", "~", "local value = 1")
add("case", "Switch “sql” to capitals", "my ▮sql query", "3~", "my SQL query")

add("indent", "Indent this line", "if ready then\n▮go()\nend", ">>", "if ready then\n  go()\nend")
add("indent", "Move this line back to the left", "start()\n  ▮stop()", "<lt><lt>", "start()\nstop()")
add("indent", "Indent this line twice", "list:\n▮- item\nend", ">>.", "list:\n    - item\nend")

add("indent_motion", "Indent this line and the next", "if ready then\n▮load()\ngo()\nend", ">j", "if ready then\n  load()\n  go()\nend")
add("indent_motion", "Move these three lines back to the left", "  ▮one\n  two\n  three\nfour", "<lt>2j", "one\ntwo\nthree\nfour")
add("indent_motion", "Indent everything up to the blank line", "▮a\nb\nc\nd\n\ne", ">}", "  a\n  b\n  c\n  d\n\ne")

add("paragraph_object", "Delete this paragraph and the blank line after it", "first\nst▮ill first\n\nsecond", "dap", "second")
add("paragraph_object", "Empty this paragraph, but keep the blank lines around it", "top\n\none\nt▮wo\nthree\n\nend", "dip", "top\n\n\nend")
add("paragraph_object", "Replace this paragraph with “new”", "top\n\nold o▮ne\nold two\n\nend", "cipnew<Esc>", "top\n\nnew\n\nend")

add("tag_object", "Change the text in the tag to “hi”", "<b>good ▮morning</b>", "cithi<Esc>", "<b>hi</b>")
add("tag_object", "Empty the list item", "<ul><li>buy ▮milk</li></ul>", "dit", "<ul><li></li></ul>")
add("tag_object", "Change the heading to “Home”", "<h1>\n  The o▮ld page\n</h1>", "citHome<Esc>", "<h1>Home</h1>")

add("bracket_object", "Empty the square brackets", "sizes = [1, ▮2, 3]", "di[", "sizes = []")
add("bracket_object", "Change the index to “0”", "print(list[na▮me + 1])", "ci[0<Esc>", "print(list[0])")
add("bracket_object", "Change what's inside the inner square brackets to “x”", "grid = [[a, ▮b], [c, d]]", "ci[x<Esc>", "grid = [[x], [c, d]]")

add("marks", "Delete the first line, then come back and delete the rest of this one", "delete me\none\ntwo\nthree\nfour\nfive\nsix▮ and more\nseven",
  "maggdd`aD", "one\ntwo\nthree\nfour\nfive\nsix\nseven")
add("marks", "Add ; to the last line, then come back and delete “bad ”", "a ▮bad start\nb\nc\nd\ne\nthe end", "maGA;<Esc>`adw", "a start\nb\nc\nd\ne\nthe end;")
add("marks", "Put # on the first line, then come back and make this letter a capital", "title\none\ntwo\nthree\nfour\ncall ▮bob now",
  "maggI#<Esc>`a~", "#title\none\ntwo\nthree\nfour\ncall Bob now")

local RECORD = { record = true }
add("macro", "Add ; to all four lines. Record it once, then play it", "▮one\ntwo\nthree\nfour", "qaA;<Esc>jq3@a", "one;\ntwo;\nthree;\nfour;", RECORD)
add("macro", "Put every line in quotes", "▮red\ngreen\nblue", 'qaI"<Esc>A"<Esc>jq2@a', '"red"\n"green"\n"blue"', RECORD)
add("macro", "Delete the first word of every line and add a comma", "▮1 red\n2 green\n3 blue\n4 pink", "qa0dwA,<Esc>jq3@a", "red,\ngreen,\nblue,\npink,", RECORD)

function M.for_skill(id)
  return vim.tbl_filter(function(c) return c.skill == id end, M.all)
end

return M
