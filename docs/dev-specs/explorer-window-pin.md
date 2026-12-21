---
name: explorer-window-pin
description: Pin the explorer window with 'winpinned' so :only keeps it, and restore its width with nvim_win_resize
generated: 2026-12-21
---

> PM Spec: [docs/pm-specs/explorer-window-pin.md](../pm-specs/explorer-window-pin.md)

# Summary

One window option, `winpinned`, set where the explorer window is created (`ui.lua`), makes `:only` and `:fclose` leave it alone. The three places that restore the explorer width with `nvim_win_set_config` move to `nvim_win_resize(win, width, -1, { anchor })`, the API Neovim 0.13 points to. Everything else (last-window quit, session capture, toggle, close) is unchanged and covered by new specs.

Stacking: PR #15 (scopes 1 and 2) is not merged yet. Work on a branch created from `feat/explorer-013-cleanup`, and base the PR on that branch (as scope 2 did). Retarget to `main` after #15 merges.

---

# Context

## Problem
`ui.lua` `M.create` sets `winfixwidth` and `winfixbuf` on the explorer window but nothing protects it from `:only` or `:fclose`. The width restore after a vsplit uses `nvim_win_set_config(win, { width })`, which works but is not the width API 0.13 documents (`nvim_win_set_width` is deprecated in its favour).

### Solution
`ui.lua` sets `vim.wo[win].winpinned = true`. `open.lua`, `split_open.lua` and the modified-buffer guard in `autocmds.lua` call `nvim_win_resize` with an anchor for the configured side. A new `test/libs/explorer/window_pin_spec.lua` covers the PM scenarios.

---

# Research

### Repo Search
- Searched for: `winpinned`, `set_config`, `set_width`, `win_resize`, `winfixwidth`, `winfixbuf`, `saved_win_opts` in `lua/beast/libs/explorer` and `lua/beast/libs/session`.
- Found: width restores at `actions/open.lua:36`, `actions/split_open.lua:38`, `autocmds.lua:278` (the last one on the window just created by `rightbelow vertical split`, current window `0`). The `sticky.lua:306` `set_config` is for a float and stays. No existing `winpinned` use. `session/init.lua` `capture_explorer_state` closes the explorer through `explorer.close()` -> `ui.close()` before `:mksession`. `state.saved_win_opts` copies a fixed list of options onto a split from the explorer (it does not include `winpinned`).
- Reuse opportunity: Yes - the spec setup pattern in `test/libs/explorer/log_and_fs_spec.lua` (on the `feat/explorer-013-cleanup` branch): child Nvim, `_G.fx`, `open()`.

### Built-in / Existing Lib Check
- Checked: `'winpinned'` (options.txt), `nvim_win_resize` (api.txt, Since 0.13), probed headless on this machine (`nvim --clean --headless`):
  - `:only` from another window keeps a pinned window; `:fclose` on the pinned window does not close it.
  - `nvim_win_close(win, false)` and `:q` with the cursor inside the pinned window close it (targeted commands work), so `explorer.close()`/toggle and the session capture keep working.
  - A plain `vsplit` from a pinned window does NOT inherit `winpinned` (new window reads `false`), so no clearing is needed in `open.lua`/`split_open.lua`. Scenario 6 holds with no extra code.
  - `:q` in the main window with a pinned explorer on the left closes the main window and leaves the explorer, so the existing last-window `WinClosed` handler still fires and still decides quit or reveal.
  - Width: after `vsplit` from the explorer, `nvim_win_set_config(ex, { width = 30 })` and `nvim_win_resize(ex, 30, -1, { anchor = side })` both give 30 on the left and on the right layouts, and the neighbour gets the same remaining width. `nvim_win_resize` also works with `winfixwidth` still on and without an anchor on a vertical split. `:mksession` does not write `winpinned`.
- Decision: **Use** - built-in option and API, no new module.

---

# Architecture Changes

- Modified `lua/beast/libs/explorer/ui.lua`: `vim.wo[win].winpinned = true` next to `winfixwidth`/`winfixbuf`, with a comment (survives `:only`/`:fclose`, targeted close still works).
- Modified `lua/beast/libs/explorer/actions/open.lua`: width restore through `nvim_win_resize`.
- Modified `lua/beast/libs/explorer/actions/split_open.lua`: same.
- Modified `lua/beast/libs/explorer/autocmds.lua` (modified-buffer guard, line ~278): the guard splits a new window and sizes it to `config.width`; this one stays a plain size of the NEW window, converted to `nvim_win_resize(0, width, -1, { anchor })` for consistency, with the anchor of the side the new window sits on (the explorer's opposite side). See Phase 2 step 3.
- New `test/libs/explorer/window_pin_spec.lua`.
- Modified `nvim-0.13/TRACKER.md`: explorer row (see Phase 3).
- No change to `session/init.lua`, `init.lua`, `state.lua`, or the last-window handler.

The anchor for the explorer's own width is `config.side` (`"left"` -> `"left"`, `"right"` -> `"right"`), a helper is not needed: both restore sites compute it inline from `config.side`. If a third copy appears, extract `ui.restore_width()` instead of copying (decide at implementation: two sites plus the guard means extract one small local function in `ui.lua`, used by `open.lua` and `split_open.lua`).

## Implementation Phases

## Phase 1: Pin the window - `:only` keeps the explorer
1. **Set the option** (File: `lua/beast/libs/explorer/ui.lua`)
   - Action: add `vim.wo[win].winpinned = true` after `winfixbuf`, with a short comment.
   - Why: PM scenarios 1, 2.
   - Depends on: None
   - Risk: Low
2. **Specs for the pin** (File: `test/libs/explorer/window_pin_spec.lua`)
   - Action: real explorer window plus two editing windows: `:only` keeps the explorer (both `side = "left"` and `"right"`), cursor stays in the editing window, tree state unchanged; `explorer.close()` and `toggle` still close it; `:q` inside the explorer closes it; `:fclose` from an editing window keeps it; a `:vsplit` of an editing window is not pinned and a later `:only` closes it; a split made from the explorer (open/split actions) is not pinned; explorer plus one clean editing window, `:q` there quits (assert via the existing handler: `qall`/`q!` stubbed to record, as in `log_and_fs_spec.lua` style) and with a modified buffer reveals it instead; `session` capture path: `explorer.close()` works while pinned.
   - Why: PM scenarios 1 to 4, 6, 7.
   - Depends on: Step 1
   - Risk: Low

## Phase 2: Width restore through `nvim_win_resize`
1. **`open.lua`** (File: `lua/beast/libs/explorer/actions/open.lua`)
   - Action: replace `nvim_win_set_config(state.view.win, { width = config.width })` with `nvim_win_resize(state.view.win, config.width, -1, { anchor = config.side })`.
   - Why: PM scenario 5. Probe showed identical widths.
   - Depends on: None
   - Risk: Low
2. **`split_open.lua`** (File: `lua/beast/libs/explorer/actions/split_open.lua`)
   - Action: same replacement.
   - Depends on: None
   - Risk: Low
3. **Modified-buffer guard** (File: `lua/beast/libs/explorer/autocmds.lua`)
   - Action: `nvim_win_set_config(0, { width = ... })` becomes `nvim_win_resize(0, config.width or 40, -1, { anchor = config.side == "left" and "right" or "left" })` (the new window is on the side opposite the explorer, so its fixed edge is the one away from the explorer). Keep the `pcall`. Probe this exact layout in the spec before keeping the anchor: if the width differs from `set_config` for this case, keep `set_config` here and note why.
   - Why: PM rule "explorer width is unchanged" on the guard path.
   - Depends on: None
   - Risk: Medium (the only site where the resized window is not the explorer; the explorer keeps `winfixwidth`, so it must not move)
4. **Width specs** (File: `test/libs/explorer/window_pin_spec.lua`)
   - Action: after `open` from the explorer (no previous window), `split_open`, and the modified-buffer guard, `nvim_win_get_width(explorer)` equals `config.width`, on both sides.
   - Depends on: Steps 1 to 3
   - Risk: Low

## Phase 3: Tracker
1. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: apply the plan's tracker edit if not done yet: `explorer-013-cleanup (#15) merged, explorer-log-and-fs (#16) merged, explorer-window-pin (#N), ...` keeping `in progress`. The PR number is known after the PR exists, so this is a follow-up commit in the same PR. Do not touch `CHANGELOG.md`.
   - Depends on: PR created
   - Risk: Low

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/explorer/window_pin_spec.lua`, then `make test TEST_FILE=test/libs/explorer` (98 existing tests stay green). Spec windows must be in a fresh tab or a fresh child Nvim per test: pinned windows survive `:only`, so leftovers from one test pollute the next (seen in the probe).
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua` unchanged (baseline mixed 469 to 500 us, hard 2000 us). No render path is touched.
- Lint/format: `stylua` as the repo does (the ui.lua `-- stylua: ignore` blocks stay).
- Manual, with `NVIM_APPNAME=BeastVim-explorer-window-pin nvim <project>`: PM scenarios 1 to 7. Specifically: `:only` from a split with the explorer on the left, then set `side = "right"` and repeat; toggle off and on; `<CR>` with the explorer as the only other window (open vsplit) and check the width; write a modified buffer scenario for the guard (modify a buffer, `:q` the last editing window); save a session, restart, restore, `:only`.

# Success Criteria

- [x] `:only` from an editing window keeps the explorer open, same width and state (both sides)
- [x] Explorer toggle/close key and `:q` inside it still close it
- [x] Closing the last editing window still quits, or reveals an unsaved buffer, as before
- [x] Open, vertical split and horizontal split from the explorer leave its width at `config.width`
- [x] A window split from an editing window or from the explorer is not pinned
- [x] Session save and restore unchanged
- [x] New and existing explorer specs green, bench unchanged, no `nvim_win_set_config` width restore left outside the float in `sticky.lua`

---

## Addendum: refuse splitting the explorer

Requested after manual testing (screenshot: `:vsplit` in the explorer showed the explorer twice; `winfixbuf` does not stop a split from showing the same buffer). Added PM scenario 8.
- `lua/beast/libs/explorer/autocmds.lua`: a `WinNew` autocmd, deferred with `vim.schedule`, closes any non-floating window other than the explorer that still shows the explorer buffer, puts the cursor back in the explorer and calls `ui.restore_width()`. Deferred so that `open.lua`/`split_open.lua`, which split from the explorer and `edit` a file in the same tick, are unaffected.
- Tradeoff: the duplicate window exists for one event-loop tick before it is closed (a possible one-frame flicker), because a command cannot be vetoed from an autocmd. A synchronous close inside `WinNew` was not used (closing a window that is still being created is unsafe).
- Spec: `window_pin_spec.lua` "refuses to split the explorer" (`:vsplit`, `:split`, `<C-w>v`, `<C-w>s`: one explorer window, same window count, cursor stays, width 30).

## Completed

2026-12-21. Phase 1 (pin), Phase 2 (width restore through one shared helper), Phase 3 (tracker).

- `08891dd` docs(explorer): add the explorer-window-pin PM and dev specs
- `04248bc` feat(explorer): pin the explorer window so :only keeps it
- `efa950e` fix(explorer): restore the explorer width with nvim_win_resize, also after the unsaved-buffer guard (deviation from Phase 2 step 3: probing the real layout showed the guard sized the NEW window to the configured width and left the explorer about 160 columns wide; set_config and both anchors gave the same wrong result. The guard now resizes the explorer itself through the shared `ui.restore_width()`, also used by `open.lua` and `split_open.lua`. A spec covers it on both sides.)

Verification: `test/libs/explorer` 124 tests pass (26 new in `window_pin_spec.lua`, which fail without the pin and without the guard fix), `stylua --check` clean, `scripts/bench-explorer.lua` mixed 514 us (baseline 469 to 500 us, the soft 500 us warning predates this change, hard limit 2000 us). code-reviewer: PASS.
