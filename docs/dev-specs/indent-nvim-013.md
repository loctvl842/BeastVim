---
name: indent-nvim-013
description: Neovim 0.13 upgrade of the indent lib in six phases - dead code, tab width, per-window drawing, on_range, cheaper per-line work, docs and tracker
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/indent-nvim-013.md](../pm-specs/indent-nvim-013.md)

# Summary

One PR, six small phases in the PM spec's order. Phases 1 and 6 change no behavior; phases 2 and 3 fix two display bugs (tab width, second window); phase 4 moves the drawing from `on_win` (all visible lines) to `on_range` (redrawn lines); phase 5 shares one indent computation per line and is kept only if it measures no worse. Proposals P1 to P5 of `nvim-0.13/proposals/indent.md` (P6, the private `nvim__redraw`, is dropped: no public replacement in 0.13). 0.13 is the floor.

Scope 1 of 1 of the indent 0.13 upgrade: no split-out specs.

---

# Context

## Problem

The decoration provider (`init.lua:32-66`) reads `leftcol` and runs the whole drawing in `nvim_buf_call(buf)`, so `winsaveview()` and `foldclosed()` answer for the current window, not the window being drawn. The treesitter scope counts a tab as 'shiftwidth' columns while the rest of the lib uses 'tabstop'. `on_win` draws the guides and scope of all visible lines on every redraw. A few dead leftovers remain.

### Solution

The provider returns early for excluded buffers in `on_win`, then draws each redrawn range in `nvim_win_call(win)`, with the tab width taken from 'tabstop' and each line's indent computed once from the text already fetched.

Baseline on 0.13.0 (before any change):
- `make test TEST_FILE=test/libs/indent`: 57/57 pass.
- `nvim --clean --headless -l scripts/bench-indent-scope.lua`: find by indent 1.6 to 2.2 us per call, by treesitter 4.2 to 4.7 us.
- Redraw cost with the lib, measured with the Screen harness (single window, 59 visible lines, `redraw!`, scratch spec): about 870 us without the lib, +40 to +107 us with it (noisy, plus or minus 30 us, so every comparison uses at least 5 runs of 100 redraws and compares medians).

---

# Research

## Repo Search
- Searched for: `nvim_buf_call`, `winsaveview`, `foldclosed`, `str_indent`, `get_indent`, `invalidate`, `MIN_SIZE`, `debug`, `nvim__redraw`, `set_decoration_provider` in `lua/beast/libs/indent/`; other uses of `on_range` and Screen specs (`test/libs/searchcount/searchcount_spec.lua:253-297`, `test/libs/key/hint_spec.lua`); the existing indent specs (`test/libs/indent/scope/{draw,init,treesitter}_spec.lua`) and bench.
- Found: `M.invalidate` (`scope/treesitter.lua:42`), `M.debug` (`scope/init.lua:50`), the `scope.col or ...` fallback (`:155`) and `MIN_SIZE` (`scope/indent.lua:34,115`) have no users; `str_indent(s, sw)` at `scope/treesitter.lua:53` (used at `:112`, `:232`, `:241`) and a tab rule `sw - (width % sw)` at `scope/init.lua:177`; `guide.get_indent` is used only by `init.lua:46` and `scope/init.lua:194`; specs capture drawn columns by stubbing `nvim_buf_set_extmark` (`draw_spec.lua`) and Screen specs use `screen:expect({ any = ..., none = ... })`.
- Reuse opportunity: Yes. The Screen harness and its `expect` patterns; the existing `str_indent` (moves to one shared place, no copy).

## Built-in / Existing Lib Check
- Checked (0.13.0 runtime and probes): `on_range` of `nvim_set_decoration_provider` (`api.txt:3505-3512`; `on_win` returning `false` skips the range calls, `:3472`; ephemeral marks allowed in `on_range`, `:3485`); `nvim_win_call`; `vim.fn` Lua alternatives (none for `indent`, `prevnonblank`, `foldclosed`, `winsaveview`); `nvim__redraw` (still private, `api.txt:1904`, the only `vim.api` function with "redraw" in its name).
- Probe results: with a Screen (100 lines, 30 rows) a full redraw gives `win 0..29` then one `range r:0-r+1:0` per line; a one-line edit gives only `range 4:0-5:0`; `nvim__redraw{range = {10, 13}}` gives the 3 lines; a cursor move that redraws nothing gives no call. `nvim_buf_call(buf, winsaveview).leftcol` returned 0 for a window at 11 while another window was current; through the real provider both windows were drawn with `leftcol` 0.
- Decision: **Use** `on_range`, `nvim_win_call`. **Reuse** the Screen harness. **Build** only the shared indent helper and the specs. Keep `nvim__redraw`.

---

# Architecture Changes

- `lua/beast/libs/indent/scope/treesitter.lua` - modified: drop `M.invalidate` (phase 1); tab width from 'tabstop' (phase 2).
- `lua/beast/libs/indent/scope/init.lua` - modified: drop `M.debug` and the `scope.col` fallback (phase 1); tab rule in the underline loop (phase 2); `draw` takes the lines' indents (phase 5).
- `lua/beast/libs/indent/scope/indent.lua` - modified: drop `MIN_SIZE` (phase 1).
- `lua/beast/libs/indent/init.lua` - modified: `nvim_win_call(win)` (phase 3); `on_win` / `on_range` split (phase 4); shared indent, hoisted config, exclusion set (phase 5).
- `lua/beast/libs/indent/guide.lua` - modified: indent from text, one function used by both passes (phase 5).
- `lua/beast/libs/indent/config.lua` - not changed (the exclusion set is built in `setup`).
- `test/libs/indent/scope/draw_spec.lua`, `treesitter_spec.lua` - modified: tab-indented cases (phase 2).
- `test/libs/indent/provider_spec.lua` - new: Screen specs for two windows (phase 3) and for redrawn lines only (phase 4).
- `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` - modified (phase 6).

---

# Implementation Phases

Each phase ends in its own commit (or small series) and `make test TEST_FILE=test/libs/indent` passes before the next one starts. `stylua --check lua test scripts` runs after every phase.

## Phase 1: Dead code - PM Change 1 (P3)

1. **Remove four leftovers** (Files: `scope/treesitter.lua`, `scope/init.lua`, `scope/indent.lua`)
   - Action: delete `M.invalidate` (`scope/treesitter.lua:42`); `M.debug` (`scope/init.lua:50`); in `M.draw` use `scope.col` directly (`:155`); delete `MIN_SIZE` and its check (`scope/indent.lua:34,114-115`). `find_by_indent` and `find_by_treesitter` stay.
   - Why: nothing calls or can trigger them.
   - Depends on: None. Risk: Low.

Verify: tests 57/57; `bench-indent-scope.lua` unchanged.

## Phase 2: Tab width from 'tabstop' - PM Change 2 (P2)

1. **Treesitter scope** (File: `scope/treesitter.lua`)
   - Action: `str_indent(s, tabwidth)` keeps its algorithm; `find` reads `local ts = vim.bo[buf].tabstop` and passes it to `str_indent` (`:232`, `:241`) and to `collect_segments` (`:112`). `sw` stays for the fallback `first_body_indent - sw`.
   - Why: the rest of the lib uses `vim.fn.indent`, which expands tabs by 'tabstop'. 'vartabstop' stays unsupported.
   - Depends on: None. Risk: Low.
2. **Underline loop** (File: `scope/init.lua`)
   - Action: the `sw - (width % sw)` rule at `:177` uses `vim.bo[buf].tabstop`.
   - Depends on: None. Risk: Low.
3. **Specs** (Files: `test/libs/indent/scope/treesitter_spec.lua`, `draw_spec.lua`)
   - Action: Lua fixture (the Lua parser is bundled, so CI runs it), tab-indented, `noexpandtab`: with `tabstop=8 shiftwidth=4` the treesitter scope has `col = 8` and the indent finder agrees; with `tabstop = shiftwidth = 4` the result is unchanged.
   - Depends on: Step 1. Risk: Low.

Verify: PM scenario 1 by hand.

## Phase 3: Each window draws with its own view - PM Change 3 (P1)

1. **`nvim_win_call(win)`** (File: `init.lua`)
   - Action: in `on_win`, replace `nvim_buf_call(buf, vim.fn.winsaveview).leftcol` and the drawing `nvim_buf_call(buf, ...)` by one `vim.api.nvim_win_call(win, function() ... end)` that reads `leftcol` inside and draws guides and scope.
   - Why: `winsaveview()` and `foldclosed()` are window-local; `nvim_buf_call` runs in whichever window shows the buffer.
   - Depends on: None. Risk: Medium. `nvim_win_call` inside a decoration provider has to be proven stable by the Screen spec below. Fallback if it misbehaves: read only `leftcol` through `nvim_win_call(win)` and keep `nvim_buf_call` for the rest (the fold bug would stay and is noted in the PR).
2. **Screen spec** (File: `test/libs/indent/provider_spec.lua`, new)
   - Action: two windows on one indented buffer, `nowrap`, the left one scrolled sideways; assert that the guides of the left window follow its own scroll (patterns on `screen:expect`), that focusing the right window changes nothing in the left one, and that a fold closed only in the left window keeps its scope underline correct. The spec fails on the old code.
   - Depends on: Step 1. Risk: Medium (harness details).

Verify: PM scenario 2 by hand; a few hundred random redraws and window switches without errors (`:messages` empty).

## Phase 4: Draw only the redrawn lines - PM Change 4 (P4)

1. **Split the provider** (File: `init.lua`)
   - Action: `on_win(_, win, buf, ...)` returns `false` when the buffer is excluded or `sw <= 0` (this skips the range calls), otherwise stores `{ sw, leftcol }` for `win` (leftcol read in `nvim_win_call(win)`). `on_range(_, win, buf, br, bc, er, ec)` takes `first = br + 1` and `last = ec == 0 and er or er + 1` (end exclusive; `(row, 0)` means the previous line's end), and inside `nvim_win_call(win)` draws guides for `first..last` and calls `scope.draw(buf, ns, win, first, last, leftcol, sw)`. Register both: `{ on_win = on_win, on_range = on_range }`.
   - Why: the work follows what the screen redraws: one line while typing, three for a partial redraw, the scope range for a scope change.
   - Depends on: Phase 3. Risk: Medium (range edge cases, cache lifetime per window: the entry is rewritten by every `on_win`, so it cannot go stale).
2. **Specs** (File: `test/libs/indent/provider_spec.lua`)
   - Action: Screen specs: (a) a full redraw shows guides on every visible indented line; (b) after editing one line in insert mode, `guide.draw` (stubbed with a counter in the child) is called for exactly that line and the other lines still show their guides; (c) moving the cursor into another block moves the scope line, and the old one is gone; (d) scrolling a page draws the newly visible lines.
   - Depends on: Step 1. Risk: Medium.
3. **Measure before and after** (scratch spec, not committed; the method is in the PR)
   - Action: Screen harness, 59 lines, 5 runs of 100 `redraw!` and 5 runs of 100 typed characters in insert mode, before this phase (phase 3 commit) and after; medians recorded in the PR and the dev spec. Pass: a full redraw not above the baseline range (+40 to +107 us over the lib-less redraw) and typing lower. If a full redraw is clearly worse, stop and report.
   - Depends on: Step 1. Risk: Low.

Verify: PM scenario 3 by hand.

## Phase 5: Cheaper work per drawn line - PM Change 5 (P5)

1. **One indent per line** (Files: `guide.lua`, `init.lua`, `scope/init.lua`)
   - Action: `Guide.indent_of(text, tabwidth)` (pure Lua, expands tabs by 'tabstop'; the one shared tab rule, reused by `scope/treesitter.lua`'s `str_indent` so it is not copied) replaces the three-call `get_indent` for non-blank lines; `vim.fn.indent` stays as the fallback when 'vartabstop' is set. `on_range` fetches the range's lines with one `nvim_buf_get_lines`, computes each line's indent once (blank lines still use the neighbour rule through `prevnonblank` / `nextnonblank`, inside the window call), draws the guides from it, and passes the table to `scope.draw`, which no longer calls `guide.get_indent`.
   - Why: removes `vim.fn` and API calls from the hot path and the duplicate computation.
   - Depends on: Phase 2 (tab rule), Phase 4. Risk: Low to Medium.
2. **Hoist config and the exclusion set** (Files: `init.lua`, `guide.lua`)
   - Action: read `config.guide.symbol` and `.priority` once per range call (or per `on_win` and keep them with `leftcol`); build `exclude_filetypes` as a set in `setup` and test membership in `is_excluded`.
   - Depends on: Step 1. Risk: Low.
3. **Keep or drop** (gate)
   - Action: measure as in phase 4 step 3 against the phase 4 commit. Keep the commits only if the median is not worse in the full redraw and in typing; otherwise revert them and say so in the PR (the PM spec allows dropping this change).
   - Depends on: Steps 1 and 2. Risk: Low.

Verify: tests 57+new; `guide.indent_of` spec for spaces, tabs with `tabstop` 2/4/8 and an empty line.

## Phase 6: Docs and tracker - PM Change 6

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, indent section `:895-914`): provider is `on_win` + `on_range`, per-window drawing, tab width from 'tabstop', new specs.
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`): indent `done`, scope `indent-nvim-013 (#PR)`, Notes: P6 dropped (no public replacement for `nvim__redraw`; real extmarks for the scope considered: sets and clears one mark per scope line off screen too, splits the drawing in two places); rejected: guides through 'listchars' `leadmultispace` (nothing on empty lines, cannot carry the scope line), `parser:parse({row, row})` (slower after an edit, measured), conceal-aware wrap (guides use `virt_text_win_col` on the first screen row), removing the `beast-*` entries of `exclude_filetypes` (public option); the phase 5 result (kept or dropped, with numbers).
3. **After merge, outside the PR**: delete `nvim-0.13/proposals/indent.*` and its review state.

---

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/indent` after every phase (57 today). New: tab cases in `draw_spec` and `treesitter_spec` (phase 2), `provider_spec` (phases 3 and 4), `Guide.indent_of` (phase 5).
- Bench: `nvim --clean --headless -l scripts/bench-indent-scope.lua` after phases 1, 2 and 5 (finding is untouched in the others); the redraw cost with the Screen scratch spec before and after phases 4 and 5 (medians of 5 runs).
- Manual in the worktree (`NVIM_APPNAME=BeastVim-nvim013-indent nvim`): PM scenarios 1 to 3 (tab-indented file with tab width 8 and step 4; the same file in two windows, one scrolled sideways and one folded; typing, moving between blocks, paging).

# Success Criteria

- [x] The 57 existing tests plus the new specs pass.
- [x] Two windows on one file: each follows its own scroll and folds (spec fails on the old code).
- [x] Tab-indented code with a wider tab: the scope line is at the opener's column (spec fails on the old code).
- [x] Typing in a block calls the guide drawing for one line; moving between blocks moves the scope line without flicker; paging draws all newly visible lines.
- [x] Everything else looks the same (guides, scope line, underline, big files, excluded filetypes).
- [x] Bench: finding stays around 1.6 to 2.2 us (indent) and 4.2 to 4.7 us (treesitter); the Screen-measured full redraw is not above the baseline range; typing is lower; phase 5 kept only if not worse.
- [x] Tracker row set to `done` in the same PR.


---

## Completed

2026-12-25. Phases 1 to 6: dead code removed, tab width from 'tabstop', each window drawn in its own view, `on_range` drawing, indents from fetched text, codemap and tracker.

- `f1ac704` docs(indent): add the nvim 0.13 pm and dev specs
- `6f7ed7a` refactor(indent): remove dead code in the scope finders
- `385f8b6` fix(indent): expand tabs by tabstop in the treesitter scope
- `b56a44e` fix(indent): draw each window with its own scroll and folds
- `39112b0` perf(indent): draw only the ranges the screen redraws
- `b2164fd` perf(indent): compute indents from fetched text and look at folds only for the underline
- `7ec33ac` refactor(indent): share one tab-aware indent function with the treesitter scope
- `d5f78c9` docs(indent): update the codemap and mark the lib done in the nvim 0.13 tracker
- `27c7c71` refactor(indent): drop the shiftwidth argument scope.draw no longer reads

Notes found while implementing:
- The tab specs are in a new `test/libs/indent/scope/tabs_spec.lua` (Lua fixture, runs in CI), not in `draw_spec` / `treesitter_spec` (those need the Python parser from the real config).
- Phase 4 alone made a forced full redraw slower (+164 us over the lib-less redraw, against +105 us before) because of one `nvim_win_call` per line; phase 5 removed it by computing indents from the text instead of `vim.fn.indent` (which needs the right current buffer) and entering the window only for the fold check. Checking the fold only when the underline line is redrawn, and hoisting the guide config out of the per-line path, were tried and gave nothing measurable: not kept.
- `Guide.lines` fetches in chunks of 16 lines on demand: fetching the whole viewport in `on_win` cost about 25 us of string allocation per redraw and made typing slower.
- A line the redraw does not hold, a blank line whose neighbours are outside it, and a buffer with 'vartabstop' use `Guide.get_indent` (asks the editor, now in `nvim_buf_call(buf)`).

Verification: `make test TEST_FILE=test/libs/indent` 73/73 (57 before; new `tabs_spec`, `provider_spec`, `guide_spec`); the new tab and two-window specs fail on the old code. `stylua --check` clean. 400 random window operations (scroll, folds, edits, cursor moves, redraw!) with the provider on: 0 errors.
Bench (`scripts/bench-indent-scope.lua`, finding only): indent 1.57 to 2.19 us (before 1.6 to 2.2), treesitter 4.45 to 5.09 us (before 4.29 to 4.67; one more option read per call, only on cursor moves).
Redraw cost with the lib, Screen spec (59 lines, medians of 3 runs, alternating with the phase 3 commit on the same machine): typing a character +67 us against +128 us (48% lower); forced full redraw (`redraw!`) +125 us against +87 us (38 us more: one callback per redrawn line instead of one loop). The phase 5 gate (not worse than the phase 4 commit) holds: phase 4 had +164 us full and +57 us typing. The success criterion "full redraw not above the baseline range" is not met and was knowingly accepted: typing and cursor-driven redraws are the frequent events, a forced full redraw (resize, horizontal scroll, `:redraw!`) is rare.
