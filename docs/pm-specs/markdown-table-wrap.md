---
name: markdown-table-wrap
description: Draw tables that are wider than the window, with text wrapping inside each cell
generated: 2027-01-01
---

# Summary

A markdown table that does not fit the window is drawn anyway: its columns are sized to the window and long text wraps inside its cell. Today such a table is left as raw source.

---

# Problem

A table with long text in one column shows as a wall of pipes, dashes and backticks:

```
| Lib | Status | Scopes | Notes |
|---|---|---|---|
| async | done | async-nvim-013 (#42) | The lib is removed: the finder, its only
user, scores on `vim.async` and takes source items in the callback (no loader t
ask). It was stepped from a `uv_check` handle, which does not keep the loop awa
| autopairs | todo | |  |
```

You cannot tell which text belongs to which column. The only way to get borders is to turn wrapping off and scroll sideways, which also stops paragraphs from wrapping.

## Why now

Project trackers, comparison tables and specs almost always have a long "notes" column, so the files where a table helps most are the ones where it is not drawn.

---

# Target Behavior

## STATE 1 - Reading (normal mode)

```
  1 ## Tracker
  2
    ┌───────────┬────────┬────────────────┬──────────────────────────────┐
  3 │ Lib       │ Status │ Scopes         │ Notes                        │
  4 ├───────────┼────────┼────────────────┼──────────────────────────────┤
  5 │ async     │ done   │ async-nvim-013 │ The lib is removed: the      │
    │           │        │ (#42)          │ finder, its only user,       │
    │           │        │                │ scores on vim.async and      │
    │           │        │                │ takes source items in the    │
    │           │        │                │ callback.                    │
    ├───────────┼────────┼────────────────┼──────────────────────────────┤
  6 │ autopairs │ todo   │                │                              │
    ├───────────┼────────┼────────────────┼──────────────────────────────┤
  7 │ bigfile   │ done   │ bigfile-nvim-  │ Deferred: re-measure the     │
    │           │        │ 013 (#33)      │ size limits under 0.13.      │
    └───────────┴────────┴────────────────┴──────────────────────────────┘
```

- The table is as wide as the window at most.
- Each source row has one line number, on its first screen row.
- Text inside a cell looks as it does elsewhere: bold, code, links, strikethrough.
- A line is drawn between all rows, as for tables that fit.

## STATE 2 - The cursor on a wrapped row

```
  4 ├───────────┼────────┼────────────────┼──────────────────────────────┤
  5 █ async     │ done   │ async-nvim-013 │ The lib is removed: the      │
    │           │        │ (#42)          │ finder, its only user,       │
    ├───────────┼────────┼────────────────┼──────────────────────────────┤
  6 │ autopairs │ todo   │                │                              │
```

The cursor sits at the left edge of the row and its line number is the current one. Moving left and right does not move anything you can see.

## STATE 3 - Typing or selecting

The whole file shows its raw text, as today. Your cursor is at the exact character it was on.

```
  5 | async | done | async-nvim-013 (#42) | The lib is removed: the finder, its
    only user, scores on `vim.async` and takes source items in the callback. |
```

---

## STATE 4 - Wrapping turned off (`:set nowrap`)

The table keeps its full width, wider than the window. Moving the cursor sideways scrolls the view, and the text and borders move together, so every cell can be read with a visible cursor.

```
before moving:
    │ Lib   │ Status │ Scopes               │ Notes
 20 │ async │ done   │ async-nvim-013 (#42) │ The lib is removed: the fin

after moving right:
      │ Notes
 20   │ The lib is removed: the finder, its only user, scores on vim.asy
```

Nothing in a table row is hidden in this mode, or the row would slide out from under its borders: where a mark such as a backtick or a link bracket would disappear, a blank shows in its place.

---

# How columns are sized

- A table that already fits is drawn exactly as today.
- Otherwise short columns keep their full width, and the wide ones share the room that is left. A column with more text gets more, by the square root of its longest cell, so one very long column does not squeeze the others away.
- Text breaks between words. A word longer than its column (a path, an address) breaks inside the word.
- Alignment (left, center, right) applies to every wrapped line of a cell.
- If the window is so narrow that some column would get fewer than 5 characters, the table stays as raw source.

```
Too narrow to draw (many columns, small split):

| a | b | c | d | e | f | g | h |
```

---

# Scenarios

## 1 - Read a file with a wide table

```
Step 1: open a file whose table is wider than the window
  The table is drawn with borders, its long cells wrapped (STATE 1).

Step 2: press j and k
  The cursor moves one table row at a time, however tall the row is.
```

## 2 - Edit a cell

```
Step 1: put the cursor on a row and press i
  The whole file turns raw; the row is a normal line again.

Step 2: type, then press Esc
  The table is drawn again with the new text, re-wrapped.
```

## 3 - Find text inside a table

```
Step 1: type /finder and press Enter
  The cursor goes to the row that contains "finder".
  The match is not highlighted inside the drawn table.

Step 2: press i
  The row is raw and the cursor is on the match.
```

## 4 - Resize the window

```
Step 1: make the window narrower
  The columns shrink and the cells wrap onto more lines.

Step 2: keep narrowing until a column would have fewer than 5 characters
  That table turns into raw source. Widen again and it is drawn again.
```

## 5 - Wrapping turned off

```
Step 1: run :set nowrap
  Tables are drawn at their full width, wider than the window.

Step 2: move the cursor right with l, w, $ or a search
  The view follows. Text and borders scroll together.

Step 3: run :set wrap
  The table fits the window again, with wrapped cells.
```

---

# Behavior Rules

- Only tables that do not fit are affected. Tables that fit look and behave as today.
- The file is never changed.
- Yanking and deleting a row act on the source line, as anywhere else.
- Split windows of one file share one layout, sized for the narrowest wrapping window, as today.
- Tables inside quotes and lists wrap too, and keep the quote bar or indent on every line.
- The same applies in the pull request and issue preview.

---

# Success Criteria

- [ ] Every table in `nvim-0.13/TRACKER.md` is drawn with borders, no wider than the window
- [ ] No cell text is cut off or missing
- [ ] With wrapping off, moving the cursor sideways reads every cell, borders aligned
- [ ] `j` and `k` move one source row at a time; no row is skipped
- [ ] Scrolling with the mouse wheel or `Ctrl-E` passes through a tall row line by line
- [ ] After `i` then `Esc` the cursor is on the same row and the screen does not jump
- [ ] Opening and editing the tracker file feels instant

---

# Out of Scope

- A visible cursor inside a wrapped cell. It needs the cursor row to be shown differently; revisit if reading without it is annoying.
- Highlighting search matches inside a wrapped table. Same reason.
- Opening a cell in a popup to read or edit it.
- A setting to choose column widths.
