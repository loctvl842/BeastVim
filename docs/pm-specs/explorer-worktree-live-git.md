---
name: explorer-worktree-live-git
description: Explorer git markers update live in a linked worktree and in a submodule, the same as in a normal checkout
generated: 2026-12-22
---

# Summary
The explorer's git markers already follow `git add`, `git commit` and branch switches live in a normal checkout. This spec makes them do the same in a linked worktree and in a submodule, where today they stay frozen until you click back into the window or save a file. (Fixes issue #21.)

---

# Problem

You work in a second checkout of the same project (a "worktree", for example one made with `git worktree add` to test a feature in its own Neovim) or inside a submodule. You open a terminal inside Neovim and run `git add a.txt`. In a normal checkout the marker next to `a.txt` changes to its staged look within about a second. In a worktree or submodule, nothing happens: the marker keeps its old look. It only catches up when you refocus the Neovim window or save a file.

So the same action gives a live answer in one folder and a stale one in the next, and nothing on screen tells you which one you are in.

## Why now
This repo's own workflow is one worktree per feature, each tested as its own Neovim. The place where the markers are stale is the place the user spends most of their time.

---

# Target Behavior

Same as a normal checkout, in all three kinds of folder:

```
STATE 1 — worktree open, a.txt edited, nothing staged:

  ▾ BeastVim-demo
    ▸ lua
      a.txt        M
      b.txt

─────────────────────────────────────────
STATE 2 — in a terminal: git add a.txt
          (about a second later, no focus change, no save)

  ▾ BeastVim-demo
    ▸ lua
      a.txt        M  (staged)
      b.txt

─────────────────────────────────────────
STATE 3 — in a terminal: git commit -m "wip"

  ▾ BeastVim-demo
    ▸ lua
      a.txt
      b.txt

─────────────────────────────────────────
STATE 4 — in a terminal: git switch -c other   (branch badge follows too)

  ▾ BeastVim-demo   other
    ▸ lua
      a.txt
      b.txt
```

The same three states apply when the explorer is rooted in a submodule.

---

# Scenarios

## 1 - Stage and commit in a worktree (happy path)

```
Step 1: Open Neovim in a worktree, edit a.txt, open the explorer.
  a.txt shows M.

Step 2: In a :terminal inside Neovim, run  git add a.txt
  About a second later a.txt shows its staged look. No click, no save.

Step 3: Run  git commit -m "wip"
  a.txt goes back to normal.
```

## 2 - Change made from outside Neovim

```
Step 1: Neovim sits in the background with only the explorer open, in a worktree.

Step 2: A coding agent or another terminal runs  git add  in that worktree.
  The marker updates within about a second without focusing Neovim.
```

## 3 - Submodule

```
Step 1: Open the explorer rooted in a submodule folder.
Step 2: Run  git add  inside the submodule.
  The markers in the submodule update live, same as scenario 1.
```

## 4 - Two worktrees of one project open side by side

```
Step 1: Worktree A and worktree B are each open in their own Neovim.
Step 2: In A: git add a.txt
  A's marker updates. B's markers do not change, because B's own
  staged files did not change.
```

## 5 - Normal checkout (no regression)

```
Step 1: Open a normal checkout. Run git add / commit / switch.
  Markers update live exactly as today. Nothing looks or feels different.
```

## 6 - Folder that is not a git repo

```
Step 1: Open the explorer in a plain folder with no git.
  No markers, no error, no message, same as today.
```

---

# Behavior Rules

- A worktree and a submodule are treated as full git folders for markers and the branch badge. There is no visible difference from a normal checkout.
- A change in one worktree only refreshes that worktree's markers, not the others'.
- Opening the explorer deep inside a worktree or submodule still finds the right project root for the markers (today the root lookup is separate from the live updating; both must work).
- The branch name shown in the statusline keeps working as it does today. No visible change there.
- No new settings, no new messages.

---

# Success Criteria

- [ ] In a linked worktree, `git add`, `git commit` and a branch switch from a terminal update the markers within about a second, with no focus change and no save.
- [ ] The same in a submodule.
- [ ] A normal checkout behaves exactly as before.
- [ ] A non-git folder shows no markers and no error.
- [ ] Staging in one worktree does not trigger a refresh in another worktree's explorer.
- [ ] No extra visible delay or flicker compared with a normal checkout.

---

# Out of Scope

- Any new marker, color or badge. Only liveness changes.
- Statusline and the git lib looking different. The issue notes that the explorer, the git lib and the statusline each find the git folder on their own and suggests one shared finder. That is an internal consolidation with no visible change, so it is not specified here. **Open question for review:** do this as part of this fix (one PR, larger but removes the duplicated logic that caused the bug), or fix the explorer first and consolidate in a follow-up PR?
