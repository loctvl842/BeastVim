---
name: image-nvim-013
description: Fix image placement and redraws, adopt vim.ui.img for PNG, with the first image specs
generated: 2026-12-31
---

> PM Spec: [docs/pm-specs/image-nvim-013.md](../pm-specs/image-nvim-013.md)

# Summary

Five small phases in `lua/beast/libs/image`: correct the tmux offset, fit the image to the window's text area, draw once per change, send PNG through `vim.ui.img`, and report images tmux cannot pass. A docs phase closes the tracker row. Worktree `~/.config/BeastVim-nvim013-image`, branch `feat/nvim013-image` from `origin/main`, one PR.

---

# Context

## Problem
The lib computes the screen position from the active tmux pane and ignores a status bar at the top, sizes the box with the winbar row included, draws on every autocommand, encodes Kitty itself, and sends iTerm2 sequences tmux may silently drop. It has no tests.

### Solution
`init.lua` has one text-area function, one tmux query, one "what is on screen" record that skips unchanged draws, and two backends: `vim.ui.img` (PNG on Kitty-class terminals) and OSC 1337 (the rest). `protocol.lua` loses the Kitty encoder.

## Found after the PM approval (accepted)

Both reproduced with a real tmux 3.6b client attached on a pseudo terminal.

| Finding | Evidence | Where |
|---|---|---|
| Status bar at top: image one row too high. This is the user's tmux setup (`status-position top`) | Image drawn at terminal rows 1 and 2 with the status bar at the bottom **and** at the top | Phase 1 |
| tmux drops a passthrough sequence over `input-buffer-size` (1048576) | A 120 KB PNG arrived; a 1.47 MB PNG did not; it arrived after raising the limit to 20 MB | Phase 5 |

The second one is a likely cause of "buggy" previews, but I cannot show it started with the 0.13 upgrade. Your own fix for it, independent of this work: `set -s input-buffer-size 20000000` in `tmux.conf`.

---

# Research

### Repo Search
- Searched for: `beast.libs.image`, `TMUX`, `nvim_ui_send`, `display-message`, `debounce`, `getwininfo`, `textoff`, `test/libs/image`
- Found: callers are `lua/beast/init.lua:108`, `finder/ui/preview.lua`, `finder/session.lua:309` and `:399`; `lua/beast/util/debounce.lua` is already used by the viewer; specs use `test/helper.lua` (child Nvim); no image specs, no image bench
- Reuse opportunity: Yes - `Util.debounce` for the single draw queue, `test/helper.lua` for specs

### Built-in / Existing Lib Check
- Checked: `vim.ui.img`, `nvim_ui_send`, `getwininfo()`, `screenpos()`, `vim.system`
- Found: `vim.ui.img` covers PNG over Kitty only, with no tmux passthrough and no transport hook. In a bordered float `getwininfo().winrow/wincol` point at the border, `screenpos()` at the first text cell (probed)
- Decision: **Use** `vim.ui.img`, `nvim_ui_send`, `screenpos()` for the origin, `getwininfo()` for `height`, `width`, `textoff`. **Build** only the passthrough wrapper

---

# Architecture Changes
- Modified: `lua/beast/libs/image/init.lua` - geometry, tmux query, draw record, backends
- Modified: `lua/beast/libs/image/protocol.lua` - delete the Kitty encoder
- Modified: `lua/beast/libs/image/viewer.lua` - one draw queue, tab events
- Modified: `lua/beast/libs/finder/ui/preview.lua` - show the reason when an image cannot be drawn
- New: `test/libs/image/` - `helpers.lua`, `render_spec.lua`, `viewer_spec.lua`
- Modified: `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md`

## Implementation Phases

## Phase 1: Position in tmux (Change 1)
1. **Write through `nvim_ui_send`** (File: `image/init.lua`)
   - Action: `term_write` uses `vim.api.nvim_ui_send` instead of `chansend(v:stderr)`
   - Why: documented path (P5), and the point specs capture output at. Moved first so every later phase is testable
   - Depends on: None. Risk: Medium (large strings; check a 500 KB image end to end)
2. **One tmux query** (File: `image/init.lua`)
   - Action: `display-message -p -t $TMUX_PANE` for `pane_top`, `pane_left`, `status-position`, `status`, `input-buffer-size` through `vim.system():wait()`; row offset adds the status rows (`on` = 1, `2`-`5`) when position is `top`; delete the cache and its `VimResized` autocommand
   - Why: wrong pane and wrong row. The query costs 4 ms and draws become rare in phase 3, so a cache is not worth going stale
   - Depends on: 1. Risk: Low
3. **First specs** (File: `test/libs/image/`)
   - Action: helper that sets terminal and tmux env, stubs `nvim_ui_send` and the tmux query, decodes position and size; specs for pane offset, status top/bottom/off, no tmux
   - Depends on: 2. Risk: Low

## Phase 2: Fit inside the window (Change 2)
1. **One text-area function** (File: `image/init.lua`)
   - Action: returns row and col from `screenpos()`, `rows = height`, `cols = width - textoff` from `getwininfo()`; used by `render` and by the erase clipping (replaces `win_region`). Zero rows or columns: erase the old image, send nothing, return true
   - Why: winbar row counted in the height; erase keeps the full width after the gutter
   - Depends on: Phase 1. Risk: Low
2. **Specs** (File: `render_spec.lua`)
   - Action: winbar, `number`, vertical split, bordered float, height 0; tall image in a wide window, wide image, tall image in a tall narrow window; erase never exceeds the text area
   - Depends on: 1. Risk: Low

## Phase 3: Draw once (Change 3)
1. **Skip unchanged draws** (File: `image/init.lua`)
   - Action: keep path, mtime, rectangle and offset of what is on screen; `render` returns true without sending when equal. Forget it in `clear()` and on `VimResized`, `TabEnter`; new `invalidate()` for callers
   - Why: the same file is pushed again and again
   - Depends on: Phase 2. Risk: Medium (a stale record leaves a missing image)
2. **One draw queue** (File: `image/viewer.lua`)
   - Action: `BufWinEnter`, `WinEnter`, `WinScrolled`, `WinResized`, `VimResized`, `TabEnter` request a draw through the existing debouncer; `WinClosed` invalidates first; `TabLeave` clears
   - Why: three draws per open; `TabLeave` is needed because `BufWinLeave` does not fire on a tab switch
   - Depends on: 1. Risk: Medium
3. **Specs** (File: `viewer_spec.lua`)
   - Action: one send for `:edit`, one after switching back, none when nothing changed, a redraw after a float closes, clear and redraw across tabs
   - Depends on: 2. Risk: Low

## Phase 4: `vim.ui.img` for PNG (Change 4)
Gate: the manual check result for WezTerm, asked before this phase starts. No answer or a failure: Kitty and Ghostty only.

1. **Passthrough wrapper** (File: `image/init.lua`)
   - Action: run a function with `vim.api.nvim_ui_send` swapped for a tmux-wrapping version; restore it on error too
   - Why: `vim.ui.img` output is otherwise dropped by tmux
   - Depends on: Phase 3. Risk: Medium (monkeypatch)
2. **Backend** (File: `image/init.lua`)
   - Action: PNG on the chosen terminals: `set(bytes, rect)` for a new file (then `del` the previous one), `set(id, rect)` to move, `del(id)` in `clear()`. `VimLeavePre` deletes our image through the wrapper, registered before `vim.ui.img` is first loaded so it runs first
   - Depends on: 1. Risk: Medium
3. **Delete the Kitty encoder** (File: `image/protocol.lua`)
   - Action: remove `kitty_seq`, `kitty_delete_seq` and their constants
   - Depends on: 2. Risk: Low
4. **Specs** (File: `render_spec.lua`)
   - Action: one transmit then place-only on resize; every sequence wrapped under tmux; `nvim_ui_send` restored after an error; delete on exit; JPEG keeps its path
   - Depends on: 3. Risk: Low

## Phase 5: Large image in tmux (Change 5)
1. **Check before sending** (Files: `image/init.lua`, `image/viewer.lua`, `finder/ui/preview.lua`)
   - Action: on the OSC 1337 path inside tmux, when the wrapped sequence is larger than `input-buffer-size`, send nothing and return `false, reason`; both callers show the reason. No limit reported (older tmux): send as today
   - Why: today the preview is silently empty
   - Depends on: Phase 1. Risk: Low
2. **Specs** (File: `render_spec.lua`)
   - Action: over the limit, under the limit, no limit reported
   - Depends on: 1. Risk: Low

## Phase 6: Docs and tracker
1. **Codemap** (File: `docs/CODEMAP/libraries.md`) - backends, `invalidate()`, the tmux limit
2. **Tracker** (File: `nvim-0.13/TRACKER.md`) - `image` row: `done`, scope `image-nvim-013` with the PR number; notes: rejected items (whole-lib replacement, PNG conversion, `_supported()`, relative placement) and the lead that tmux passthrough is limited by `input-buffer-size`
3. **Specs folder** - commit the PM and dev specs

# Testing Strategy
- Headless: `make test TEST_FILE=test/libs/image` after every phase; `make test TEST_FILE=test/libs/finder` after phases 3 to 5; full `make test-parallel` before the PR
- Lint: lua-language-server 3.19.2, as CI
- End to end: a real tmux client on a pseudo terminal, status bar at top and bottom, split panes; record the bytes reaching the terminal (draws per action, rows, columns, large file)
- Bench: none exists and no typing hot path is touched; report bytes sent per action before and after
- Manual: PM spec scenarios 1 to 5 in WezTerm, by the user, since screen capture is not available to the agent

# Success Criteria
- [x] In a tmux split, the image never appears in another pane, with the status bar at top or bottom.
- [x] At any window size, the breadcrumb line, statusline and neighbouring windows stay fully visible.
- [x] Opening an image draws it once.
- [x] PNG previews work inside and outside tmux, and quitting leaves nothing behind.
- [x] Every terminal and format that shows images today still does.
- [x] The finder's image preview behaves as before, apart from the fixes above.
- [x] An image tmux cannot pass shows a message (if change 5 is kept).
- [x] New specs and the finder specs pass; lint is clean.

## Completed

2026-12-31. Phases 1 to 6, plus fixes from the branch review (lost images, focused floats, hidden buffers). Phase 4 covers Kitty and Ghostty only: the WezTerm check was not run.

- `a5bf9b6` refactor(image): write to the terminal with nvim_ui_send
- `0360b21` fix(image): draw in Neovim's own tmux pane, below a top status bar
- `c98fddf` test(image): cover the image position in tmux
- `14288fb` fix(image): keep the image inside the window's text area
- `8071d7a` test(image): cover how the image fits its window
- `77b3f23` fix(image): skip a draw that would change nothing
- `90660d1` fix(image): draw once per change from the viewer
- `267adda` test(image): cover when the viewer draws
- `bfc1c36` feat(image): show PNG files with vim.ui.img on Kitty and Ghostty
- `fa101d8` test(image): cover the vim.ui.img backend
- `20d803e` fix(image): redraw on a float closing only when it covered the image
- `77a72db` test(image): cover floats closing over and beside the image
- `995e427` fix(image): say when an image is too large for tmux to pass
- `44957a0` test(image): cover the tmux size limit
- `4fcf35a` docs(codemap): describe the image lib's backends and redraw rules
- `330e18f` docs(nvim-0.13): mark the image lib done
- `45e2667` fix(image): satisfy the language server
- `e0354b4` test(image): resize without the deprecated window call
- `1b3a226` test(image): shrink the window to no rows with nvim_win_resize
- `4c35ccf` fix(image): resend after a screen clear, and recover a lost image on focus
- `8dd9247` fix(image): leave a focused float alone and keep the image when another one closes
- `60f6343` test(image): cover lost images, focused floats and hidden image buffers
- `f50a592` fix(image): only resend when the terminal may have lost the image
- `991867f` test(image): cover moving and resending through vim.ui.img

Verification: 2643 specs in 150 files, stylua and lua-language-server 3.19.2 clean, end to end through a real tmux 3.6b client. Not checked by eye in any terminal.
