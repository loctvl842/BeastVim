---
name: statuscolumn-nvim-013
description: 0.13 upgrade of the statuscolumn lib - per-redraw window state, per-row sign lookup, no line cache, clean command-line window
generated: 2026-12-27
---

> PM Spec: [docs/pm-specs/statuscolumn-nvim-013.md](../pm-specs/statuscolumn-nvim-013.md)

# Summary
Seven small changes to `beast.libs.statuscolumn` plus a docs phase, in the PM spec's order. The render path stops caching strings, reads window facts once per redraw and looks up signs only for drawn rows. The command-line window gets no gutter.

---

# Context

## Problem
The render path collects every sign extmark of the buffer on each redraw, reads the same buffer and window options on every line, and fills a string cache that has no hits. The 0.13 command-line window inherits the lib's gutter defaults.

### Solution
`cache.lua` holds one state table per window per `display_tick`: the window facts and a lazily filled `lnum -> signs` map. `render()` reads that table and builds the string. A `CmdwinEnter` autocmd clears the gutter options of the command-line window.

---

# Research

## Repo Search
- Searched for: `CmdwinEnter`, `win_gettype`, `number.format`, `signs.collect`, `statuscolumn.cache`, `ffi.cdef`, `Screen` specs, `peek`, `drop_lines`.
- Found: no existing command-line window handling (only a comment in `view/diff.lua:301`). `number`, `signs` and `cache` are used only by `init.lua` and `scripts/bench-statuscolumn.lua`. `cache.peek` has no caller. Specs use `test/helper.lua`, and `test/libs/indent/provider_spec.lua` shows the Screen pattern. `image/dimensions.lua` has its own `ffi.cdef`, with no `Error` type.
- Reuse opportunity: Yes. Test helper and Screen harness. No shared code to extract.

## Built-in / Existing Lib Check
- Checked: `nvim_get_option_value`, `nvim_buf_get_extmarks` with `type = "sign"` and a row range, `CmdwinEnter`, `win_gettype()`, `vim.wo[0][0]`, `vim.go`, and v0.13.0 sources for `Error`, `ErrorType`, `foldinfo_T`, `find_window_by_handle`.
- Found: all present. `ErrorType` is a C enum (int) starting at -1. A probe showed a split opened from the command-line window keeps normal gutter options when they were set with `vim.wo[0][0]`.
- Decision: **Use** the built-ins. Nothing new to build.

---

# Architecture Changes
- Modified: `lua/beast/libs/statuscolumn/init.lua` - render from per-window state, skip the command-line window in `setup()`, drop the buffer-wipe autocmd
- Modified: `lua/beast/libs/statuscolumn/cache.lua` - per-window state only
- Modified: `lua/beast/libs/statuscolumn/signs.lua` - namespace pattern, per-row lookup
- Modified: `lua/beast/libs/statuscolumn/number.lua` - reads facts from the state
- Modified: `lua/beast/libs/statuscolumn/ffi.lua` - real `Error` layout
- Modified: `lua/beast/libs/statuscolumn/config.lua` - `CmdwinEnter` window defaults
- Modified: `lua/beast/libs/statuscolumn/health.lua` - 0.13 gate, global option, bench wording
- Modified: `scripts/bench-statuscolumn.lua` - realistic namespace, no cache scenarios, many-signs scenario
- New: `test/libs/statuscolumn/health_spec.lua`, `signs_spec.lua`, `ffi_spec.lua`, `render_spec.lua`, `cmdwin_spec.lua`
- Modified: `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md`

Worktree and branch: `git worktree add ~/.config/BeastVim-nvim013-statuscolumn -b feat/statuscolumn-nvim-013`. The two PM spec files and two dev spec files are committed on that branch. `nvim-0.13/proposals/` stays untracked.

## Implementation Phases

## Phase 1: Health report (PM change 1)
1. **Failing spec** (File: test/libs/statuscolumn/health_spec.lua)
   - Action: run `:checkhealth beast.libs.statuscolumn` with a current float whose local 'statuscolumn' is empty; expect "Neovim >= 0.13" and "wired to render()"
   - Why: reproduces the false warning
   - Depends on: None
   - Risk: Low
2. **Fix** (File: lua/beast/libs/statuscolumn/health.lua)
   - Action: gate on `nvim-0.13`; read `vim.go.statuscolumn`
   - Why: match what `setup()` writes
   - Depends on: Step 1
   - Risk: Low

## Phase 2: Diagnostic namespace (PM change 2)
1. **Spec and fix** (Files: test/libs/statuscolumn/signs_spec.lua, lua/beast/libs/statuscolumn/signs.lua, scripts/bench-statuscolumn.lua)
   - Action: spec that `classify` returns "diagnostic" for the real namespace created by `vim.diagnostic.set`, with an empty highlight name; change the pattern to `%.diagnostic%.signs$`; give the bench namespace the same shape
   - Why: the old pattern never matches
   - Depends on: None
   - Risk: Low

## Phase 3: FFI declaration (PM change 3)
1. **Spec and fix** (Files: test/libs/statuscolumn/ffi_spec.lua, lua/beast/libs/statuscolumn/ffi.lua)
   - Action: declare `typedef struct { int type; char *msg; } BeastStcError;`, use it in the `find_window_by_handle` prototype, allocate one instance once. Spec: the type has the size of an int plus a pointer with padding (16 bytes on 64-bit), and `fold_info` with an invalid handle returns nil
   - Why: the empty struct is too small. A private name also keeps another plugin's `Error` declaration from failing our whole `cdef`
   - Depends on: None
   - Risk: Medium (FFI)

## Phase 4: Remove the line cache (PM change 4)
1. **Characterization spec first** (File: test/libs/statuscolumn/render_spec.lua)
   - Action: Screen snapshots of the gutter on unchanged code: diagnostic, unstaged and staged git marks, two marks on one line, open, closed and adjacent sibling folds, wrapped line, virtual lines, relativenumber, two windows on one buffer, ignored filetype, big file, a mark added and then removed
   - Why: proves "behavior unchanged" for phases 4 to 6
   - Depends on: None
   - Risk: Low
2. **Delete the cache** (Files: cache.lua, init.lua, health.lua, scripts/bench-statuscolumn.lua)
   - Action: remove `get_line`, `set_line`, `drop_lines`, `peek` and `line_cache`; remove `drop_buf` and the `BufWipeout`/`BufDelete` autocmd, whose only job was to invalidate cached strings (`bump_window` already rebuilds on a buffer or tick change); drop the bench `CacheHit` scenario and rename the others; reword the health bench
   - Why: no hits in real use
   - Depends on: Step 1
   - Risk: Low

## Phase 5: Window facts once per redraw (PM change 5)
1. **Move the reads into the state** (Files: cache.lua, init.lua, number.lua)
   - Action: when the state is created, store disabled (buffer flag, buftype, filetype), signs off (`Bigfile.disabled`), 'number', 'relativenumber' and 'numberwidth' through `nvim_get_option_value`; `number.format` takes the state instead of the window
   - Why: these are most of the per-line cost
   - Depends on: Phase 4
   - Risk: Medium
2. **Invalidation edges** (Files: cache.lua, init.lua)
   - Action: rebuild on every call when the tick is 0 (no FFI); clear all states in `setup()` so a new config applies at once
   - Why: without FFI the tick never moves
   - Depends on: Step 1
   - Risk: Low

## Phase 6: Signs per drawn row (PM change 6)
1. **Per-row lookup** (Files: signs.lua, init.lua, cache.lua)
   - Action: replace `collect(buf)` with a function that reads one row (`{lnum-1, 0}` to `{lnum-1, -1}`) and returns the winning sign per class with the same priority and tie rules; the state memoises it per `lnum`, including "no signs"; asked only for `virtnum == 0` and when signs are not off
   - Why: cost follows drawn rows, not marks in the file
   - Depends on: Phase 5
   - Risk: Medium
2. **Bench** (File: scripts/bench-statuscolumn.lua)
   - Action: add a 45-row redraw with 0 and with 5000 signs; print both
   - Why: the success criterion is about this case
   - Depends on: Step 1
   - Risk: Low

## Phase 7: Command-line window (PM change 7)
1. **Failing spec** (File: test/libs/statuscolumn/cmdwin_spec.lua)
   - Action: PM scenarios 1 to 4 with a Screen: `q:`, `q/`, `q?` show the text right after the leading char; a split on a file from the command-line window has the full gutter; `setup()` while it is open leaves it alone
   - Why: reproduces the gap as the user sees it
   - Depends on: None
   - Risk: Low
2. **Fix** (Files: config.lua, init.lua)
   - Action: in `methods.setup`, a `CmdwinEnter` autocmd in the `BeastStatuscolumnWindow` group sets `number = false`, `signcolumn = "no"`, `foldcolumn = "0"` with `vim.wo[0][0]`; the re-stamp loop in `init.lua` skips windows whose `win_gettype` is "command"
   - Why: the gap comes from the lib's defaults
   - Depends on: Step 1
   - Risk: Low

## Phase 8: Docs and tracker
1. **Codemap** (File: docs/CODEMAP/libraries.md)
   - Action: update the statuscolumn section: state per redraw, per-row signs, no line cache, command-line window, new bench numbers
   - Why: the current text describes the removed design
   - Depends on: Phases 1-7
   - Risk: Low
2. **Tracker** (File: nvim-0.13/TRACKER.md)
   - Action: set the statuscolumn row to `done`, scope `statuscolumn-nvim-013 (#PR)`, with the rejected items and the leads (fold click, `:edit <dir>` in explorer, `vim` queries over the bundled parser in treesitter)
   - Why: the tracker ships with the work
   - Depends on: Phases 1-7
   - Risk: Low

# Testing Strategy
- Headless tests: `make test TEST_FILE=test/libs/statuscolumn` after every phase; full `make test` once at the end. Also `test/libs/treesitter`, because the sticky header evaluates the statuscolumn.
- Bench: `nvim --clean --headless -l scripts/bench-statuscolumn.lua` after phases 4, 5 and 6, three runs each, compared with the baseline (1.69-1.86 us per line, 361-384 us per 200-line redraw).
- Lint: lua-language-server 3.19.2 and stylua, as in CI.
- Manual: `NVIM_APPNAME=BeastVim-nvim013-statuscolumn nvim` in tmux, PM scenarios 1 to 4, a file with diagnostics, staged and unstaged git changes and folds, and `:checkhealth beast.libs.statuscolumn`.

# Success Criteria
- [x] `q:`, `q/` and `q?` show the command right after the leading character
- [x] File windows look exactly as before, including diagnostics, git marks (staged and unstaged) and fold arrows
- [x] With 5000 signs, a 45-row redraw costs under 0.1 ms more than with none
- [x] Drawing one line is faster than on `main` (about 4.7 us)
- [x] A 200-line redraw is not slower than on `main` (about 940 us)
- [x] The health report asks for 0.13 and reports no false warning
- [x] All specs, lint and format pass

> Correction (2026-12-27, found during implementation): the "1.7 µs per line" and "0.37 ms per 200 lines" baselines came from a bench that rendered a buffer the lib ignores. With a bench that renders for real, `main` takes about 4.7 µs per line and 940 µs per 200 lines; this branch about 3.0 µs and 600 µs.

## Completed

2026-12-27. All eight phases shipped in PR #41.

- `032bf95` fix(statuscolumn): health checks Neovim 0.13 and the global statuscolumn
- `449e38d` fix(statuscolumn): health no longer expects an undefined highlight
- `edeb126` test(statuscolumn): cover the health report
- `9de96c6` fix(statuscolumn): match the real diagnostic sign namespace
- `37ffe76` test(statuscolumn): classify diagnostic signs by namespace
- `01e7260` fix(statuscolumn): declare the real layout of Neovim's Error in FFI
- `8c726a0` test(statuscolumn): cover the FFI declarations
- `328237b` test(statuscolumn): pin what the gutter shows
- `c0ab579` perf(statuscolumn): drop the line cache that never hit
- `5c0c06d` fix(statuscolumn): health bench measures a real line render
- `f7d5f30` test(statuscolumn): bench whole redraws of a buffer the lib really renders
- `365bef8` perf(statuscolumn): read window facts once per redraw
- `f2ff13b` perf(statuscolumn): look up signs only for drawn lines
- `c6e5673` fix(statuscolumn): no gutter in the command-line window
- `e8bd4a9` test(statuscolumn): cover the command-line window
- `bf302c6` fix(statuscolumn): health bench renders its own buffer
- `da8c237` test(statuscolumn): the health bench must render something
- `567bd04` docs(statuscolumn): say what a zero tick means now
- `5ed6575` fix(statuscolumn): number option changes drop the window state
- `8de84e6` test(statuscolumn): see a number option changed between redraws
- `e671d74` docs(statuscolumn): specs, codemap and tracker for the 0.13 upgrade
- `bb586c8` docs(statuscolumn): accurate notes on OptionSet and missing FFI
- `f32b2f7` docs(statuscolumn): correct codemap and success criteria wording
- `79c5d44` style(statuscolumn): plain hyphens in the changed lines
- `160017a` style(statuscolumn): stylua after the hyphen change

Verification: 25 statuscolumn and 49 bigfile specs pass, lua-language-server 3.19.2 and stylua clean. Whole redraws, main to branch: 4.7 to 3.0 us per line, 45 rows with 5000 signs 2300 to 175 us.
