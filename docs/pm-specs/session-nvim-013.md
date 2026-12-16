---
name: session-nvim-013
description: Make the session lib coexist with Neovim 0.13's :restart and stop a quick quit from overwriting a richer saved session
generated: 2026-12-15
---

# Summary

Neovim 0.13's `:restart` now brings back your tabs, splits and buffers by itself. The session lib is still needed (it survives a full quit and relaunch, per project and branch), but it must cooperate with `:restart`, and it must stop a short visit to a project from wiping out a richer saved layout.

---

# Problem

Two things go wrong today.

1. **`:restart` loses the file explorer.** After `:restart`, tabs, splits and buffers come back, but the file explorer side panel does not, even if it was open. The user has to reopen it and re-expand folders by hand. Before 0.13 `:restart` restored nothing, so this was never noticeable.
2. **A quick quit destroys a good saved session.** Quitting always saves. If the user spent yesterday with 8 files in 3 splits, then opens one file today and quits, yesterday's layout is gone.

A third item is housekeeping: the original session spec says a session is identified by the literal directory the user launched from, but the feature actually uses the project root. The spec is stale, not the behavior.

## Why now

0.13 makes people use `:restart` (and the new `ZR` key) as a normal part of the day, for example after changing config. The missing explorer is now visible every time.

---

# Target Behavior

```
STATE 1 — Before :restart (explorer open, expanded):

┌──────────────────────┬──────────────────────────────┐
│ EXPLORER             │ a.txt                        │
│ ▾ PROJ               │   1  hello                   │
│   ▾ sub              │                              │
│     b.txt            │                              │
│ ┃ a.txt              │                              │
└──────────────────────┴──────────────────────────────┘

─────────────────────────────────────────
STATE 2 — After :restart (today):

┌─────────────────────────────────────────────────────┐
│ a.txt                                               │
│   1  hello                                          │
│                                                     │
└─────────────────────────────────────────────────────┘
  Explorer is gone.

─────────────────────────────────────────
STATE 3 — After :restart (target):

┌──────────────────────┬──────────────────────────────┐
│ EXPLORER             │ a.txt                        │
│ ▾ PROJ               │   1  hello                   │
│   ▾ sub              │                              │
│     b.txt            │                              │
│ ┃ a.txt              │                              │
└──────────────────────┴──────────────────────────────┘
  Same as before: same root, same expanded folders, same focus.
```

---

# Scenarios

## 1 — Restart with the explorer open

```
Step 1: User has the explorer open with "sub" expanded and runs :restart (or ZR).
  Neovim restarts.

Step 2: The editor returns.
  Tabs, splits and buffers are back (Neovim does this).
  The explorer is open again with "sub" expanded and focus where it was.
```

## 2 — Restart with the explorer closed

```
Step 1: User runs :restart with no explorer open.
Step 2: The editor returns with its layout and no explorer.
  Nothing extra appears.
```

## 3 — Quick visit does not overwrite a richer session

```
Step 1: Yesterday the user quit with 8 files in 3 splits (saved).
Step 2: Today the user runs `nvim notes.txt`, does not load the session,
  edits one file and quits.
Step 3: The next time they press <leader>s in that project,
  yesterday's 8-file layout is what comes back.
```

## 4 — Loaded session is saved normally

```
Step 1: User starts nvim, presses <leader>s to load the saved session.
Step 2: User closes some splits, opens one more file, and quits.
Step 3: The saved session now reflects this new layout (it replaces the old one).
```

## 5 — First ever visit to a project

```
Step 1: No saved session exists. User opens one file and quits.
Step 2: A session with that one file IS saved
  (there is nothing richer to protect).
```

## 6 — Restart after a quick visit

```
Step 1: User opens one file, never loads the session, runs :restart.
Step 2: Neovim restores that one file (its own restore).
  The saved session on disk is not overwritten by the one-file layout.
```

---

# Behavior Rules

- `:restart` never makes the user lose what the lib already restored on a normal start: explorer root, expanded folders, focus and the hidden/gitignored toggles.
- A quit saves unless BOTH are true: the user did not load a session in this run, AND the current layout is "trivial" (see decision below).
- Loading a session in this run counts as having a session: all later quits save normally.
- A restart that reopens the explorer shows no message and no flicker beyond what a restart already has.
- The project identity is the project root (as it is today), not the launch directory.
- The start screen no longer lists "press <leader>s to load last session": showing it needed the session lookup at startup. `<leader>s` itself still loads the last session when one exists.
- Startup never waits on a git process to find out whether a session exists (the branch is read from the repository files, which also works in linked worktrees; a detached HEAD uses the plain session).

## Decision for you

**D1 - What is "trivial"?**
- **(Recommended)** One tab, one window, at most one file. Simple to explain and predict.
- Fewer files than the saved session. More precise, but a quit can then silently skip saving when the user deliberately closed files.

**D2 - How does the explorer come back after :restart?**
- **(Recommended)** Reopen it from the saved explorer state after Neovim restores the layout.
- Skip the lib's save during a restart so Neovim's own session keeps the explorer window. Risky: Neovim would have to restore a special panel window, which it does not know how to rebuild.

---

# Success Criteria

- [ ] After `:restart` with the explorer open and a folder expanded, the explorer is open with that folder expanded and the same focus.
- [ ] After `:restart` with no explorer, none appears.
- [ ] Quitting after a one-file visit (no load) leaves the previous saved session intact.
- [ ] Quitting after loading a session saves the new layout.
- [ ] A first visit to a project still saves.
- [ ] The original session spec says the project root is the session identity.
- [ ] Startup in a git repo on a feature branch no longer spawns a git process.
- [ ] `<leader>s` still loads the last session; the start screen no longer lists it.

---

# Out of Scope

- Handling names that could collide (very unlikely).
- Deleting stale session files (housekeeping, can come later).
