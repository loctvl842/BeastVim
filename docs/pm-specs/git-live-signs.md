---
name: git-live-signs
description: Gutter git signs (unstaged and staged) follow git add, commit and branch switches live, in every kind of checkout, without a focus change or a save
generated: 2026-12-23
---

# Summary

The gutter signs in a file (changed lines, and a desaturated colour for lines that are staged) only re-read git when you save, when Neovim regains focus, or when you stage or reset from Neovim itself. Run `git add`, `git commit` or a branch switch in a terminal inside Neovim and the signs stay wrong. This spec makes the signs follow those commands live, the same way the explorer markers and the statusline branch already do.

Split out of the git lib's Neovim 0.13 review (`nvim-0.13/proposals/git.md`, proposal P4). The shared git-directory finder and watcher it first called for now exist (they were built for the explorer and statusline); this spec only makes the git signs use them.

---

# Problem

You edit a file, then open a terminal split (or lazygit in a float) inside Neovim and run `git add -p` or `git commit`. Neovim never loses focus, so nothing tells the gutter. The staged tier shows the old state, a committed change still looks staged, and after a branch switch the signs compare against the old branch. They fix themselves only when you save or switch to another application and back.

The same is true in a linked worktree or a submodule, which is where this repo's own workflow lives (one worktree per feature).

## Why not only autoread

Neovim 0.13's `autoread` already reloads an open buffer when its file changes on disk, and the signs follow that reload (scenario 3 works that way and needs no new code). But `git add`, `git restore --staged` and `git commit` change what git stores, not the file, so no reload happens. Checked on 0.13.0 with an open buffer: `git add` and `git commit` produced no event at all, a branch switch that changed the file produced one reload. Only the `index` and `HEAD` files tell us about the first group, so a small watch on them is the missing piece. It only matters for files that are open.

## Why now

The explorer markers and the statusline branch already update live, including in worktrees. The gutter signs are the one git display that still lags, so the three disagree after every `git add`.

---

# Target Behavior

Same file, same terminal command. Before:

```
STATE 1 - a.txt has two edited lines, nothing staged

  4   line 4
  5 ┊ line five changed            <- unstaged sign (normal colour)
  6   line 6
 ...
 20 ┊ line twenty changed           <- unstaged sign

STATE 2 - in a terminal inside Neovim: git add -p (stage the first hunk)
          nothing happens on screen; focus never left Neovim

  5 ┊ line five changed            <- still the normal colour (stale)
```

After (about a second later, no focus change, no save):

```
STATE 2 - same command

  4   line 4
  5 ┊ line five changed            <- same bar, desaturated staged colour
  6   line 6
 ...
 20 ┊ line twenty changed           <- unchanged, still unstaged
```

```
STATE 3 - in the terminal: git commit -m "five"

  5   line five changed            <- no sign, the line is now committed
 20 ┊ line twenty changed           <- still unstaged
```

```
STATE 4 - in the terminal: git switch other-branch   (a.txt differs there)

  the buffer reloads from disk, and the signs now compare against other-branch
```

---

# Scenarios

## 1 - Stage in a terminal inside Neovim (happy path)

```
Step 1: open a.txt, which has two edited lines; the gutter shows two normal signs
Step 2: open a terminal split (:terminal) and run: git add -p, stage the first hunk
  What you see: about a second later the first sign becomes the desaturated staged colour,
                the second stays normal; you did not leave Neovim or save
```

## 2 - Commit in a terminal

```
Step 1: with the first hunk staged (scenario 1), run in the terminal: git commit -m "five"
  What you see: the staged sign disappears (the line now matches HEAD);
                the unstaged sign on the other line stays
```

## 3 - Switch branch in a terminal

```
Step 1: run in the terminal: git switch other-branch
  What you see: a.txt reloads (Neovim's own reload on external change),
                and the signs describe the difference from other-branch, not from the old one
```

## 4 - A linked worktree and a submodule

```
Step 1: open a file in a worktree (git worktree add ../demo -b feat/demo) or in a submodule
Step 2: run git add in a terminal inside that Neovim
  What you see: the same live update as in a normal checkout (today these stay stale)
```

## 5 - Stage from Neovim itself (no regression)

```
Step 1: put the cursor on a changed line and stage the hunk with the usual key
  What you see: the sign turns into the staged tier once, with no flicker or second repaint
```

## 6 - Many commands in a row

```
Step 1: run git add -A on a repo with many changed files, or start a rebase
  What you see: signs in every open file of that repo settle after the command;
                Neovim stays responsive (no freeze, no burst of repaints)
```

## 7 - A command that does not touch the index (edge)

```
Step 1: run git commit --amend with nothing new staged (only the message changes)
  What you see: nothing changes on screen, correctly: the file's staged and unstaged
                signs are the same
  If git does not rewrite the index at all, the signs refresh at the next save or
  focus change, as they do today
```

## 8 - Closing files (edge)

```
Step 1: close every file of a repo, keep working elsewhere
  What you see: nothing; no leftover work happens for that repo any more
```

---

# Behavior Rules

- Signs of every open file in the repository refresh when `git add`, `git restore --staged`, `git commit`, `git switch`/`checkout`, `git stash`, `git reset` or a rebase changes the staging area or the checked-out commit, wherever the command runs (terminal split, lazygit float, another application).
- It works in a normal checkout, a linked worktree and a submodule.
- A burst of git activity (a rebase, `git add -A`) causes one refresh per file after it settles, not one per git write.
- Staging or resetting from Neovim itself refreshes once, as today; the new live refresh does not repaint a second time.
- Files that the git signs ignore (huge files, special buffers, files outside a repository) are not affected.
- The existing refresh on save and on focus stays; it is the fallback for anything the live refresh cannot see.
- A repository with no open file costs nothing in the background.

---

# Success Criteria

- [ ] Scenarios 1 to 4: signs update about a second after the git command, without a save or a focus change, in a normal checkout, a worktree and a submodule.
- [ ] Scenario 5: staging from Neovim does not visibly repaint twice.
- [ ] Scenario 6: Neovim stays responsive during `git add -A` on a large change set.
- [ ] Scenario 8: closing the last file of a repo leaves nothing watching it.
- [ ] No regression in the existing refresh on save and on focus.
- [ ] Diff and blame benches unchanged; no log entry per git write beyond one short DEBUG line per refresh.

---

# Out of Scope

- The explorer markers and the statusline branch: already live and worktree-aware (PR #22). This spec does not touch them.
- Watching branch refs (`refs/heads/*`): a commit that leaves the index byte-identical is picked up at the next save or focus change (scenario 7).
- Reloading the file on external change: that is Neovim's own `autoread`, unchanged.
- Any new setting: the live refresh is always on; no option is added.
