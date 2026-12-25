---
name: indent-nvim-013
description: Neovim 0.13 upgrade of the indent lib - correct guides in split windows and tab-indented code, redraw only what changed, dead code removed
generated: 2026-12-25
---

# Summary

The indent guides and the current-scope line stay as they are, with two fixes: the guides are drawn correctly in the second window of a split, and the scope line sits at the right column in tab-indented code whose tab width differs from its indent width. Under the hood, only the lines the screen redraws are drawn.

---

# Problem

Nothing crashes: 57 of 57 tests pass and no deprecated feature is used. The visible problems are small and specific:

- With the same file open in two windows, scrolled sideways differently, the guides of one window are placed using the other window's scroll position. The scope underline also decides from the other window's folds.
- In a file indented with tab characters where a tab is wider than one indent step (tab width 8, indent step 4), the scope line is drawn in the middle of the first indent instead of at the code's column.
- Every redraw draws the guides of all visible lines (about 60), even when only one line changed, for example while typing.
- A few leftovers in the code: unused functions and checks that can never be true.

## Why now

0.13 is the minimum version for the other upgraded libs. The decoration hook that draws one redrawn range at a time is the documented one, and the review of the lib found the two display bugs.

---

# Changes

Order is the order they ship, one phase each. Covers proposals P1 to P5 of the review. P6 (replace the private redraw call) is dropped: 0.13 has no public replacement, so it stays.

## Change 1 - Remove dead code (P3)

**Today**: four leftovers exist: an unused cache reset, a fallback for scopes saved by an old version (they only live for one session), a minimum-size check that can never fail, and a debug print command.

**After**: they are gone. Behavior unchanged.

## Change 2 - Tab width follows the editor's tab setting (P2)

**Today**: in tab-indented code where the tab width (8) is larger than the indent step (4), the scope line is drawn at the wrong column: half way into the first tab.

```
STATE - before (tab width 8, indent step 4, code indented with tabs):
  function f()
  ····▏if x then        <- scope line drawn at column 4
  →       print(1)      <- but the code starts at column 8
  →       print(2)
  →   end
  end

STATE - after:
  function f()
  →   if x then
  →   ▏   print(1)      <- scope line at column 8, under the opener
```

**After**: the scope line sits at the opener's column whatever the tab width and indent step are. When both are equal (the default of this config), nothing changes.

### Scenarios

#### 1 - Tab-indented file with a wider tab

```
Step 1: Open a Go-style file with tab indents, tab width 8 and indent step 4.
Step 2: Put the cursor inside an "if" block.
  The scope line is drawn at the column of the "if", not half way into the tab.
Step 3: Set tab width equal to the indent step.
  The scope line stays where it was; nothing moves.
```

## Change 3 - Each window draws with its own view (P1)

**Today**: with one file in two windows, the guides in a window use the scroll position of the current window, and the underline checks the current window's closed folds.

```
STATE - before (left window scrolled sideways by 11, right window current):
  left window:  guides at the right window's columns  -> misplaced
  right window: correct

STATE - after:
  left window:  guides at its own columns
  right window: correct
```

**After**: every window uses its own horizontal scroll and its own folds.

### Scenarios

#### 2 - Same file in two windows

```
Step 1: Open a long-lined indented file; split vertically.
Step 2: Scroll the left window sideways by 10 columns.
  The left window's guides move with its text.
Step 3: Click into the right window.
  The left window's guides do not change.
Step 4: Close a fold above the cursor in the left window only.
  The left window's scope underline respects its fold; the right window's does not change.
```

## Change 4 - Draw only the lines that are redrawn (P4)

**Today**: every redraw of a window draws the guides and the scope line for all visible lines.

**After**: the screen asks for the redrawn lines and only those are drawn: one line while typing, the scope's lines when the cursor enters or leaves a block. What appears on screen is identical.

### Scenarios

#### 3 - Typing and moving

```
Step 1: In insert mode, type on a line inside a block.
  Only that line is redrawn; the guides of the other lines stay.
Step 2: Move the cursor out of the block and into another one.
  The old scope line disappears and the new one appears; the guides do not flicker.
Step 3: Resize the window or scroll a page.
  All newly visible lines get their guides.
```

## Change 5 - Cheaper work per drawn line (P5)

**Today**: each drawn line asks the editor several times for its indent, and the scope pass asks again.

**After**: the indent of a line is read once from the text already at hand and shared. Behavior unchanged. This change is kept only if the measurement is not worse than before; otherwise it is dropped from the PR.

## Change 6 - Docs and tracker

The lib's row in the upgrade tracker is set to done, with the dropped item (the private redraw call) and the rejected ideas with reasons. Not visible in the editor.

---

# Behavior Rules

- Neovim 0.13 is the minimum version.
- Guides and scope line look as before, apart from the two fixes (second window, wider tabs).
- The private redraw call stays: 0.13 offers no replacement.
- A tab counts as the editor's tab width. A buffer with variable tab stops keeps the current approximation.
- Big files, excluded filetypes and special buffers still get no guides.

---

# Success Criteria

- [ ] The 57 lib tests pass, plus new ones: tab-indented scope, two windows scrolled and folded differently, redrawn lines only.
- [ ] Two windows on one file: each window's guides follow its own scroll and folds.
- [ ] Tab-indented code with a wider tab: the scope line is at the opener's column.
- [ ] Typing in a block redraws one line's guides; moving between blocks moves the scope line without flicker.
- [ ] Everything else looks the same as before (guides, scope line, underline, big files).
- [ ] No bench regression: the indent finding bench stays around 1.6 to 2.2 us (indent) and 4.2 to 4.7 us (treesitter); the redraw cost with the lib, measured with a screen, is not above the +40 to +107 us baseline (typing a character is expected to be lower).

---

# Out of Scope

- Replacing the private redraw call: no public replacement in 0.13. Redrawing through real marks instead was considered and dropped (more work per move, drawing split in two places).
- Drawing guides with the editor's built-in whitespace display: it draws nothing on empty lines and cannot carry the scope line.
- Variable tab stops.
- Changing colors, symbols or which filetypes are excluded.
