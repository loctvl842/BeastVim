---
name: bigfile-nvim-013
description: Cheaper eligibility check for never-memoized buffers and a truthful health check in the bigfile lib
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/bigfile-nvim-013.md](../pm-specs/bigfile-nvim-013.md)

# Summary

Two small changes in `lua/beast/libs/bigfile/` plus a docs phase, one PR, one phase per PM change in shipping order: reorder and swap two calls in `is()` so buffers that can never be big are ruled out cheaper (P3), then make the health check list the big buffers and print the limit in the toast's unit through one exported size formatter (P1). Behavior of detection, notice and the switched-off features is unchanged.

---

# Context

## Problem

`is()` (`init.lua:55-70`) memoizes only named normal files. For every other buffer (unnamed, `nofile` scratch and plugin buffers) each `disabled()` call re-runs `config.enabled`, `nvim_buf_is_valid`, `nvim_buf_is_loaded`, `vim.bo[buf].buftype` and `nvim_buf_get_name`. Measured on 0.13.0: 387 ns per call, of which `vim.bo[buf].buftype` is 311 ns (`nvim_get_option_value` 124 ns, `nvim_buf_get_name` 20 ns). `health.lua:34-35` reports `bigfile.is(nvim_get_current_buf())` as "current buffer", which is always the `health://` buffer, and `health.lua:17` prints the limit as `config.size / (1024 * 1024)` while the toast prints decimal MB (`human()`, `init.lua:80-86`).

### Solution

`is()` tests the name first and reads `buftype` with `nvim_get_option_value`. `human()` becomes an exported `M.human(bytes)` used by the toast and by health; health prints the limit with it and lists the loaded big buffers (or "none"). Specs cover a named `nofile` buffer and the health text.

---

# Research

### Repo Search
- Searched for: `human(`, `buftype`, `nvim_buf_get_name` in the lib; callers of `disabled(` (`statuscolumn/init.lua:247`, `indent/init.lua:17`, `indent/scope/init.lua:37`, `scroll/init.lua:70`, `treesitter`, `lsp`, `git`, `breadcrumb`); the existing specs (`test/libs/bigfile/bigfile_spec.lua`, `guards_spec.lua`); the CODEMAP section (`docs/CODEMAP/libraries.md:765-785`).
- Found: `human()` is used only by `announce` (`init.lua:98`). The existing spec "is false for a non-file buffer" (`bigfile_spec.lua:81`) covers an unnamed scratch buffer; no spec covers a NAMED `nofile` buffer or the health module. The spec header (`bigfile_spec.lua:6-24`) already sets a small `size = 1000` and an `open(name, lines)` helper to reuse. `vim.bo[buf].x` is about 2.5x slower than `nvim_get_option_value` for reads (measured for `buftype`), a lead for the hot-path libs.
- Reuse opportunity: Yes: the spec setup and `open` helper; the `vim.health` stub pattern from `test/libs/searchcount/searchcount_spec.lua` (health describe).

### Built-in / Existing Lib Check
- Checked: `nvim_get_option_value`, `nvim_buf_get_name`, `nvim_list_bufs`, `nvim_buf_is_loaded` (all stable, no 0.13 change); micro-benchmarks listed in the proposals file.
- Found: all needed builtins exist and are the faster forms.
- Decision: **Use** the builtin API calls, **Reuse** the spec helpers, **Build** nothing new beyond exporting `human`.

---

# Architecture Changes

- Modified: `lua/beast/libs/bigfile/init.lua` - `is()` check order and option read (Phase 1); export `M.human` (Phase 2).
- Modified: `lua/beast/libs/bigfile/health.lua` - limit in the toast's unit, list big buffers (Phase 2).
- Modified: `test/libs/bigfile/bigfile_spec.lua` - a named `nofile` buffer spec (Phase 1), health specs (Phase 2).
- Modified: `docs/CODEMAP/libraries.md` - bigfile section (Phase 3).
- Modified: `nvim-0.13/TRACKER.md` - the `bigfile` row (Phase 3).

## Implementation Phases

## Phase 1: Cheaper eligibility check - PM Change 1 (P3)

1. **Reorder and swap two calls** (File: `lua/beast/libs/bigfile/init.lua`, `is()`)
   - Action: replace `if vim.bo[buf].buftype ~= "" or api.nvim_buf_get_name(buf) == "" then return false end` by `if api.nvim_buf_get_name(buf) == "" or api.nvim_get_option_value("buftype", { buf = buf }) ~= "" then return false end` (keep the `-- stylua: ignore` line style). Verdicts are still not memoized for these buffers (name and `buftype` can change later).
   - Why: unnamed buffers exit after about 20 ns instead of 311 ns; named special buffers read `buftype` in 124 ns instead of 311 ns.
   - Depends on: None
   - Risk: Low (both conditions return false; only the order and the accessor change)
2. **Cover the remaining branch** (File: `test/libs/bigfile/bigfile_spec.lua`)
   - Action: in `describe("is")`, add "is false for a named nofile buffer": create a scratch buffer, `nvim_buf_set_name(buf, "scratch://big")`, put a very long line (`string.rep("x", 5000)`), assert `Bigfile.is(buf) == false`. This is the branch the name-first order now reaches second (a named buffer whose `buftype` is not empty).
   - Why: existing "non-file buffer" spec only exits at the name check.
   - Depends on: Step 1
   - Risk: Low

Commits: `perf(bigfile): rule out unnamed and special buffers with the cheaper calls first`, `test(bigfile): cover a named nofile buffer`.

## Phase 2: Truthful health check - PM Change 2 (P1)

1. **Export the size formatter** (File: `lua/beast/libs/bigfile/init.lua`)
   - Action: turn the local `human` into `function M.human(bytes)` (same body, doc comment kept, in the section before `announce`), and have `announce` call `M.human`. No second copy.
   - Why: one formatter for the toast and health (refactor first, no duplication).
   - Depends on: None
   - Risk: Low
2. **Health: unit and big buffers** (File: `lua/beast/libs/bigfile/health.lua`)
   - Action: print `big when over %s, or average line over %d characters` with `bigfile.human(config.size)`. Replace the "current buffer" line by one `health.info("big buffers: ...")`: iterate `vim.api.nvim_list_bufs()`, keep loaded buffers with `bigfile.is(buf)`, format each as `fnamemodify(name, ":~:.") (human(getfsize(name)))` joined with ", ", or `none`.
   - Why: PM Change 2, scenarios 1-2 and 4.
   - Depends on: Step 1
   - Risk: Low (health only)
3. **Spec the health text** (File: `test/libs/bigfile/bigfile_spec.lua`)
   - Action: new describe "health" (reuses the spec's `setup` with `size = 1000` and `open` helper; stub `vim.health.start/ok/warn/info/error` in the child to record lines): (a) no big buffer: an info line `big buffers: none`; (b) after `open("big.txt", { string.rep("x", 2000) })`: an info line containing `big.txt` and the size from `Bigfile.human`; (c) the limit line uses `Bigfile.human(1000)` text, and with `enabled = false` the existing warn still appears and nothing else is reported.
   - Why: first coverage of the health module and of the unit fix.
   - Depends on: Step 2
   - Risk: Low

Commits: `refactor(bigfile): export the size formatter`, `fix(bigfile): health lists the big buffers and uses the toast's unit`, `test(bigfile): cover the health check`.

## Phase 3: Docs and tracker

1. **CODEMAP** (File: `docs/CODEMAP/libraries.md`, bigfile section ~765-785)
   - Action: in the `init.lua` line mention `human(bytes)`; in the `health.lua` line "lists the big buffers, limit in decimal MB". Do the edit with an anchored, asserted slice (check the slice is non-empty and short before replacing).
   - Why: keep the map true.
   - Depends on: Phase 2
   - Risk: Low
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: `bigfile` row: `done`, scope `bigfile-nvim-013 (#PR)`, Notes: deferred P2 (re-measure the size and line-length limits with the wezterm UX bench, a product choice); rejected with the measurements (`getfsize` beats `fs_stat` 734 vs 1461 ns; local option helpers beat `vim.wo[win][0]` 152 vs 548 ns; the memo tables beat `vim.b` 10 vs 253 ns and `:bd` keeps buffer variables; conceal-aware wrap, events, option `operation`: no match); lead: `vim.bo[buf].<opt>` reads cost about 300 ns against about 120 ns for `nvim_get_option_value` in hot-path libs (statuscolumn, scroll, indent, treesitter guards). PR number after the PR opens.
   - Why: the tracker ships with the work.
   - Depends on: Phase 2
   - Risk: Low

Commits: `docs(codemap): bigfile health and formatter`, `docs(nvim-0.13): mark the bigfile lib done`.

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/bigfile` after every phase (baseline 44; the end adds 1 + 3 specs). `make test-parallel` once before the PR (the guards in other libs call `disabled`). `stylua --check` on touched files.
- Bench: none exists. Verify the P3 gain with the same micro-benchmark used in the review (scratch script, not committed): unnamed buffer `disabled()` from about 387 ns to about 60 ns, named `nofile` from about 387 ns to about 200 ns; record the numbers in the dev spec's Completed section.
- Manual (PM scenarios) in `NVIM_APPNAME=BeastVim-bigfile-nvim-013 nvim`: open a 1.6 MB file (scenario 1: notice, then `:checkhealth beast.libs.bigfile` shows "over 1.6 MB" and the file), a small file (scenario 2: "none"), `enabled = false` (scenario 3), explorer beside a big file (scenario 4). A `termcast` recording of the after state can go in the PR description.

# Success Criteria

- [x] Big files detected, announced and handled exactly as before; all 44 existing specs pass.
- [x] Health shows the limit in the notice's unit and lists the open big buffers or "none".
- [x] Empty and plugin buffers answered faster with the same answer (micro-benchmark numbers recorded).
- [x] New specs pass (named `nofile` buffer, health); `make test-parallel` green; stylua clean.
- [x] CODEMAP section matches the code; tracker row `done` with P2 deferred, rejected items and the lead.

---

# Completed

2026-12-25. Phase 1 made the eligibility check cheaper for never-big buffers, Phase 2 made the health check truthful, Phase 3 updated the docs and tracker.

- `0d35aa4` docs(bigfile): add the nvim 0.13 upgrade specs
- `3be60e1` perf(bigfile): rule out unnamed and special buffers with the cheaper calls first
- `7426927` test(bigfile): cover a named nofile buffer
- `364dde0` refactor(bigfile): export the size formatter and the name-and-size description
- `f93522c` fix(bigfile): health lists the big buffers and uses the toast's unit
- `265c511` test(bigfile): cover the health check
- `481a948` docs(codemap): bigfile health and formatter
- `3f42291` docs(nvim-0.13): mark the bigfile lib done
- (Deviation from the spec text: besides `M.human`, a small `M.describe(buf)` ("name (size)") is exported so the notice and health share one format instead of duplicating it. The health describe has 4 specs, not 3.)

Verification: `make test TEST_FILE=test/libs/bigfile` 44 -> 49 passing (1 named nofile buffer, 4 health; the health specs fail on the old `health.lua`). `make test-parallel`: 2358 tests in 116 files pass. `stylua --check` clean. Micro-benchmark of `disabled()` (scratch, 1M calls, 0.13.0): unnamed buffer 357 -> 181 ns, named nofile buffer 352 -> 182 ns (about 2x; the spec estimated about 60 ns for unnamed, the rest is the config lookups and validity checks that stay). End to end on a 1.6 MB file: health prints "big when over 1.6 MB" and "big buffers: <file> (1.6 MB)". Code review: PASS.
