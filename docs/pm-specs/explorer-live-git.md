---
name: explorer-live-git
description: Explorer git markers update on their own, within about a second, without focusing Neovim
generated: 2026-12-21
---

# Summary
The explorer's git markers (modified, new, staged, committed, branch) follow what happens in the project as it happens, even while Neovim is in the background and nobody touches it. Edits, new and deleted files, `git add`, `git commit` and branch switches done in another terminal or by a coding agent show up in about a second.

---

# Problem

You keep Neovim open on a project with only the explorer visible, and a coding agent (or you, in another terminal) works in the same folder. New files and renames appear in the tree right away, but the git markers do not move: a file the agent just edited shows no change, a file that was committed still shows as modified, a new branch is not noticed. The markers only catch up when you click back into the Neovim window.

So the part of the explorer that is meant to answer "what has changed?" is exactly the part that is out of date while something is changing.

## Why now
The agent-works-outside, you-watch-Neovim way of working is the main way this editor is used. Stale markers make the tree untrustworthy in that setup. The tree already updates live, so only the git side is missing.

---

# Target Behavior

Neovim stays in the background the whole time. Only the explorer is open.

```
STATE 1 — nothing changed yet:

  ▾ myproject
    ▸ lua
      a.txt
      b.txt

─────────────────────────────────────────
STATE 2 — in another terminal: echo >> a.txt ; touch c.txt
          (about a second later, no focus change)

  ▾ myproject
    ▸ lua
      a.txt        M
      b.txt
      c.txt        U

─────────────────────────────────────────
STATE 3 — in another terminal: git add a.txt c.txt
          (staged files get their staged look)

  ▾ myproject
    ▸ lua
      a.txt        M  (staged)
      b.txt
      c.txt        A  (staged)

─────────────────────────────────────────
STATE 4 — in another terminal: git commit -m "wip"
          (committed files go back to normal)

  ▾ myproject
    ▸ lua
      a.txt
      b.txt
      c.txt
```

The markers are exactly the ones the explorer already shows today. Nothing new appears on screen: they are simply right at all times.

---

# Scenarios

## 1 — A file is edited by something else

```
Step 1: Explorer open, Neovim in the background, working tree clean.
Step 2: Another terminal (or an agent) edits a.txt.
  Within about a second a.txt shows its modified marker, and every
  folder above it shows the same cue. No click, no focus.
```

## 2 — Files are created and deleted

```
Step 1: Another terminal creates c.txt and deletes b.txt (tracked).
  Within about a second c.txt shows as new and b.txt shows as deleted
  (or disappears from the tree, as the explorer already does).
```

## 3 — Staging

```
Step 1: Another terminal runs: git add a.txt
  Within about a second a.txt changes to its staged look.

Step 2: Another terminal runs: git restore --staged a.txt
  a.txt goes back to its unstaged look.
```

## 4 — Committing

```
Step 1: Another terminal runs: git commit
  Within about a second every committed file loses its marker, and the
  folders above them go back to normal.
```

## 5 — Switching branches

```
Step 1: Another terminal runs: git checkout -b feature   (or switches to
        another existing branch)
  The markers match the new branch within about a second. Files that
  differ between the branches change their marker, files that are the
  same stay as they are.
```

## 6 — A burst of changes

```
Step 1: An agent rewrites forty files in a few seconds.
  The markers settle once, shortly after the burst. The tree does not
  flicker and Neovim stays responsive. It does not redo the work forty
  times.
```

## 7 — Nothing changes

```
Step 1: Explorer open, Neovim in the background, nobody touches the
        project.
  Nothing happens. No repeated checks, no flicker, no work in the log.
```

## 8 — Files are open in editor windows too

```
Step 1: Explorer and two files open. Another terminal edits one of them.
  The open file reloads as it already does, and the explorer's markers
  update with it. The explorer shows the same state as the file it
  sits next to.
```

## 9 — Not a git project

```
Step 1: Explorer open on a folder that is not inside a git repository.
  Nothing changes: no markers, no errors, no extra work.
```

## 10 — Closing the explorer

```
Step 1: User closes the explorer.
  The explorer stops watching the project. Reopening it shows the
  correct markers right away and starts watching again.
```

---

# Behavior Rules

- The markers update by themselves, within about a second of the change, whether or not Neovim has focus and whether or not any file is open.
- A burst of changes (many files, or a commit that touches many files) leads to one update after the burst, not one per change.
- The explorer's own look-ups never cause more updates. After one change there is exactly one update, then silence.
- If nothing changed, nothing runs.
- Opening the explorer, saving a file in Neovim and focusing the window keep working as before; they are now just not the only ways to get fresh markers.
- Not a git project, or git unavailable: the explorer behaves as today, with no error messages.
- If the explorer cannot watch the project (for example the system refuses), the markers still update when you focus Neovim or save, as today. The failure is noted in the log, not shown as a message.
- Only the explorer's markers are in scope. Other git features (change signs in the file margin, line blame) are unchanged.

---

# Success Criteria

- [ ] With only the explorer open and Neovim in the background, editing a file in another terminal updates its marker within about a second
- [ ] Creating and deleting files updates the markers within about a second
- [ ] `git add` and `git restore --staged` update the staged look within about a second
- [ ] `git commit` clears the markers of the committed files within about a second
- [ ] `git checkout` to another branch updates the markers within about a second
- [ ] A burst of many changes causes one update after it, with no flicker
- [ ] With no changes, no update runs at all, and one change never causes a second update by itself
- [ ] Closing the explorer stops all of this; reopening starts it again
- [ ] A folder that is not a git project behaves exactly as today
- [ ] Focus, save and open still refresh the markers as before

---

# Out of Scope

- The change signs in the file margin and the line blame: they still catch up on focus. Moving them to the same live updates is a separate piece of work.
- Watching other repositories, git submodules or worktrees different from the open project.
- New markers, colors or settings: this changes when markers update, not how they look.
- Showing a "refreshing" indicator.
