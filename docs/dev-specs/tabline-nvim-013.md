---
name: tabline-nvim-013
description: Neovim 0.13 upgrade of the tabline lib - TabMoved fix, one coalesced redraw request, memoized icons and names, cheaper reads, FileChangedShell live sync
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/tabline-nvim-013.md](../pm-specs/tabline-nvim-013.md)

# Summary

Eleven changes to `lua/beast/libs/tabline/`, one phase each, plus a docs phase, in one worktree and one PR (`feat/tabline-nvim-013`). The bench is made honest first (devicons and diagnostics), then a shared `request_redraw()` helper lands, then the `TabMoved` bug fix, the cheap read swaps, the two memos (names, icons), the diagnostics count, the health floor and last the revertable `FileChangedShell` live sync. Every phase keeps the 59 existing tests green and ends in its own commit.

---

# Context

## Problem

`render()` rebuilds the whole bar on every dirty event. With devicons and 16 listed buffers a cold rebuild costs 319 us (profile on 0.13.0: `devicons.get_icon_color` 213 us, `buffers.list` 26 us, `name.build_names` 20 us, rest about 60 us), but `scripts/bench-tabline.lua` runs `--clean` without devicons and reports 49 us. Handlers schedule one `redrawtabline` each (2 to 5 per user action, 17.9 us each). `TabMoved` (new in 0.13) is not handled, so `:tabmove` leaves a stale selected number (`init.lua:94-105`). Stale buffers are cleaned only on `FocusGained` and `ShellCmdPost` (`init.lua:126-136`).

### Solution

After the change: the bench measures what the editor does; one `request_redraw()` (pending flag, one scheduled `redrawtabline`) serves every handler; `TabMoved` redraws; buffer list, `buffer_order`, `modified`, tail and width reads use the cheap forms; names and icons are memoized by their inputs; diagnostics are counted per listed buffer; health says 0.13; a `FileChangedShell` handler runs `cleanup_stale` when a file is deleted, keeping Neovim's default prompts for every other reason. Projected cold rebuild with 16 buffers: about 67 us.

---

# Research

### Repo Search
- Searched for: `FileChangedShell`, `TabMoved`, `fcs_` in `lua/` (no hits); `Util.modified`, `invalidate`, `redrawtabline`, `strdisplaywidth`, `getbufinfo`, `buffer_order`, `devicons`, `match("[^/]+$")` in `lua/beast/libs/tabline/`; `Util.gitdir` and explorer remove (`explorer/actions/_remove.lua:123`) for overlapping deletes; tests `test/libs/tabline/`, `test/helper.lua`, `scripts/bench-tabline.lua`, `docs/development/benchmarking.md`.
- Found: no existing `FileChangedShell` or `TabMoved` handler anywhere. Tabline has four copies of invalidate-and-schedule (`init.lua:77-85, 88-93, 114-122, 129-134`). `buffer_list.lua:79-84` and `trim_cell_name` (`buffer_list.lua:23-30`) mutate `ctx.names_by_buf` in place, so a names memo must hand out a copy. The tests use the child-nvim harness (`h.n.exec_lua`) with the real `Util`, `Theme`, `View` globals and a no-op `Log` stub. Devicons is not in the child's runtimepath, so tests that need icons stub `package.preload["nvim-web-devicons"]` before the first `require` of `beast.libs.tabline.context`.
- Reuse opportunity: Yes - the existing `on_layout_change` shape becomes `request_redraw()`; `buffers.cleanup_stale()` is reused unchanged by the live sync; `Util.modified.on_change` stays.

### Built-in / Existing Lib Check
- Checked (probes on 0.13.0, evidence in `nvim-0.13/proposals/tabline.md`): `TabMoved` event, `FileChangedShell` with `v:fcs_reason == "deleted"` (visible, hidden, modified, renamed buffers, no focus event), `v:fcs_choice = "ask"` keeps defaults, `nvim_list_bufs` + `nvim_get_option_value`, `vim.b[buf]`, `vim.fs.basename`, `nvim_strwidth` (invalid UTF-8 identical, NUL safe, TAB differs), `vim.diagnostic.count`, `nvim__redraw` (internal, rejected).
- Decision: **Use** the built-ins above; **Reuse** `cleanup_stale`; **Build** only the two memo tables (icons, names) and the `request_redraw` helper.

---

# Architecture Changes

- `scripts/bench-tabline.lua` - modified: devicons on the runtimepath, 16-buffer case, diagnostics case, `devicons=on|off` marker.
- `lua/beast/libs/tabline/init.lua` - modified: `request_redraw()` with `state.redraw_pending`, `TabMoved`, live-sync handler; `invalidate()` kept for `BufEnter`, `move_next`, `move_prev`.
- `lua/beast/libs/tabline/sections/pid.lua` - modified: `BeastTlPid` spelling.
- `lua/beast/libs/tabline/buffers.lua` - modified: `list()` reads.
- `lua/beast/libs/tabline/context.lua` - modified: `modified` read, tail, icon memo, diagnostics count.
- `lua/beast/libs/tabline/name.lua` - modified: tail, `nvim_strwidth`, names memo.
- `lua/beast/libs/tabline/truncate.lua`, `sections/offset.lua`, `sections/cell.lua`, `sections/buffer_list.lua` - modified: width calls, stored icon width.
- `lua/beast/libs/tabline/icons.lua` - modified: exposes the generation counter already present (`_generation`) to the icon memo.
- `lua/beast/libs/tabline/health.lua` - modified: 0.13 floor.
- `test/libs/tabline/render_spec.lua` - new: render characterization and new behavior tests (phases 2 to 9).
- `test/libs/tabline/filesystem_sync_spec.lua` - modified: live sync tests (phase 11).
- `docs/development/benchmarking.md`, `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` - modified in phase 12.
- `docs/pm-specs/tabline-nvim-013.*`, `docs/dev-specs/tabline-nvim-013.*` - added in the PR (as the other upgrade PRs do).

Worktree, before phase 1 (per AGENTS.md section 6): `git worktree add ~/.config/BeastVim-nvim013-tabline -b feat/tabline-nvim-013 origin/main`, then copy both specs and the proposals file into it (the proposals file stays untracked). Test with `NVIM_APPNAME=BeastVim-nvim013-tabline nvim`.

## Implementation Phases

## Phase 1: Honest bench - Change 1 (P9)
1. **Find devicons for the bench** (File: `scripts/bench-tabline.lua`)
   - Action: before `require("beast.libs.tabline")`, search a list of install dirs (`~/.local/share/BeastVim/site/pack/core/opt/nvim-web-devicons`, `~/.local/share/nvim/lazy/nvim-web-devicons`) and prepend the first that exists; print `devicons=on` or `devicons=off`. Add the field to the final `BENCH` line.
   - Why: `context.lua:5` loads devicons once at module load, so it must be on the path first.
   - Depends on: None. Risk: Low.
2. **16-buffer and diagnostics cases** (File: `scripts/bench-tabline.lua`)
   - Action: open 16 files (extend `test_files`), keep the 10-buffer number for continuity, add `beast_cold_diag` (about 100 diagnostics per buffer via `vim.diagnostic.set`). Primary metric `beast` becomes the 16-buffer cold render; thresholds: fail 1000 us unchanged, soft target raised from 50 us to 150 us (realistic after P7, written in a comment with the measured baseline).
   - Why: P3, P4, P7, P8 need numbers on what they optimize. Record before numbers in the commit message.
   - Depends on: Step 1. Risk: Low (stdout contract kept: final line starts with `BENCH `, has `name=tabline`).
3. Run the bench and record the baseline (expected about 319 us with icons) in this spec's Testing Strategy.

## Phase 2: One redraw request - Change 2 (P5 + P11)
1. **Characterization test first** (File: `test/libs/tabline/render_spec.lua`)
   - Action: add specs: five `vim.diagnostic.set` calls in one tick, with `vim.schedule` wrapped by a counter before `setup`, result in exactly 1 scheduled redraw (fails before the change: 5). Add render-output equality spec (same listed buffers, same string) to guard "behavior unchanged".
   - Depends on: None. Risk: Low.
2. **`request_redraw()`** (File: `lua/beast/libs/tabline/init.lua`)
   - Action: add `redraw_pending` to `Beast.Tabline.State`; `request_redraw()` sets `state.dirty`, returns if pending, else sets pending, `vim.schedule` clears it and runs `vim.cmd("redrawtabline")`. Point `DiagnosticChanged`, the layout list (including `Util.modified.on_change`), `User BeastVisibilityChanged` and the `cleanup_stale` branch at it (wrapped so the autocmd args are ignored). Keep `invalidate()` for `BufEnter` (no redraw today) and for `move_next`/`move_prev` (synchronous redraw).
   - Why: removes four copies and the per-event redraw.
   - Depends on: Step 1. Risk: Medium (a missed redraw would leave the bar stale): keep the existing edge-trim and filesystem tests as the guard, and the manual check in Testing Strategy.
3. **Highlight name spelling** (File: `lua/beast/libs/tabline/sections/pid.lua`)
   - Action: `%#BeastTLPid#` to `%#BeastTlPid#` (group is `BeastTlPid`, `highlights.lua:131`).
   - Depends on: None. Risk: Low.

## Phase 3: TabMoved - Change 3 (P1)
1. **Failing test** (File: `test/libs/tabline/render_spec.lua`): three tabs, render, `tabmove 0`, render; the label that follows `BeastTlTabSelected` must equal `nvim_tabpage_get_number(0)`. Fails before the change.
2. **Add `"TabMoved"`** to the layout events list (File: `lua/beast/libs/tabline/init.lua`). Depends on: Phase 2. Risk: Low.
3. Manual: drag a tab with the mouse in a real terminal (PM scenarios 1 and 2); `:tabclose 1` regression (scenario 3).

## Phase 4: Cheaper reads - Change 4 (P3)
1. **Characterization test** (File: `test/libs/tabline/render_spec.lua`): listed filter (listed, named or modified, `[No Name]` hidden), sort by bufnr, sort by `b:buffer_order` when every buffer has it, mixed case falls back to bufnr. Passes before and after.
2. **`list()`** (File: `lua/beast/libs/tabline/buffers.lua:119-148`): `nvim_list_bufs` + `nvim_get_option_value("buflisted")`, name or `modified`; order var read with `vim.b[bufnr].buffer_order` (no `pcall`). Risk: Low.
3. **`modified_by_buf`** (File: `lua/beast/libs/tabline/context.lua:127-131`): `nvim_get_option_value("modified", { buf })`. Depends on: Step 1. Risk: Low.
4. Run the bench: record the new number (expected: list 26 us down to about 4 us).

## Phase 5: vim.fs.basename - Change 5 (P12)
1. **Test table** (File: `test/libs/tabline/render_spec.lua`): names `""`, `health://`, `term://~/x//123:zsh`, `/a/b/`, `/`, `fugitive:///a/b`, plain name; expected display names equal today's.
2. **Swap** (Files: `lua/beast/libs/tabline/name.lua:6`, `lua/beast/libs/tabline/context.lua:106`): `vim.fs.basename`; keep the `tail ~= ""` guard and the URI fallback. Depends on: None. Risk: Low.

## Phase 6: nvim_strwidth - Change 6 (P10)
1. **Test** (File: `test/libs/tabline/render_spec.lua`): widths for ASCII, nerd-font icon, CJK, combining mark, invalid UTF-8 (`"a\255b"`), and a name with a NUL byte (fails today with `E976`, works after).
2. **Swap** (Files: `truncate.lua:11`, `name.lua:120,135,161,174`, `sections/offset.lua:15`, `sections/buffer_list.lua:17,117,138,161,178,222`): `vim.api.nvim_strwidth`; keep the ASCII fast path in `truncate.displaywidth`. Depends on: None. Risk: Low (TAB measures differently; names and labels have none).
3. Run bench: record.

## Phase 7: Names memo - Change 7 (P8)
1. **Test** (File: `test/libs/tabline/render_spec.lua`): (a) same names give the same result; (b) after an edge-trim render (`ctx.names_by_buf` rewritten), the next render shows the untrimmed names; (c) renaming a buffer invalidates.
2. **Memo** (File: `lua/beast/libs/tabline/name.lua`): module-level `last_key`/`last_result`; key = `table.concat` of the raw names in listed order; return a shallow copy (`vim.tbl_extend("force", {}, last_result)` or a small loop) so callers can mutate. Depends on: Phase 5. Risk: Medium (aliasing): test (b) is the guard.

## Phase 8: Icons memo - Change 8 (P7)
1. **Test** (File: `test/libs/tabline/render_spec.lua`): with `package.preload["nvim-web-devicons"]` stubbed (counts calls): (a) two renders of the same buffers call the stub once per buffer; (b) saving a buffer under a new name gets the new icon; (c) changing `filetype` changes the icon; (d) `ColorScheme` or `OptionSet background` clears the memo; (e) the memo is cleared when it exceeds its cap (use a small cap through a module field).
2. **Memo** (File: `lua/beast/libs/tabline/context.lua:101-125`): key `fullname .. "\0" .. filetype` (filetype read with `nvim_get_option_value`), value `{ icon, color, width }`; store `width = displaywidth(icon)` once. Cleared when `icons_mod._generation` differs from the generation seen at the last build, on `OptionSet background` (a new autocmd in `init.lua` in the existing group, going through `request_redraw`), and when the entry count passes 256. Depends on: Phases 5, 6. Risk: Medium (stale icon if a key input is missed): tests (b) to (d).
3. **Use the stored width** (Files: `truncate.lua:26,130`, `sections/cell.lua:106`): read `icon_info.width` instead of measuring. Keep a fallback to measuring when `width` is nil (no devicons, `icon = ""`).
4. Run bench: expected cold 16-buffer render about 100 us before phase 9 (record).

## Phase 9: Diagnostics count - Change 9 (P4)
1. **Test** (File: `test/libs/tabline/render_spec.lua`): diagnostics of mixed severities on two listed buffers and one unlisted: per-buffer severity, count and displayed number equal the old walk (compute the expected values with `vim.diagnostic.get` in the test); unlisted buffer ignored; insert-mode memo kept.
2. **Replace `build_diag_by_buf`** (File: `lua/beast/libs/tabline/context.lua:42-57,166-176`): iterate `listed`, `vim.diagnostic.count(bufnr)`; severity = lowest key, count = sum, errors = the count table. Keep the `state.last_diag_by_buf` insert-mode memo. Depends on: Phase 1 (bench). Risk: Medium.
3. **Gate**: run the bench with and without diagnostics. If the typical case (few diagnostics, 16 buffers) is slower than before by more than 5 us, revert this phase and move the note to the tracker's rejected list.

## Phase 10: Health floor - Change 10 (P6)
1. **Check 0.13** (File: `lua/beast/libs/tabline/health.lua:14-19`): `has("nvim-0.13")` and the message "Neovim >= 0.13" (same wording as the searchcount and statusline libs; check their `health.lua` for the string). Risk: Low.
2. Run `:checkhealth beast.libs.tabline`.

## Phase 11: Live stale-buffer sync - Change 11 (P2)
1. **Tests** (File: `test/libs/tabline/filesystem_sync_spec.lua`, child nvim, real files in the temp dir): (a) external delete of an inactive buffer's file, no focus event, `vim.wait` until the buffer is gone; (b) same-dir rename rewires to the new path; (c) modified buffer stays; (d) the handler sets `v:fcs_choice = "ask"` for every reason (assert through a spy on a second `FileChangedShell` autocmd that reads `vim.v.fcs_choice` after ours, and that a `changed` reason is not consumed); (e) FocusGained and ShellCmdPost wiring tests still pass. Tests with watchers are the slowest: use `vim.wait(3000, cond)`, not fixed sleeps, and check for flakiness over 20 runs.
2. **Handler** (File: `lua/beast/libs/tabline/init.lua`, group `BeastTabline`): `FileChangedShell` callback: `vim.v.fcs_choice = "ask"` first; if `vim.v.fcs_reason == "deleted"` then `vim.schedule` calling `buffers_mod.cleanup_stale()` and, if it returned true, `request_redraw()`. Buffers cannot be deleted inside the event (E246), hence the schedule.
   - Depends on: Phase 2. Risk: High-ish (global autocmd): the only change that can alter default Neovim behavior; kept last and in its own commit so it can be reverted alone.
3. **Manual E2E in tmux** (PM scenarios 4 to 7): delete and `mv` a file from a second pane without focusing, observe the bar within about 2 s; modified buffer; confirm default prompts for a `conflict` change. Also confirm the explorer's own delete does not double-handle (buffer already gone, no error).
4. Platform note: watcher behavior is verified on macOS only; the FocusGained path stays as the fallback.

## Phase 12: Docs and tracker
1. **Codemap** (File: `docs/CODEMAP/libraries.md` tabline section): mention `request_redraw`, the two memos, the live sync autocmd.
2. **Bench doc** (File: `docs/development/benchmarking.md:40`): new soft target, 16-buffer metric, `devicons=` marker.
3. **Tracker** (File: `nvim-0.13/TRACKER.md`): tabline row to `done`, Scopes `tabline-nvim-013 (#PR)`, Notes: the rejected items (`%#(...%#)`/`%0{`/item groups, Lua function for 'tabline', `vim.fs.dir` in `find_renamed_path`, `vim.diagnostic.status()`, `Iter:count`/`vim.pos`/`vim.range`/`vim.async`/`DirReadPost`, `:restart` order restore, cell-string cache and incremental list redesigns, `nvim__redraw`), leads for other rows (the bench of other libs may also run without devicons; `vim.bo[buf]` against `nvim_get_option_value` confirmed again; `FileChangedShell` with `deleted` is a live signal usable by the review and explorer libs), and the PR number once known.
4. Update the `Beast.Tabline.State` class doc if the fields changed.

---

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/tabline` after every phase (59 existing plus the new `render_spec.lua` and live-sync specs). Full `make test` before the PR.
- Bench: `nvim --clean --headless -l scripts/bench-tabline.lua` after phases 1, 4, 6, 8, 9. Baseline on 0.13.0, 16 buffers, devicons on: about 319 us cold (to be re-measured by phase 1). Target after phase 8: about 70 to 100 us; after all: about 67 us. Cached path stays about 0.08 us. Also run `scripts/bench-ux.sh` only if the UX harness is available (the tabline is on screen all the time).
- Lint and types: `stylua`, and the lua-language-server `--check` command from `DEVELOPMENT.md`.
- Manual (in `NVIM_APPNAME=BeastVim-nvim013-tabline nvim`, using tmux for the external-delete scenarios): PM scenarios 1 to 8. Be picky about pixels: compare the bar before and after each phase (icons, separators, underline, truncation markers at a narrow width, sidebar offset with the explorer open).
- Logging: no logging in hot paths (render, handlers) per `DEVELOPMENT.md`; the live sync handler logs nothing.

# Success Criteria

- [x] Moving a tab by command or mouse updates the highlighted number at once (scenarios 1, 2, 3).
- [x] An outside delete or rename shows in the bar within a couple of seconds without focus (scenarios 4, 5).
- [x] A deleted file with unsaved changes stays (scenario 6); other outside changes keep Neovim's prompts (scenario 7); icons right after rename or retype (scenario 8).
- [x] The bar is pixel-identical to today in every other situation.
- [x] Bench includes icons and diagnostics; cold 16-buffer rebuild about 319 us down to about 67 us (re-measured, numbers in the PR); cached case not slower.
- [x] All existing tests pass, plus the new tests, with no flakiness over 20 runs of the live-sync specs.
- [x] Health report says Neovim 0.13; tracker row `done`.
- [x] No hot-path logging; stylua and type check clean.

---

## Completed

2026-12-25. All 12 phases done (bench, redraw helper, TabMoved, cheaper reads, basename, strwidth, names memo, icon memo, diagnostics count, health floor, live sync, docs).

- `0366fd7` perf(tabline): bench with devicons, 16 buffers and a diagnostics case
- `05ab84b` refactor(tabline): one coalesced redraw request for every handler
- `e4237c8` fix(tabline): redraw when a tab is moved (TabMoved is deferred in 0.13: it fires on the next loop turn, so the spec waits after :tabmove)
- `9b04b49` perf(tabline): cheaper buffer list, order and modified reads
- `8c11e7c` perf(tabline): vim.fs.basename for the buffer name tail
- `270ee84` perf(tabline): nvim_strwidth instead of vim.fn.strdisplaywidth
- `5d917fc` perf(tabline): reuse the disambiguated names between rebuilds
- `af552b6` perf(tabline): reuse file icons between rebuilds
- `ef39f73` perf(tabline): count diagnostics per listed buffer, only when they changed (deviation from phase 9: the plain per-buffer count cost 10 us on every rebuild with no diagnostics, so the counts are cached and recounted only after DiagnosticChanged or a change of the listed buffers)
- `7b24c6a` chore(tabline): health check names the 0.13 floor
- `ac4228a` feat(tabline): clean up deleted and renamed files as soon as they change (the watcher is the runtime plugin plugin/autoread.lua and only watches loaded buffers; specs enable it explicitly because the harness runs with -u NONE)
- `14ae733` fix(tabline): keep the insert-mode diagnostic freeze and another handler's fcs_choice (code review: insert-mode freeze restored, fcs_choice kept when another handler chose)
- `2c32d9d` docs(tabline): codemap, bench target and tracker row for the 0.13 upgrade

Verification: `make test-parallel` 2415 tests in 122 files pass (tabline 95), stylua and lua-language-server `--check` clean, live-sync spec 0 failures in 20 runs. Bench on 0.13.0, 16 buffers, devicons on: cold render 356 us before (baseline of the new bench; the old bench said 49 us without icons) to 23 us after; 1600 diagnostics right after a DiagnosticChanged: 1720 to 79 us; cached render 0.08 us unchanged. The rendered bar is byte-identical to main at three widths in a headless diff, and pixel-identical (colors included) to the main config in tmux at 140 and 70 columns. In a real terminal: `:tabmove` moves the selected highlight at once, and an outside `rm` and `mv` of loaded buffers update the bar within 3 seconds.
