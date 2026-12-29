# Vex Motions

![Vex Motions](media/banner.svg)

**Learn Vim motions in Rex terminal, minus the vexing part.**

Practice Vim motions in short daily rounds inside the [Rex](https://www.superlogical.com/rex) terminal, with a coach that spots slow habits while you edit.

- **Play** opens a floating pane with a round of about ten short challenges, in real Neovim.
- **Coach** sits below the Neovim you work in, spots slow habits such as `jjjjjjjj`, and adds them to your next round.

Already use Vim? The first launch finds your level, so you skip what you know.

## Install

You need [Rex](https://www.superlogical.com/rex) 1.0.1 or newer and [Neovim](https://neovim.io/) 0.11 or newer.

With [rexpkg](https://github.com/bedirhangull/rexpkg):

```sh
rexpkg install vex-motions
```

Options then go in `rexpkg/options.lua`, under `vex-motions`.

Or by hand:

```sh
git clone https://github.com/d-daemon/vex-motions ~/.config/rex/plugins/vex-motions
```

```lua
-- ~/.config/rex/init.lua
require("plugins.vex-motions").setup()
```

```sh
rex config reload
```

Then open the command palette and type **Vex**:

| Action | Name | What it does |
|---|---|---|
| Vex Motions: Play Today's Round | `vex_motions_play` | Opens the game, or returns to it |
| Vex Motions: Toggle Coach | `vex_motions_coach` | Turns the coach on for Neovim, now and each time you open it; run again to turn it off |

## Options

No keys are bound unless you ask.

| Option | Default | What it does |
|---|---|---|
| `key` | none | Shortcut for Play, such as `"cmd+shift+m"` |
| `coach_key` | none | Shortcut for the coach |
| `coach_position` | `"below"` | Where the coach opens: `"below"` your editor, or to the `"right"` |
| `nvim` | `"nvim"` | The Neovim to run the game in |
| `state_dir` | `~/.local/state/vex-motions` | Where progress is kept |

```lua
require("plugins.vex-motions").setup{ key = "cmd+shift+m" }
```

If the pane says Neovim wasn't found, set `nvim` to its full path (`command -v nvim` prints it).

## Where it works

Tested in Rex for Mac with a local server. The game and coach run on the machine of the Rex server, so Neovim must be installed there. Linux servers are untested, and Windows isn't supported.

## What it reads and runs

- Runs `nvim` in its own panes, without your config. The coach and "my keys" also run `ps`, to find the Neovim in the focused pane. After a resize, the coach runs `rex` to read its pane's size.
- While the coach is on, keeps one small script (`watch.lua`) running in the background. Rex tells it when a program starts in a pane, and it reacts only to `nvim`. Turning the coach off stops it.
- Connects to that Neovim through its own local socket. See [the coach](#the-coach) for exactly what it reads.
- Asks Rex which `ctrl` shortcuts it uses. If one hides a key the game teaches, such as `ctrl+d`, that skill is left out.
- Writes only `progress.json`, `habits.json`, `keymaps.json`, the coach's size (`coach_below.json` or `coach_right.json`) and `coach_on` while the coach is on, in the state folder. Delete the folder to start over.
- With voice on (off by default), runs the macOS `say` command. Nothing uses the network.

## How it teaches

| Common problem | What the game does | Based on |
|---|---|---|
| Reading a cheat sheet doesn't stick | Gives you the goal, not the keys. Tab gives a hint, Tab again the answer | [Grossman et al., CHI 2007](https://www.dgp.toronto.edu/~ravin/papers/chi2007_learninghotkeys.pdf) |
| Falling back to `hjkl` and arrows | Blocks the 4th repeat during rounds. The same study found disabling the slow route raised hotkey use from 28.9% to 72.8% | [Grossman et al., CHI 2007](https://www.dgp.toronto.edu/~ravin/papers/chi2007_learninghotkeys.pdf) |
| Forgetting | Skills return after 1, 3, 7, 16, then 35 days | [Kostuk and Gutwin, GI 2026](https://cs.uwaterloo.ca/~dvogel/gi2026/posters/1025c.pdf) |
| Knowing a key but not when to use it | Mixes skills, so you have to choose | [Contextual interference meta-analysis](https://pubmed.ncbi.nlm.nih.gov/39205981/) |
| Too much to memorize | Teaches phrases: change + inside + parentheses = `ci(` | trust me bro (source: me) |

**How strong is this evidence?** Mixed. The hotkey study was a controlled experiment, but about menus, not Vim. The spacing study had 13 people and found no significant difference in final test scores. The mixing research is about motor skills in general. Nobody has yet measured whether this game works.

There are no lives, timers or streaks. Any keys that reach the goal are right, but a skill only counts as "from memory" if you used its own keys. Otherwise you see them, and it comes back tomorrow.

Backspace restarts the current question at any point, even after you solve it, so you can repeat it for muscle memory. Only your first result counts.

## Your own keybinds

Remapped `H` to `^`, use `jk` for Esc, or type on Colemak? Open the game from a pane running your Neovim, then press `k` on the welcome or end screen to turn on **my keys**. Prompts, answers and key counts then use your mappings, and the game remembers them. It's off until you turn it on.

- **What's copied:** simple mappings, where a key stands for built-in motions or edits. Mappings that call plugins, functions or `:` commands are left out, so those keys do what plain Vim does in the game.
- **How:** they're read from the Neovim you already have open. The plugin never starts your config itself.
- If your mappings leave no way to press a built-in key, challenges that need it are skipped.

The coach always understands these mappings, and suggests shorter ways in your keys.

## The coach

Turn it on once and it opens with every Neovim you start in Rex, until you turn it off. Press `q` in its pane to close it for that Neovim only. It stays out of the way when Git opens Neovim for a commit message.

It opens below your editor, at a fifth of the height. Drag the border to resize it, and it opens at that size next time.

It waits until you pause, then shows one suggestion. Press `s` in its pane for **strict** mode, which blocks the 4th repeated `hjkl` or arrow key in your editor. Strict is always off when the coach starts.

It needs no change to your Neovim config: it connects through the socket Neovim opens by default. It works with a Neovim on the same machine that wasn't started with `--listen`.

**Privacy.** The coach sees which normal-mode commands you press. It never reports text you type, searches, file names, or the character after `f`, `t` or `r`. It saves only skill names, counts, dates and its own pane size. Nothing uses the network. It also reads your simple mappings (see above). Keys that run a plugin or function, macros, and special windows are ignored.

**Safety.** If the coach closes, crashes or loses its connection, it stops watching and all your keys work normally. The tests cover this, including killing it in strict mode.

## Development

```sh
tests/run.sh                        # everything, in parallel
tests/run.sh tests/test_coach.lua   # one file
```

Challenges are in `nvim/lua/motions/challenges.lua`. Each has a hand-written goal, and the tests replay its solution in real Neovim to check they agree.

## Credits

The floating-tutor approach was inspired by [Rex Tutor](https://github.com/jaipandya/rex-tutor) by Jai Pandya.

Vex Motions is an independent project, not affiliated with or endorsed by Vim, Superlogical, or Google. The banner's obstacle is a pixel-art homage to the Vim logo, which belongs to its respective owners and isn't covered by this project's MIT license.

[MIT](LICENSE)
