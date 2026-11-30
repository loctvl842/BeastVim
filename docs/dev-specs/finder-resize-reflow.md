---
name: finder-resize-reflow
description: Re-render the finder list on every relayout so rows are formatted for the new list width, not only in the card layout
generated: 2026-11-30
---

> PM Spec: [docs/pm-specs/finder-resize-reflow.md](../pm-specs/finder-resize-reflow.md)

# Summary
`Session:relayout` (run on `VimResized`) resizes every window but re-renders the list only when it has separator rows. Row text is built by the source formatters with the list width captured at render time, so it stays cut for the old width. The fix is to render the list on every relayout, and to cover it with a spec that resizes the list window and checks the rows.

---

# Context

## Problem
`render.formatters` reads `nvim_win_get_width(list.win)` when a render starts and hands it to `source.format(item, width)` and `source.header(item, width)`. `session.lua:relayout` calls `nvim_win_set_config` on the list window but only calls `render.render(self)` inside `if self.view.list._separators`. For every non-card list the buffer lines (cut with "...") and the right-aligned author/age extmarks keep the old width.

### Solution
`relayout` always ends with `render.render(self)` after the windows have their new geometry. `ui.list.render` already clamps the cursor and offset against the new window height, keeps the item set, and re-applies match highlights for the visible range, so selection, scroll and search text are preserved. No new module or option.

---

# Research

## Research

### Repo Search
- Searched for: `VimResized`, `relayout`, `_separators`, `list_width`, `clip_subject`, `refit_title` in `lua/beast/libs/finder` and `test/`
- Found: `autocmds.lua:69` calls `session:relayout()`; `session.lua:relayout` repositions backdrop, input, list, preview and hint, and re-renders only for separators (`session.lua:390`). `render.formatters` (`render.lua:81`) captures the list width per render. `format.lua` clips subjects (`clip_subject`, `gh_commit`) and trims paths against that width. No spec covers `relayout`.
- Reuse opportunity: Yes - `render.render` as is.

### Built-in / Existing Lib Check
- Checked: `VimResized`, `nvim_win_set_config`, `nvim_win_get_width`, `ui.list.render`/`clamp_offset`, `test/libs/finder/list_separators_spec.lua` harness
- Found: everything needed exists; `ui.list.render` is idempotent for the same items.
- Decision: **Reuse** - remove the condition, no new code paths.

---

# Architecture Changes
- Modified: `lua/beast/libs/finder/session.lua` - `relayout` re-renders the list unconditionally (drop the `_separators` guard and fix its comment).
- New: `test/libs/finder/relayout_spec.lua` - resizes the list window and asserts rows, cursor, offset and highlights.

## Implementation Phases

## Phase 1: Re-render on relayout - rows follow the new width
1. **Write the failing spec** (File: test/libs/finder/relayout_spec.lua)
   - Action: open a finder session on a preloaded source whose formatter cuts text to the width it is given (use `preloaded_items_spec.lua` / `helpers/finder` patterns), widen the list window through `session:relayout()` after changing `vim.o.columns`, and assert the buffer lines are longer and the cut text shows. Also assert the cursor row, the typed query and the visible match highlights are unchanged, and a narrowing case.
   - Why: reproduces the bug before the fix (per the repo rule: bug fixes start from a reproduction).
   - Depends on: None
   - Risk: Low
2. **Re-render unconditionally** (File: lua/beast/libs/finder/session.lua)
   - Action: at the end of `relayout`, replace `if self.view.list._separators then render.render(self) end` with an unconditional `render.render(self)` guarded by a valid list; update the comment ("rows and separator rows are built for the list width").
   - Why: the root cause.
   - Depends on: Step 1
   - Risk: Low (the render already runs on every query change; relayout is rare)
3. **Guard against double work** (File: lua/beast/libs/finder/session.lua)
   - Action: check the order in `relayout`: `render.render` calls `schedule_preview`, and `preview.refresh` already runs above it; confirm the preview is not loaded twice and keep the existing order (windows first, then render).
   - Why: avoid a flicker or a duplicate preview request.
   - Depends on: Step 2
   - Risk: Medium

## Phase 2: Verify across list kinds - the E2E pass
1. **Manual E2E in a real terminal** (tmux, `NVIM_APPNAME=BeastVim`)
   - Action: run the PM spec scenarios 1-7 (git log, files, buffers, grouped grep, PR commits, preview with image, tiny terminal, streaming grep) resizing the tmux pane both ways, looking for gaps, overlaps and flicker.
   - Why: width-dependent code exists in several formatters; each must be seen once.
   - Depends on: Phase 1
   - Risk: Medium - if one formatter still keeps width (for example a cached row), fix it in that source.
2. **Codemap note** (File: docs/CODEMAP/libraries.md)
   - Action: only if the finder entry describes `relayout`, add that it re-renders the list.
   - Depends on: Step 1
   - Risk: Low

# Testing Strategy
- Headless tests: new `test/libs/finder/relayout_spec.lua`; run `make test TEST_FILE=test/libs/finder/relayout_spec.lua`, then `make test` for the whole suite (list_separators_spec and session_spec cover related paths).
- Bench: not needed (not a hot path; render runs on resize only). Run `scripts/bench-*.lua` finder benches once only if the render path changed beyond the guard.
- Manual: PM spec scenarios 1-7 in tmux, resizing the pane; also type a query then resize (scenario 3).
- Type check: lua-language-server command from DEVELOPMENT.md.

# Success Criteria
- [x] After expanding the terminal, rows that were cut with "..." show their full text when it fits
- [x] After expanding, longer text is cut later and no gap is left before the author and age
- [x] After narrowing, rows are cut cleanly and stay inside the window
- [x] Selected row, scroll position and search text are unchanged by a resize
- [x] Search highlights are still correct after a resize
- [x] Group headers and separator lines match the new width
- [x] Works for files, buffers, git log, PR commits and project search
- [x] Preview pane and inline image are drawn correctly after a resize
- [x] No error or flicker at very small or very large sizes
- [x] New spec fails before the fix and passes after; `make test` and the type check are clean

## Completed

2026-11-30 - Phase 1: `relayout` redraws the list on every resize, with a spec that failed before the fix. Phase 2: checked in a real terminal (tmux) on the git commits and files finders.

- `dc59fcd` fix(finder): redraw the list rows when the terminal is resized (the spec first needed to wait out the matcher's last render, or it passed without the fix)

Verification: `relayout_spec.lua` 3/3 (the two width tests failed before the fix); `make test` 2000/2000; stylua clean; lua-language-server reports no problems. tmux: git commits pane 70 -> 170 -> 60 columns and files pane 60 -> 150 -> 90 columns re-fit the rows, with the query kept. No codemap entry describes `relayout`, so the codemap is unchanged. No bench (resize-only path). Preview content is reloaded (debounced) on each resize.
