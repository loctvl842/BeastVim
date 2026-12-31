---
name: window-zoom-resize
description: Fix zoom plus terminal resize leaving 'cmdheight' stuck, and keep the zoom through a resize
generated: 2026-12-31
---

> PM Spec: [docs/pm-specs/window-zoom-resize.md](../pm-specs/window-zoom-resize.md)

# Summary

Three small changes to `lua/beast/libs/window/`: the one place that applies sizes keeps 'cmdheight' as it found it; a zoom remembers only what it changed, and for which editor size; and a zoom is re-applied on `VimResized`. The layout part of the lib gets its first specs.

---

# Context

## Problem

Zoom saves the width and height of every window it touches, including unchanged axes, and restores those cell counts later (`init.lua:34-44`, `init.lua:66`, `init.lua:99`). After the editor grows, a full-height window is set too short and Neovim moves the spare rows into 'cmdheight'. `equalize` then subtracts that 'cmdheight' (`frame.lua:57`), so it stays stuck.

### Solution

Sizes are applied only through `layout.apply`, which restores 'cmdheight'. The snapshot holds the changed axes, the zoomed window and the editor size. One autocmd group, registered once, ends a zoom on entering another split and re-applies it on resize.

---

# Research

### Repo Search
- Searched for: `maximized`, `cmdheight`, `VimResized`, `animate.finish`, `beast.libs.window`, `nvim_win_set_`.
- Found: the only callers of the lib are the two keys in `lua/beast/init.lua:453-465` and `:Beast window`. Sizes are written in two places, `layout.apply` and `animate.lua` (its own loop). Tests: `test/libs/window/command_spec.lua` only. No bench.
- Reuse opportunity: yes. `layout.maximize_win`, `layout.equalize_wins`, `layout.merge` and `layout.apply` cover everything; `animate.lua` should call `layout.apply` instead of repeating it.

### Built-in / Existing Lib Check
- Checked: `nvim_win_resize`, `wincmd =`, `'winfixheight'`, `VimResized`.
- Found (probes on 0.13.0):
  - Setting a full-height window shorter raises 'cmdheight' with every resize API. Setting 'cmdheight' back gives the rows back.
  - Setting the height of a window in **another tab page** raises the **current** tab's 'cmdheight'. This is a second path to the same bug: an animation finishing after `TabLeave`.
  - `VimResized` fires headless when `'lines'` is set, so the specs can test a resize.
- Decision: **Reuse** the lib's layout functions; no new API.

---

# Architecture Changes

| File | Change |
|---|---|
| `lua/beast/libs/window/layout.lua` | `apply` keeps 'cmdheight' as it found it |
| `lua/beast/libs/window/animate.lua` | frames go through `layout.apply`; new `cancel()` |
| `lua/beast/libs/window/init.lua` | new snapshot shape, restore rule, one-time zoom autocmds, `refit()` |
| `lua/beast/libs/window/autocmds.lua` | `VimResized` cancels the animation and leaves a zoomed tab to `refit()` |
| `test/libs/window/zoom_spec.lua` | new |
| `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` | docs |

---

# Implementation Phases

## Phase 1: Never leave 'cmdheight' changed

1. **Specs that fail today** (File: `test/libs/window/zoom_spec.lua`)
   - Action: zoom, grow `'lines'`, unzoom, expect 'cmdheight' 0; the same leaving by moving to another split; 'cmdheight' 1 set by the user stays 1; applying sizes to a window of another tab leaves 'cmdheight' alone. Run with animation off and on.
   - Why: reproduce before fixing.
   - Risk: Low
2. **One place that applies sizes** (Files: `layout.lua`, `animate.lua`)
   - Action: `layout.apply` reads 'cmdheight' before and sets it back if it changed. `animate.lua` builds each frame as resize data and calls `layout.apply`.
   - Why: covers zoom, equalize, autowidth and every animation frame.
   - Depends on: step 1
   - Risk: Low

## Phase 2: Restore only what is still valid

1. **Specs** : no resize gives the exact previous sizes; after a resize, unzoom gives equal splits at full height; size changed and changed back gives the exact sizes; a float opened and closed keeps the zoom; a visit to another tab keeps it, and moving to another split still ends it.
2. **Snapshot and restore** (File: `init.lua`)
   - Action: per tab, store the zoomed window, `columns` and `lines`, and for each window only the axes the zoom changed. Restore them if the size matches, else equalize.
   - Risk: Medium
3. **Zoom autocmds** (File: `init.lua`)
   - Action: replace `install_guard` / `clear_guard` with one group registered once. `WinEnter` ends the current tab's zoom only when the entered split is not the zoomed one; a tab without a zoom is left alone. `WinClosed` as today.
   - Why: today the guard is dropped on any `WinEnter` elsewhere, including another tab, and a float return can end the zoom.
   - Risk: Medium

## Phase 3: Keep the zoom through a resize

1. **Specs**: after growing and after shrinking, the zoomed window is still the large one and fills the height; with autowidth off too; a resize during an animation ends at the new size.
2. **`refit()` and `cancel()`** (Files: `init.lua`, `animate.lua`)
   - Action: on `VimResized`, cancel the running animation (no final snap to old targets) and, if the current tab is zoomed, apply `maximize_win` to the zoomed window without animation. Keep the original snapshot. `finish()` keeps its behavior for `WinClosed` and `TabLeave`.
   - Risk: Medium
3. **Autowidth stays out of the way** (File: `autocmds.lua`)
   - Action: `VimResized` cancels the animation, and does nothing more when the tab is zoomed.
   - Risk: Low

## Phase 4: Docs

1. **Codemap** (File: `docs/CODEMAP/libraries.md`): zoom state and resize rules; remove `maximize_vertically` / `maximize_horizontally`, which do not exist. Edit the window section only.
2. **Tracker** (File: `nvim-0.13/TRACKER.md`): `window` row to `in progress`, scopes `window-zoom-resize (#PR)` and `window-nvim-013` (P2, P3).

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/window` and `test/command/command_spec.lua`, then `make test-parallel`. Each new spec is seen failing before its fix.
- Lint: `stylua --check`, `lua-language-server`.
- Bench: none for this lib; nothing on a typing or redraw path changes.
- Manual: PM scenarios 1 to 5 in a real tmux pane with `tmux resize-window`, with `NVIM_APPNAME=BeastVim-window-zoom-resize`.

---

# Success Criteria

- [x] Zoom, grow the pane, unzoom: 'cmdheight' is unchanged
- [x] The same when leaving the zoom by moving to another split
- [x] A zoomed split is still zoomed after the pane grows or shrinks
- [x] Without a resize, unzoom restores the previous sizes exactly
- [x] 'cmdheight' is the same before and after every window command
- [x] New specs cover these; the existing window and command specs pass; lint clean

## Completed

2026-12-31. All four phases, plus two fixes from the code review.

- `3ee6705` fix(window): keep 'cmdheight' when applying window sizes
- `3a02839` fix(window): restore zoomed sizes only while the editor size is unchanged
- `cb1fe7c` fix(window): keep the zoom through an editor resize
- `d470ab2` docs(window): describe zoom state and resize rules, update the 0.13 tracker
- `6454deb` fix(window): end on equal splits when resized during an animation
- `f6350ba` fix(window): keep the zoom when another tab closes a split
- `cf36317` test(window): give mid-animation resizes room on a busy machine

Beyond the plan: autowidth leaves a zoomed tab alone (it would shrink the zoomed split on return from another tab); a resize during an unzoom animation ends on equal splits; closing a split in another tab no longer ends this tab's zoom.

Verification: 26 window specs (30 stressed runs of the zoom specs, 0 failures), stylua and lua-language-server clean, PM scenarios in tmux with 'cmdheight' 0 in every case. Full `make test-parallel` on this machine fails one file-watching or trash spec per run under load, on `main` too.
