-- A made-up personal config for tests: Colemak-style movement, H/L for line ends, jk for Esc.
vim.g.mapleader = " "
local m = vim.keymap.set
m({"n","x","o"},"n","j"); m({"n","x","o"},"e","k"); m({"n","x","o"},"i","l"); m({"n","x","o"},"k","n"); m({"n","x","o"},"j","e"); m("n","l","i"); m({"x","o"},"l","i")
m({"n","x","o"},"H","^"); m({"n","x","o"},"L","$"); m("i","jk","<Esc>")
m("n","gs",function() end); m("n","<leader>w","<cmd>w<cr>")
