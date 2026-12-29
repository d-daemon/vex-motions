-- What the game teaches, in teaching order. `say` is the phrase that explains the keys: it is
-- shown as the first hint (without the keys) and can be spoken aloud.
local M = {}

M.list = {
  { id = "hjkl", keys = "h j k l", say = "left, down, up, right", needs = {} },
  { id = "words", keys = "w b e", say = "word forward, back, or to its end", needs = {} },
  { id = "line_ends", keys = "0 ^ $", say = "start or end of the line", needs = {} },
  { id = "delete", keys = "d + motion", say = "delete, then say how far", needs = { "words" } },
  { id = "insert_ends", keys = "I A", say = "insert at the start, or append at the end, of the line", needs = { "line_ends" } },
  { id = "inner_word", keys = "ciw diw", say = "change or delete, inner word", needs = { "delete" } },
  { id = "find", keys = "f t", say = "find a character, or go till just before it", needs = { "words" } },
  { id = "lines", keys = "dd cc yy p", say = "double the verb to act on the whole line", needs = { "delete" } },
  { id = "count", keys = "3j 5w", say = "a number repeats the motion", needs = { "hjkl", "words" } },
  { id = "file_ends", keys = "gg G 12G", say = "go to the top, the bottom, or a line number", needs = { "hjkl" } },
  { id = "inner_pair", keys = "ci( di{", say = "change or delete, inside the brackets", needs = { "inner_word" } },
  { id = "open_line", keys = "o O", say = "open a new line below or above", needs = { "insert_ends" } },
  { id = "to_end", keys = "D C", say = "delete or change to the end of the line", needs = { "delete", "line_ends" } },
  { id = "inner_quote", keys = 'ci" di\'', say = "change or delete, inside the quotes", needs = { "inner_word" } },
  { id = "search", keys = "/ n N", say = "search for text, then next or previous match", needs = { "find" } },
  { id = "change", keys = "c + motion", say = "change, then say how far", needs = { "delete" } },
  { id = "find_repeat", keys = "; ,", say = "repeat the last find, forward or back", needs = { "find" } },
  { id = "around_word", keys = "daw", say = "delete a word and the space around it", needs = { "inner_word" } },
  { id = "paragraph", keys = "{ }", say = "jump to the previous or next blank line", needs = { "hjkl" } },
  { id = "star", keys = "*", say = "jump to the next use of the word under the cursor", needs = { "search" } },
  { id = "yank", keys = "y + motion, p", say = "yank, which means copy, then put", needs = { "delete" } },
  { id = "percent", keys = "%", say = "jump to the matching bracket", needs = { "find" } },
  { id = "half_page", keys = "Ctrl-d Ctrl-u", say = "half a page down or up", needs = { "file_ends" }, chords = { "ctrl+d", "ctrl+u" } },
  { id = "find_operator", keys = "dt, cf)", say = "verb, then till or through a character", needs = { "find", "change" } },
  { id = "dot", keys = ".", say = "repeat the last change", needs = { "change", "find_repeat" } },
  { id = "line_above", keys = "- +", say = "first letter of the line above, or below", needs = { "hjkl", "line_ends" } },
  { id = "visual_char", keys = "v + motion", say = "select, then act on the selection", needs = { "delete" } },
  { id = "visual_line", keys = "V", say = "select whole lines, then act on them", needs = { "lines" } },
  { id = "visual_block", keys = "Ctrl-v", say = "select a block, then act on every line of it", needs = { "visual_char" }, chords = { "ctrl+v" } },
  { id = "undo", keys = "u", say = "undo the last change", needs = { "delete" } },
  { id = "redo", keys = "Ctrl-r", say = "redo what you just undid", needs = { "undo" }, chords = { "ctrl+r" } },
  { id = "replace", keys = "r", say = "replace one character", needs = { "hjkl" } },
  { id = "join", keys = "J", say = "join the next line to this one", needs = { "lines" } },
  { id = "case", keys = "~", say = "switch between small and capital letters", needs = { "hjkl" } },
  { id = "indent", keys = ">> <<", say = "shift the line right or left", needs = { "lines" } },
  { id = "indent_motion", keys = "> + motion", say = "shift, then say how far", needs = { "indent", "count" } },
  { id = "paragraph_object", keys = "dip dap", say = "inside a paragraph, or around it with its blank line", needs = { "inner_word", "paragraph" } },
  { id = "tag_object", keys = "cit dit", say = "change or delete, inside the tag", needs = { "inner_pair" } },
  { id = "bracket_object", keys = "ci[ di[", say = "change or delete, inside the square brackets", needs = { "inner_pair" } },
  { id = "marks", keys = "ma `a", say = "mark a place, then jump back to it", needs = { "file_ends" } },
  { id = "macro", keys = "qa q @a", say = "record keys, stop, then play them back", needs = { "dot", "count" } },
}

M.by_id = {}
for i, s in ipairs(M.list) do s.order = i; M.by_id[s.id] = s end

return M
