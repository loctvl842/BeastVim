---
name: explorer-window-pin
description: The file explorer stays open when you run :only, and keeps its width when files open or split
generated: 2026-12-21
---

# Summary
`:only` ("close every other window") no longer closes the file explorer. The explorer stays on screen, at its usual width, next to the one window you kept.

---

# Problem

You are editing a file with the explorer open on the left and a few splits on the right. You run `:only` to get rid of the splits and focus on one file. Vim closes everything else, **including the explorer**. To get it back you have to reopen it and wait for it to find your place again.

The explorer is a sidebar, not a real editing window. You never mean "close my sidebar" when you ask to close the other windows.

## Why now
Neovim 0.13 can mark a window so it survives `:only`. This removes a small but constant annoyance with no downside, and it is the last piece of window handling left in the 0.13 explorer upgrade.

---

# Target Behavior

```
STATE 1 — before :only (explorer + 3 editing windows):

┌──────────────┬────────────────────┬────────────────────┐
│ ▾ myproject  │ main.lua           │ util.lua           │
│   ▸ lua      │ local M = {}       │ local U = {}       │
│   ▸ test     │ ...                │ ...                │
│   main.lua   ├────────────────────┤                    │
│   util.lua   │ README.md          │                    │
│              │ # myproject        │                    │
└──────────────┴────────────────────┴────────────────────┘
  explorer         (cursor here)

─────────────────────────────────────────
STATE 2 — after :only in main.lua (explorer is kept):

┌──────────────┬─────────────────────────────────────────┐
│ ▾ myproject  │ main.lua                                │
│   ▸ lua      │ local M = {}                            │
│   ▸ test     │ ...                                     │
│   main.lua   │                                         │
│   util.lua   │                                         │
│              │                                         │
└──────────────┴─────────────────────────────────────────┘
  same width as before          cursor still here

─────────────────────────────────────────
STATE 3 — today, after :only (the problem):

┌───────────────────────────────────────────────────────┐
│ main.lua                                              │
│ local M = {}                                          │
│ ...                                                   │
└───────────────────────────────────────────────────────┘
  explorer is gone
```

An explorer on the right side of the screen behaves the same way.

---

# Scenarios

## 1 — `:only` from an editing window

```
Step 1: Explorer open on the left, two or more editing windows on the right.
  Cursor is in one of the editing windows.

Step 2: User runs :only
  Every other editing window closes.
  The explorer stays, same width, same expanded folders, same cursor row.
  The cursor stays in the editing window.
```

## 2 — `:only` with the explorer open on the right

```
Step 1: Explorer on the right, editing windows on the left.
Step 2: User runs :only in an editing window
  The explorer stays on the right at its usual width.
```

## 3 — Closing the explorer on purpose still works

```
Step 1: Explorer is open.
Step 2: User toggles the explorer with its usual key (or closes it from
        inside it with :q)
  The explorer closes, as before.
```

## 4 — Closing the last editing window

```
Step 1: Explorer open, one editing window, the file has no unsaved changes.
Step 2: User runs :q in the editing window
  Neovim quits, exactly as today. The explorer does not keep Neovim alive.

Edge: the file has unsaved changes
  Same as today: the unsaved buffer is shown again in a normal window
  instead of being lost. Nothing about this changes.
```

## 5 — The explorer keeps its width

```
Step 1: Explorer is 30 columns wide.
Step 2: User opens a file from the explorer, opens it in a vertical split,
        or opens it in a horizontal split
  Explorer is still 30 columns wide after each action.
```

## 6 — A new window made from the explorer is not protected

```
Step 1: User splits an editing window (:split, :vsplit).
  The new window is an ordinary window. It is not pinned: a later :only
  closes it like any other editing window. Only the explorer is protected.
```

## 7 — Restoring a session

```
Step 1: User quits Neovim with the explorer open, then restores the session.
  Session restore behaves as today. The explorer is not duplicated, and
  after restore :only still keeps it.
```

## 8 — Splitting the explorer is refused

```
Step 1: Cursor is in the explorer.
Step 2: User runs :vsplit, :split, or presses <C-w>v / <C-w>s
  Nothing visible happens: there is still exactly one explorer, and the
  cursor stays in it. The explorer never appears twice.
```

---

# Behavior Rules

- `:only` and `:fclose` do not close the explorer. Commands that name the explorer itself (toggle, close key, `:q` while the cursor is in it) still close it.
- The explorer cannot be split: there is never more than one explorer window.
- Only the explorer window is protected. No other window changes behavior.
- When the explorer is the only window left, Neovim still quits (or reveals an unsaved buffer) exactly as today.
- Explorer width is unchanged by opening, splitting or `:only`, on either side of the screen.
- Nothing visible changes except that `:only` now leaves the explorer open.

---

# Success Criteria

- [ ] `:only` from an editing window keeps the explorer open, same width and state
- [ ] Works the same with the explorer on the left and on the right
- [ ] Closing the explorer with its own key or `:q` inside it still works
- [ ] Closing the last editing window still quits Neovim, or shows an unsaved buffer, as before
- [ ] Opening a file, vertical split and horizontal split from the explorer leave its width unchanged
- [ ] A window split from an editing window is not protected from `:only`
- [ ] `:vsplit`, `:split`, `<C-w>v` and `<C-w>s` inside the explorer never leave two explorers
- [ ] Session save and restore are unchanged

---

# Out of Scope

- Protecting other sidebars or floating windows (only the explorer is covered).
- Changing the quit-when-explorer-is-last behavior (unchanged on purpose).
- New keys or commands: this is a change to how existing commands treat the explorer.
- Resizing the explorer by dragging or a new width setting (width behavior stays as is).
