---
name: markdown-table-wrap
description: Draw a too-wide table sized to the window, wrapping cell text, by concealing each source row and drawing it as virtual text
generated: 2027-01-01
---

> PM Spec: [docs/pm-specs/markdown-table-wrap.md](../pm-specs/markdown-table-wrap.md)

# Summary

When a window wraps and a table is wider than it, `beast.libs.markdown` sizes the columns to the window, wraps each cell's text, conceals the source rows and draws the wrapped rows as virtual text. Tables that fit, and `:set nowrap`, keep today's drawing.

---

# Context

## Problem
`build/table.lua` draws a table by padding its real text in place, so a row can only be one line long. A table wider than `ctx.width` is handed to `ctx:show_as_written` and left raw.

### Solution
A second drawing path for too-wide tables. Each source row stays one buffer line and one cursor stop: its whole text is concealed, the first screen row is overlaid on it and the others are virtual lines below it. Cell text is rebuilt from the same marks and highlight captures that draw it in place, then wrapped by a pure layout module.

---

# Research

### Repo Search
- Searched for: `show_as_written`, `width_of`, `virt_lines`, `wrap_text`, `get_captures`, `virt_text_pos = "eol"`.
- Found: `build/context.lua` already measures a cell as drawn (`width_of`) and can drop a row's inline marks (`show_as_written`). `treesitter/context/render.lua` replays highlight captures onto another surface. `confirm/ui.lua` has a plain-text `wrap_text` with no highlights and no long-word breaking.
- Reuse: `width_of` for natural column widths; the mark dropping of `show_as_written` (extended to hand the dropped marks back). Nothing wraps styled chunks: build it.

### Built-in / Existing Lib Check
- Checked: `conceal` extmarks, `conceal_lines`, overlay and `virt_lines` extmarks, highlight queries.
- Prototyped on Neovim 0.13.0:
  - A fully concealed line takes one screen row; with overlay plus virtual lines it reads as one tall row, and `j`/`k` move one source row.
  - `conceal_lines` hides the line the cursor is on, so it was rejected.
  - Neovim does not scroll to virtual lines below the cursor's line: on a row near the bottom, or the last row of a file, only its first screen row shows until you scroll. **Phase 3 handles this.**
  - End-of-line text from other features (git blame, inline diagnostics) is covered by the overlay on wrapped rows. Signs still show.
- Decision: **Use** extmarks, **Build** layout.

---

# Decisions to confirm

| # | Decision | Why | Alternative |
|---|---|---|---|
| D1 | Wide columns share the room by the **square root** of their longest cell, each at least 5 | Straight proportion (the PM spec's wording) gives `TRACKER.md` Scopes 6 columns and Notes 70 in a 110 column window; the square root gives about 17 and 59 | Straight proportion |
| D2 | Moving the cursor onto a tall row scrolls until the whole row shows (or the row's top is at the top of the window) | Otherwise the last row of a table looks cut off | Leave it; scroll by hand |
| D3 | Git blame and inline diagnostics are not shown on wrapped rows | They are drawn where the concealed line ends, under the table | Append them under the row: needs reading other features' marks |
| D4 | A `nowrap` window showing the same file as a wrapping one shows the wrapped layout | Marks belong to the file, not the window; today that table is raw in both | Keep raw when any window is `nowrap` |

---

# Architecture Changes
- New: `lua/beast/libs/markdown/build/layout.lua` - pure functions: column widths, wrapping of styled chunks.
- New: `lua/beast/libs/markdown/build/cells.lua` - a cell's drawn text as `{ text, groups }` chunks.
- New: `lua/beast/libs/markdown/scroll.lua` - keeps a tall row in view (D2).
- Modified: `build/table.lua` - the wrapped drawing path.
- Modified: `build/context.lua` - taking a row's text marks returns them; records which rows are tall.
- Modified: `build/init.lua`, `init.lua` - pass tall rows to state; `CursorMoved` calls `scroll.lua`.
- New specs: `test/libs/markdown/layout_spec.lua`, `table_wrap_spec.lua`. Modified: `table_spec.lua` (a wide table is no longer raw).
- Modified: `scripts/bench-markdown.lua`, `docs/CODEMAP/libraries.md`.

## Implementation Phases

## Phase 1: Layout - sizes and wrapping, no drawing
1. **Column widths** (File: `build/layout.lua`)
   - Action: from natural widths and the room left for text, keep columns that fit their fair share, split the rest by D1 with a floor of 5; return nil when that is impossible.
   - Depends on: None. Risk: Low
2. **Wrap chunks** (File: `build/layout.lua`)
   - Action: break a list of chunks into lines of a display width: between words, inside a word only when it is longer than the width; handle wide characters and tabs; keep each piece's groups.
   - Depends on: None. Risk: Medium
3. **Specs** (File: `test/libs/markdown/layout_spec.lua`)

## Phase 2: Draw wrapped tables
1. **Cell chunks** (File: `build/cells.lua`)
   - Action: for a cell's byte range, apply the lib's conceal, inline text and highlight marks, and the `markdown_inline` highlight query captures (bold, italic, code, links), into chunks with stacked groups.
   - Why: drawn cells must look like text elsewhere. The query runs directly, so it does not depend on the highlighter being active.
   - Depends on: None. Risk: Medium
2. **Wrapped path** (File: `build/table.lua`, `build/context.lua`)
   - Action: when `total > ctx.width` and layout succeeds: drop the rows' text marks and quote bar marks; conceal each source line from column 0; overlay the first screen row (with the quote or list prefix); add the other screen rows, separators and borders as virtual lines, alignment applied per line. The delimiter row becomes the header separator. Otherwise `show_as_written` as today.
   - Depends on: Phase 1, step 1. Risk: Medium
3. **Specs** (Files: `table_wrap_spec.lua`, `table_spec.lua`)
   - Screen specs: wrapped drawing, alignment, styling, quote and list tables, too narrow stays raw, resize, `nowrap`, `i`/`Esc` keeps the row and screen position, `j`/`k` one row each, line 1 and last line, preview buffer.

## Phase 3: Keep a tall row in view
1. **Scroll on cursor move** (Files: `scroll.lua`, `init.lua`)
   - Action: when the cursor lands on another tall row that is not fully visible, scroll up just enough to show it, never past the row's first screen row. Do nothing when the view itself scrolled (`Ctrl-E`, wheel), so it never fights scrolling.
   - Depends on: Phase 2. Risk: Medium
2. **Specs** (File: `table_wrap_spec.lua`): `j` onto a row at the bottom, `G` on a table ending the file, `Ctrl-E` is not undone, a row taller than the window.

## Phase 4: Speed and docs
1. **Bench** (File: `scripts/bench-markdown.lua`): add a case shaped like `nvim-0.13/TRACKER.md` (30 rows, cells up to 3000 characters) within the 30 ms budget.
2. **Docs** (Files: `docs/CODEMAP/libraries.md`, the PM spec if D1 is accepted)

# Known limits

- A `nowrap` window showing the same file as a wrapping one (D4) shows the wrapped layout, and loses the lines under each row when scrolled sideways.
- With `scrolloff` above 0, a row taller than the window may not start at the top of it.
- A row that becomes tall under a cursor that does not change line (after `dd`) is not scrolled into view.

# Testing Strategy
- Headless tests: the specs above, each failing before its change.
- Bench: `nvim --clean --headless -l scripts/bench-markdown.lua`.
- Manual: PM scenarios 1 to 5 in a real terminal on `nvim-0.13/TRACKER.md`, dark and light.
- Before pushing: `stylua --check .`, lua-language-server, `make test-parallel`.

# Success Criteria
- [x] Every table in `nvim-0.13/TRACKER.md` is drawn with borders, no wider than the window
- [x] No cell text is cut off or missing
- [x] With wrapping off, moving the cursor sideways reads every cell, borders aligned
- [x] `j` and `k` move one source row at a time; no row is skipped
- [x] Scrolling with the mouse wheel or `Ctrl-E` passes through a tall row line by line
- [x] After `i` then `Esc` the cursor is on the same row and the screen does not jump
- [x] Opening and editing the tracker file feels instant
- [x] Bench within 30 ms on the wide-table case

## Completed

2027-01-01. All four phases, plus fixes found while testing and in review.

- `5f46557` feat(markdown): size table columns to a width and wrap cell text
- `86f9b6a` feat(markdown): wrap the cells of a table wider than the window
- `078691c` fix(scroll): do not animate a step to the next line
- `b7f71b9` feat(markdown): scroll a tall table row into view when the cursor lands on it
- `0f88d17` fix(markdown): keep table rows under their borders when scrolling sideways
- `4ab48c4` perf(markdown): split and walk cell text only where needed
- `7af9b4f` test(markdown): bench a wide table that has to wrap
- `30c350d` test(explorer): count only the child's own sleep processes
- `3ab9673` fix(markdown): leave the view alone while a scroll is animated
- `ac7141f` fix(markdown): keep unevenly indented table rows inside their borders

Added beyond the plan: single-line cursor steps are no longer smooth scrolled; table rows hide nothing when no window wraps; the watcher of the tall-row scroll stands down while a smooth scroll runs; wrapping only splits text where it must (the wide-table case went from 46 ms to 23 ms).

Verification: markdown and scroll specs pass; lua-language-server and stylua clean; bench 16 ms (1,500 lines) and 23 ms (wide table), budget 30 ms. In the parallel run, `explorer/live_git_spec` fails at times and passes alone; this branch does not touch it.
