---
name: finder-nvim-013
description: Neovim 0.13 upgrade of the finder lib in eight small phases: test reliability, 0.13 floor cleanups, project directory, cancellable auth check, Toast and central Log, helper adoption, window pinning, one-pass file preview
generated: 2026-12-22
---

> PM Spec: [docs/pm-specs/finder-nvim-013.md](../pm-specs/finder-nvim-013.md)

# Summary

One spec, one worktree and one PR for the 0.13 review of `lua/beast/libs/finder/`, with one phase per PM change (Changes 1 to 8). Nine proposals were reviewed and all adopted, with 0.13 as the floor for the lib; the rest of the review (P7, the `vim.async` request handles, PM Change 9) is its own later spec. Every phase keeps behavior unchanged except where the PM spec says otherwise (Changes 4, 5, 6 and 7), and every phase ends green on `make test-parallel` and the matcher bench before the next one starts. The evidence for each phase (0.13 references, `file:line`) is in `nvim-0.13/proposals/finder.md`, which is an untracked working file.

Work in a worktree: `git worktree add ~/.config/BeastVim-finder-nvim-013 -b feat/finder-nvim-013 origin/main` (check `git branch -r` before pushing), test it with `NVIM_APPNAME=BeastVim-finder-nvim-013 nvim`.

---

# Context

## Problem

Baseline on nvim 0.13.0: 1192 finder tests, 1191 pass; the one failure (`test/libs/finder/source_behavior_spec.lua:147`, live_grep "opens the selected match on Enter", expected row 9, got 3) passed 3 of 3 alone. The bench `scripts/bench-finder-matcher.lua` passes (full scan 18.0 ms against a limit of 80, subset 16.4 ms against 50). No runtime deprecation warnings.

What the review found in the code:
- Ctrl-C during the blocking auth check raises "interrupted" on 0.13 and nothing catches it (`source/gh/api.lua:72`, `source/gl/api.lua:192`, called from `source/live.lua:58`).
- Six `vim.notify` calls (the rest of the lib uses `Toast`), no logging at all, 74 `pcall` and a few hand-written dedupe loops.
- Fallbacks for versions older than 0.13 (`vim.uv or vim.loop` x6) and the `buffer` option key (x6, deprecated for `buf`).
- The picker's windows are not pinned, so `:only` closes them (verified by probe on 0.13.0).
- `item.cwd or vim.fn.getcwd()` at four places gives a second answer to "which project".

### Solution

After this change the finder needs 0.13, catches Ctrl-C and times out the auth check, reports problems as `Toast` and writes failures to the central `Log`, pins its windows, derives its fallback directory from `Util.root()`, uses `vim.list.unique`, `vim.npcall` and `vim.fs.slug` where they remove code, and previews a file from one string if that turns out simpler than the current loop.

---

# Research

### Repo Search
- Searched for: `vim.notify`, `getcwd`, `vim.uv or vim.loop`, `buffer =`, `pcall` (74 uses, each classified), `seen[` dedupe loops, `:wait(`, `nvim_open_win`, `vim.lsp`, `vim.iter`, `vim.list.`, `Log`, `Toast` across `lua/beast/libs/finder/`; `Log.get`, `:Beast log` in `lua/beast/log/` and the explorer; `finder` tests and helpers under `test/libs/finder/`.
- Found:
  - `Toast(message, level, { title = ... })` is already used in the lib (`action.lua:28, 135, 173`); `Log.get("<lib>")` is the shared logger (`lua/beast/log/init.lua:206`, explorer files `Log.get("explorer")`); the logging convention is in `DEVELOPMENT.md` ("Logging message convention": constant lowercase message, one flat context table, keys `err code ms n path src cmd`, never log in hot paths, never in a loop).
  - Finder specs run the code in a child nvim and record toasts in `_G.Toast` (`test/libs/finder/helpers/child/finder.lua:18-21`, `FH.get_toasts()` at `:277`). `Log` is a no-op stub in specs (`docs/development/testing.md`), so a spec that asserts a log entry must install its own recording `Log` in the child before requiring the module (the modules call `Log.get` at the top of the file).
  - The scripted `vim.system` fake lives in `test/libs/finder/helpers/child/gh.lua` (`wait` at `:143`) and `helpers/gl.lua`; tests of the real auth check are `gh_api_spec.lua:66-100` and `gl_api_spec.lua:35-42`; tests of `source.check()` through the source are `gh_source_spec.lua:132-160` and `gl_source_spec.lua:124-215`.
  - `item.cwd` is set by every file source (`files`, `buffers`, `live_grep`, `lsp`, git and forge file sources); the fallback is only reached by items without a file (issue grep, messages), so `getcwd()` there is effectively dead.
  - The picker opens five floats: input (`ui/input.lua:57`), list (`ui/list.lua:60`), preview (`ui/preview.lua:129`), backdrop (`ui/backdrop.lua:11`) and hint (`ui/hint.lua:71`).
  - `Util.root(opts?)` takes `{ buf }`, caches per buffer and falls back to `vim.uv.cwd()` (`lua/beast/util/root.lua:366-375`).
  - `serialize.fnv1a` also stores the `root_hash` in the index file (`engine/serialize.lua:106, 171`), so it must stay when `cache_path` moves to `vim.fs.slug`.
- Reuse opportunity: Yes. `Toast`, `Log`, `Util.root`, the existing `gh`/`gl` scripted `vim.system`, `FH.get_toasts`.

### Built-in / Existing Lib Check
- Checked: news.txt and deprecated.txt of 0.13.0, `:help SystemObj:wait()`, `vim.npcall()`, `vim.list.unique()`, `vim.fs.slug()`, `'winpinned'`, `nvim_buf_set_lines()` string form, `vim.log`; competitors (fzf-lua, snacks picker, fff) for 0.13 adoption.
- Found, verified by probe on 0.13.0: CTRL-C during `wait()` raises `interrupted` (tmux, real terminal); a float is closed by `:only` and survives with `winpinned`; `vim.fs.slug("/Users/x/my proj/a b")` returns `Users-x-my-proj-a-b-d1b131e4`; `nvim_buf_set_lines` with a string drops a trailing newline and keeps `\r`; `vim.list.unique(t, "file")` keeps items whose key is nil; `vim.npcall` returns the value or nil. Competitors adopt 0.13 APIs only behind aliases and fallbacks and show nothing new. Duplicate search on open was measured and does not occur.
- Decision: **Use** the built-ins above, **Reuse** `Toast`, `Log`, `Util.root` and the test helpers, **Build** nothing new. No new module is added.

---

# Architecture Changes

- `test/libs/finder/source_behavior_spec.lua` (and possibly `test/libs/finder/helpers/`): remove the race in the test (Phase 1).
- `lua/beast/libs/finder/matcher.lua`, `pipeline/stream.lua`, `source/files.lua`, `source/live_grep/init.lua`, `source/live_grep/engine/builder.lua`, `source/live_grep/engine/index.lua`: `vim.uv` instead of `vim.uv or vim.loop` (Phase 2).
- `lua/beast/libs/finder/autocmds.lua`, `ui/input.lua`, `keymaps.lua`: `buf` instead of `buffer` (Phase 2).
- `lua/beast/libs/finder/format.lua`, `match_hl.lua`: `Util.root()` instead of `vim.fn.getcwd()` (Phase 3).
- `lua/beast/libs/finder/source/gh/api.lua`, `source/gl/api.lua`, `source/live.lua`: catch CTRL-C, time out the check, a silent cancel (Phase 4).
- `lua/beast/libs/finder/pipeline/match.lua`, `source/files.lua`, `source/lsp.lua`, `source/live_grep/init.lua`: `Toast` instead of `vim.notify`; `source/live_grep/engine/index.lua`, `source/live.lua`, `source/gh/api.lua`, `source/gl/api.lua`, `source/live_grep/init.lua`, `source/colorscheme_swatches.lua`: `Log` entries (Phase 5).
- `lua/beast/libs/finder/chains.lua`, `source/live_grep/engine/extract.lua`, `source/live_grep/engine/bigram.lua`, `source/colorschemes.lua`: `vim.list.unique` (Phase 6).
- `lua/beast/libs/finder/source/gh/api.lua`, `source/gl/api.lua`, `source/live_grep/init.lua`, `source/colorscheme_swatches.lua`, `ui/preview.lua`, `source/help_tags.lua`: `vim.npcall` at 12 sites (Phase 6).
- `lua/beast/libs/finder/source/live_grep/engine/index.lua`: `cache_path` through `vim.fs.slug` (Phase 6).
- `lua/beast/libs/finder/ui/input.lua`, `ui/list.lua`, `ui/preview.lua`: `winpinned` (Phase 7).
- `lua/beast/libs/finder/ui/preview.lua`: file preview from one string (Phase 8).
- `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md`: docs (Phase 9).

## Implementation Phases

Each phase is its own commit series, and the verification block below runs after each one:

```sh
make test-parallel TEST_FILE=test/libs/finder      # the finder specs, one process per file (about a minute)
nvim --clean --headless -l scripts/bench-finder-matcher.lua   # PASS: full scan < 80 ms, subset < 50 ms
stylua --check lua test                            # CI lint job; run `stylua lua test` to fix
```

## Phase 1: Reliable tests - Change 1 (P5)
Goal: know whether the one failing test is a race before it can mask anything later.

1. **Reproduce** (File: none)
   - Action: run `make test-parallel TEST_FILE=test/libs/finder/source_behavior_spec.lua` 20 times, then the whole finder directory 5 times under load (several runs started together). Record failures.
   - Why: the baseline failure showed a 981789 ms duration for the test, which points at a clock jump (machine asleep), but `FH.settle` only waits for `finder.idle()` and the live_grep rows arrive through a render timer, so a pressed `<C-j>` can land before the rows exist.
   - Depends on: None
   - Risk: Low
2. **Fix the race if it reproduces** (File: `test/libs/finder/source_behavior_spec.lua` around `:100-150`)
   - Action: in the `before_each` of "live_grep: matches grouped under one header per file", after `F.type("x")` wait for the rows with `vim.wait(2000, function() return F.has_row("x again") end)` through a helper (a condition wait, as `docs/development/testing.md` asks), so the `<C-j>` of "opens the selected match on Enter" acts on a full list. If the cause is in `helpers/child/finder.lua` (`H.type` settles for 300 ms), fix it there so every spec benefits.
   - Why: tests must wait for a condition, not for a time.
   - Depends on: Step 1
   - Risk: Low
3. **Close as not a bug if it never reproduces** (File: none)
   - Action: if 20 isolated and 5 loaded full runs pass, note "clock jump, no change" in the PR and make no edit.
   - Depends on: Step 1
   - Risk: Low

## Phase 2: 0.13 floor cleanups - Change 2 (P2, P3)
Goal: remove the old-version fallbacks and the deprecated key; behavior unchanged.

1. **`vim.uv` directly** (Files: `lua/beast/libs/finder/matcher.lua:356`, `pipeline/stream.lua:6`, `source/files.lua:1`, `source/live_grep/init.lua:1`, `source/live_grep/engine/builder.lua:12`, `source/live_grep/engine/index.lua:19`)
   - Action: replace `vim.uv or vim.loop` by `vim.uv`. `builder.lua` and `scripts/build-finder-index.lua` run in the headless `nvim -l` child, where `vim.uv` exists as well.
   - Why: 0.13 is the floor; `vim.loop` is only the old name.
   - Depends on: None
   - Risk: Low
2. **`buf` instead of `buffer`** (Files: `autocmds.lua:40, 46, 53`, `ui/input.lua:110, 119`, `keymaps.lua:255`)
   - Action: rename the key in `nvim_create_autocmd` options and in the `vim.keymap.set` options table.
   - Why: deprecated.txt "DEPRECATED IN 0.13 > API" and "0.12 > LUA".
   - Depends on: None
   - Risk: Low

## Phase 3: One source for the project directory - Change 3 (P4)
Goal: the fallback directory comes from `Util.root()`, the same source `Filter` uses.

1. **Replace the four fallbacks** (Files: `format.lua:135, 147, 292`, `match_hl.lua:96`)
   - Action: `item.cwd or vim.fn.getcwd()` becomes `item.cwd or Util.root()`. Read it once per formatter call, not per row, where a loop would call it repeatedly (`match_hl.lua:96` is inside a per-item loop: hoist the `Util.root()` call above the loop).
   - Why: reviewer decision (round 1): `Util.root()` is the one source for the whole session; `getcwd()` follows `:bcd`/`:lcd` state, `Util.root()` follows the file's project and is cached per buffer.
   - Depends on: None
   - Risk: Low. Known caveat: `Util.root()` without `buf` still reads the current buffer when the row is drawn, so an async draw after switching buffers can differ from the picker's own `filter.cwd`. Items from every file source carry `cwd`, so the fallback is reached only by items without a file; if a test or the E2E shows a visible case, pass `filter.cwd` through `session.lua` instead and note it in the PR.
2. **Test** (File: `test/libs/finder/format_spec.lua`, `test/libs/finder/helpers/`)
   - Action: add a case: an item without `cwd`, `:lcd` to another directory, expect the path relative to `Util.root()` and not to the lcd folder.
   - Depends on: Step 1
   - Risk: Low

## Phase 4: Cancel and time-limit the auth check - Change 4 (P10)
Goal: Ctrl-C during the GitHub or GitLab check cancels quietly; a check that does not answer in 5 seconds says so.

1. **Catch the interrupt and time out** (Files: `source/gh/api.lua:72`, `source/gl/api.lua:192`)
   - Action: wrap `vim.system(...):wait(5000)` in `pcall`. On the error "interrupted" return `nil, nil` (cancelled, no reason). When the result code is 124 (timeout), return `nil, "GitHub did not answer in time"` / `nil, "GitLab did not answer in time"` (exact wording confirmed at the PM review). The existing "Run `gh auth login` first" path stays for a real non-zero code.
   - Why: on 0.13 CTRL-C raises instead of returning code 124 (news.txt LUA, `:help SystemObj:wait()`); the `gh` call has no timeout today.
   - Depends on: None
   - Risk: Medium (changes the `check` contract: a nil reason now means cancelled)
2. **Quiet cancel in the source** (File: `source/live.lua:58-66`)
   - Action: `source.check` only shows the Toast when `err` is not nil; with `found == nil` and `err == nil` it returns `false` silently. Update the `---@field check` annotation (`live.lua:10`).
   - Depends on: Step 1
   - Risk: Low
3. **Tests** (Files: `test/libs/finder/helpers/child/gh.lua`, `helpers/gl.lua`, `gh_api_spec.lua`, `gl_api_spec.lua`, `gh_source_spec.lua`, `gl_source_spec.lua`)
   - Action: let the scripted `wait` raise `"interrupted"` and return code 124 on request; assert `check()` returns no error on interrupt, the timeout message on 124, and that `source.check()` shows no toast on cancel and the toast on a reason.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 5: Toast and the central Log - Change 5 (P1, P13)
Goal: problems are toasts titled "Finder", and failures are written to the shared log.

1. **`Toast` instead of `vim.notify`** (Files: `pipeline/match.lua:106`, `source/files.lua:132`, `source/lsp.lua:52, 63, 125`, `source/live_grep/init.lua:274`)
   - Action: `Toast(msg, level, { title = "Finder" })`, without the `beast.finder` prefix; texts per the PM spec (confirmed at review): no language server supports the request, live grep needs ugrep or ripgrep, no file finder found, query has no source. Keep the existing `vim.schedule` wrappers.
   - Why: project convention (notices via Toast); the rest of the lib already does it.
   - Depends on: None
   - Risk: Low
2. **Log the silent failures and background work** (Files: `source/live_grep/engine/index.lua`, `source/live.lua`, `source/gh/api.lua`, `source/gl/api.lua`, `source/live_grep/init.lua`, `source/colorscheme_swatches.lua`)
   - Action: `local log = Log.get("finder")` at the top (main thread, once). Entries, constant lowercase messages with one flat context table, as `DEVELOPMENT.md` asks: `index build started` (`path`), `index ready` (`files`, `ms`), `index build failed` (`path`, `code`; at `index.lua:161` and a `spawn` failure at `:171`), `source check failed` (`src`, reason), `forge request failed` (`src`, `code`, `kind`), `json decode failed` (`src`). Call as plain statements (no `return log.warn(...)`). Never log inside the item loops or the per-keystroke path. Capture the index child's stderr (`stdio` at `index.lua:151`) so the failure entry can carry it as `err` (whole, not shortened); if that is more than a few lines, log only the exit code and say so in the PR.
   - Why: the finder has no trace of its failures; the explorer got the same in PR #16. The child (`scripts/build-finder-index.lua`, `engine/builder.lua`) has no `Log` global, so nothing in those files logs.
   - Depends on: Step 1 for the check-failure entry; Phase 4 for the `check` contract
   - Risk: Medium (touches several failure branches; keep each one to a single log call)
3. **Tests** (Files: `test/libs/finder/lsp_source_spec.lua`, `source_behavior_spec.lua` or a new `log_spec.lua`, `preflight_spec.lua`)
   - Action: assert toasts through `FH.get_toasts()` for the four messages (title and level, text); install a recording `Log` in the child before requiring a module and assert the entries for index failure, check failure and forge failure.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 6: Smaller helpers - Change 6 (P11, P12, P8)
Goal: remove hand-written dedupe, ok-checks and cache naming; behavior unchanged apart from the one-time index rebuild.

1. **`vim.list.unique`** (Files: `chains.lua:29-37`, `source/live_grep/engine/extract.lua:57-66`, `source/live_grep/engine/bigram.lua:47-55`, `source/colorschemes.lua:36-47`)
   - Action: build the full list, then `vim.list.unique`. `file_paths` first keeps only items with a file and maps them to paths, then `unique(paths)` (calling `unique(items, "file")` would keep items without a file). `extract.keys` collects all run keys then one `unique`; `bigram.keys_of` the same. `colorschemes.get` collects every `{ name, path, rank }` and calls `unique(found, "name")` (first of each name wins, same as today). Leave `source/help_tags.lua` and `source/lsp.lua` alone (they dedupe while streaming).
   - Why: removes the `seen` table at four sites; benchmark showed it is not slower (5000 ints: 34.2 vs 56.6 us).
   - Depends on: None
   - Risk: Low (check `bigram_spec.lua` and `engines_spec.lua`; `keys_of` runs per query)
2. **`vim.npcall` at 12 sites** (Files: `source/gh/api.lua:136, 166, 299, 385, 511`, `source/gl/api.lua:89, 124`, `source/live_grep/init.lua:182`, `source/colorscheme_swatches.lua:34, 87`, `ui/preview.lua:190`, `source/help_tags.lua:36`)
   - Action: `local ok, x = pcall(f, ...)` followed by `if not ok or type(x) ~= "table"` becomes `local x = vim.npcall(f, ...)` followed by `if type(x) ~= "table"`; the two file reads become `local content = vim.npcall(vim.fn.readfile, ...)` with `if content then`. Not changed: the two optional requires (`format.lua:18`, `search.lua:33`), the FFI/bit flags, the statement-form and boolean `pcall`s, and `source/lsp.lua:61` (needs the error text).
   - Why: one value, one test; list and reasons in the proposals file.
   - Depends on: Phase 5 (the same decode branches get a log entry)
   - Risk: Low
3. **`vim.fs.slug` for the index cache name** (File: `source/live_grep/engine/index.lua:57-65`)
   - Action: `cache_path` becomes `dir .. "/" .. vim.fs.slug(root, { maxlen = 100 }) .. ".idx"` (drop the `gsub`, the `"root"` fallback and the `fnv1a` call there; keep `serialize.fnv1a` for `root_hash`). Keep `vim.fn.mkdir(dir, "p")`. Do not delete the orphaned `<basename>-<hash>.idx` files (PM out of scope). Pick `maxlen` so a file name stays under 255 bytes with the `.idx` suffix.
   - Why: replaces hand-rolled naming; the name now comes from the whole path.
   - Depends on: None
   - Risk: Medium (every project's index is rebuilt once; check the first-open flow end to end)
4. **Tests** (Files: `test/libs/finder/bigram_spec.lua`, `engines_spec.lua`, `chain_*`/`source_contract_spec.lua`)
   - Action: add a case for `colorschemes` deduping by name (first wins) and for `file_paths` dropping items without a file; assert the cache file name is filesystem-safe for a path with spaces.
   - Depends on: Steps 1-3
   - Risk: Low

## Phase 7: Pin the finder windows - Change 7 (P9)
Goal: `:only` and `:fclose` cannot close the picker's windows.

1. **`winpinned` on the three windows** (Files: `ui/input.lua:57`, `ui/list.lua:60`, `ui/preview.lua:129`)
   - Action: after each `nvim_open_win`, `View.win.wo(win, "winpinned", true)` (same helper the neighbors use). Not the backdrop and the hint (the backdrop closing is harmless and the session closes it, the hint is transient); say so in a comment only if the choice is surprising.
   - Why: probe on 0.13.0 showed a float closed by `:only` and kept with `winpinned`.
   - Depends on: Phase 2 (floor)
   - Risk: Low (the session still closes its windows explicitly through `session:close`; `nvim_win_close` of a pinned window by id is allowed: "specifically targeted")
2. **Test** (File: `test/libs/finder/lifecycle_spec.lua`)
   - Action: open a picker, run `vim.cmd("only")` in the child, assert the three windows are valid; then `F.close()` and assert none is.
   - Depends on: Step 1
   - Risk: Low

## Phase 8: File preview from one string - Change 8 (P6)
Goal: replace the per-line read-and-clean loop if the replacement is simpler; otherwise drop the phase.

1. **Prototype** (File: `ui/preview.lua:186-228`)
   - Action: read at most `MAX_PREVIEW_BYTES` of the file with `vim.uv.fs_open/fs_fstat/fs_read` (the current limit is 3000 lines, which a line-count readfile gives for free; a byte limit is a behavior change on files with very long lines, so choose a generous cap and note it), return "(binary file)" when the text contains a NUL (this replaces the `pcall` of `nvim_buf_set_lines` that detects it today at `:211-220`), strip `\r` once with `gsub`, pass the string to `nvim_buf_set_lines`, then delete any line past `MAX_PREVIEW_LINES` through the buffer, and take `view.loaded_line_count` from `nvim_buf_line_count`. Run the `scratchpad` micro-benchmark again (old loop 204 us, string 142 us on a 526-line file).
   - Why: news.txt PERFORMANCE and API ("String instead of array-of-lines"); this is the only call site that splits only to hand lines over.
   - Depends on: Phase 2
   - Risk: Medium (3000-line cap, CRLF, binary and very long lines must all match the old behavior)
2. **Gate** (File: none)
   - Action: keep the change only if the new code is shorter and no harder to read than the loop it replaces, and the preview specs below pass; otherwise revert the phase and record "dropped: not simpler" in the tracker notes.
   - Depends on: Step 1
   - Risk: Low
3. **Tests** (File: a new `test/libs/finder/preview_spec.lua` if none covers file preview)
   - Action: normal file, file with CRLF, binary file (expects "(binary file)"), file with 10000 lines (expects 3000 shown), file with one 5 MB line (does not freeze, shows something sensible).
   - Depends on: Step 1
   - Risk: Low

## Phase 9: Docs and tracker (last)
Goal: documentation matches the code, and the tracker row ships with the PR.

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, finder section)
   - Action: note that the finder logs through `Log.get("finder")`, pins its windows, and takes its fallback directory from `Util.root()`; update the "Last updated" line if the codemap does.
   - Depends on: Phases 1-8
   - Risk: Low
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: set the finder row to `in progress` (the split-out spec is still open), Scopes `finder-nvim-013 (#PR)` and `finder-async-requests` (P7), and under Notes the proposals that were dropped or kept out with reasons: `nvim_buf_set_lines` string form kept to the file preview only (the diff and GitHub preview split because they parse); `vim.fs.slug` kept only for the index name; `vim.pos`/`vim.range`, `vim.net.request`, `vim.ui.img`, `DirReadPost` and the LSP `reuse_win`/'switchbuf' changes (no matching code); `Iter:count` (8x slower in `source.count`); `vim.ui.input` scope (belongs to the input lib); `vim.fn.systemlist` in `engine/builder.lua` (runs in the index child); duplicate search on open (measured, none). Put the PR number in once known. Do not edit any CHANGELOG.
   - Depends on: Phases 1-8
   - Risk: Low
3. **Cleanup after merge** (File: `nvim-0.13/proposals/finder.md`, `.html`, `.review/`)
   - Action: not part of the PR (untracked): delete them after the split-out spec is also merged, per the skill's Step 6.
   - Depends on: the split-out spec
   - Risk: Low

---

# Testing Strategy

- Headless tests: `make test-parallel TEST_FILE=test/libs/finder` after every phase, and the whole `make test-parallel` once at the end. New or changed specs: `source_behavior_spec.lua` (Phase 1), `format_spec.lua` (3), `gh_api_spec.lua`, `gl_api_spec.lua`, `gh_source_spec.lua`, `gl_source_spec.lua` plus the scripted-`wait` helpers (4), `lsp_source_spec.lua`, `preflight_spec.lua` and a log spec (5), `bigram_spec.lua`, `engines_spec.lua` (6), `lifecycle_spec.lua` (7), `preview_spec.lua` (8). Repeat the full finder run three times at the end to confirm the flaky test is settled.
- Bench: `nvim --clean --headless -l scripts/bench-finder-matcher.lua` after Phases 2 and 6 (`matcher.lua` and the `uv` line are touched) and at the end; PASS needs a full scan under 80 ms and a subset scan under 50 ms (baseline 18.0 and 16.4).
- Lint and types: `stylua --check lua test`, and the CI type check `lua-language-server --check . --checklevel=Warning` (command in `DEVELOPMENT.md`).
- Manual (tmux, `NVIM_APPNAME=BeastVim-finder-nvim-013`, one scenario each, from the PM spec):
  - Scenarios 1 to 3: GitHub and GitLab picker, press Ctrl-C right after the key (a `gh` wrapper that sleeps makes the window long enough), a `gh` that sleeps longer than 5 s, and a logged-out `gh`.
  - Scenarios 4 and 5: live grep without ugrep or rg on PATH; a project whose index build fails, then `:Beast log finder level=W`.
  - Scenario 6: first live grep in a project after the update shows the "bigram index ready" toast once.
  - Scenario 7: open the file picker, run `:only` from a mapping, expect the three windows to stay.
  - Scenario 8: preview a source file, a CRLF file, a binary and a 10000-line file.
- Per the user's standing instructions, look at the picker pixel by pixel in the manual pass (border, title, toast text) and fix anything off along the way.

# Success Criteria

From the PM spec:
- [x] Behavior unchanged for every picker: files, buffers, live grep, help, git, GitHub, GitLab, LSP results, colorschemes.
- [x] Ctrl-C while the GitHub or GitLab picker is opening shows nothing and opens nothing.
- [x] A GitHub or GitLab check that never answers gives up after 5 seconds with a toast.
- [x] The four problem messages are "Finder" toasts without the `beast.finder` prefix.
- [x] `:Beast log finder` shows the index build, a failed build, and a failed GitHub or GitLab request.
- [x] `:only` while a picker is open leaves its windows in place.
- [x] The first live grep after the update rebuilds the index once and is fast afterward.
- [x] The file preview matches the old one for source, Windows-line-ending, binary and very long files (Phase 8 dropped, preview unchanged).
- [x] The finder tests pass, including the live-grep "opens the selected match" test, on repeated full runs.
- [x] No bench regression: matcher full scan under 80 ms and subset under 50 ms.

Technical gates:
- [x] `stylua --check lua test` and the type check are clean.
- [x] No `vim.notify`, no `vim.loop`, no `buffer =` key, no `vim.fn.getcwd()` left in `lua/beast/libs/finder/` (grep).
- [x] No em dash in any file touched (project rule).
- [x] The tracker row is updated in the same PR.

---

## Completed

2026-12-22. Phases 1 to 9 done; Phase 1 needed no edit and Phase 8 was dropped by its own gate.

- Phase 1: the baseline failure did not reproduce in 27 runs (1 parallel full, 20 alone, 5 under load, 1 serial), so it was the clock jump of a sleeping machine. No code change.
- Phase 8: prototyped and dropped. It passed the five characterization tests but was 9 lines longer than the loop it replaced and needed a 1 MiB byte cap that changes what a very long-lined file shows.
- Phase 6: `vim.npcall` is used at 11 sites, not 12: the per-line `rg` JSON decode in `source/live_grep/init.lua` stays on `pcall` because `npcall` measured about 5% slower there (947 ns against 900 ns per line).
- Phase 5: only the entries in the commits below are logged (index build started/ready/failed/load failed/spawn failed, forge request failed, source check failed, LSP request params failed); decode failures are not.

Commits:

- `1b8e66e` docs(finder): add the Neovim 0.13 upgrade PM and dev spec
- `06af36c` refactor(finder): use vim.uv directly now that 0.13 is the floor
- `c21fb30` refactor(finder): use the buf key instead of the deprecated buffer key
- `ff7bfd5` fix(finder): take the fallback directory of a row from Util.root()
- `e4f6105` fix(finder): cancel the GitHub and GitLab login check on Ctrl-C and give up after 5 seconds
- `2df8613` fix(finder): open nothing and show no toast when the login check was cancelled
- `686151c` test(finder): cover Ctrl-C and the timeout of the login check
- `5670f9e` refactor(finder): report problems as Finder toasts instead of vim.notify
- `632eed5` test(finder): cover the Finder toast messages
- `7985571` feat(finder): log the index build, its failures and spawn errors
- `c6ea5ab` feat(finder): log failed GitHub and GitLab requests with their exit code and kind
- `70f5f08` feat(finder): log a failed login check and an LSP request that could not be built
- `0b3bc32` test(finder): cover the finder log entries
- `5a4667e` refactor(finder): dedupe lists with vim.list.unique instead of seen tables
- `b58a164` refactor(finder): use vim.npcall where a pcall only checks for failure
- `ca207b1` refactor(finder): name the grep index cache file with vim.fs.slug
- `d0d42cd` feat(finder): pin the input, list and preview windows so :only cannot close them
- `dffe547` test(finder): the picker windows survive :only
- `71b788c` test(finder): pin down what the file preview shows
- `6ccd8f1` test(finder): return a handle from the stub search in the log spec
- `bd822e6` docs(finder): update the codemap and the 0.13 tracker row
- `fb0c405` test(finder): assert more of the log, bigram and pinned-window cases

Verification on the last code commit: `make test-parallel` (all of `test/`) 2263 tests in 106 spec files pass; `make test-parallel TEST_FILE=test/libs/finder` 1219 tests in 52 spec files pass; `scripts/bench-finder-matcher.lua` PASS (full scan 17.9 ms against 80, subset 16.7 ms against 50, baseline 18.0 and 16.4); `stylua --check lua test` and the lua-language-server check are clean. Manual, in tmux with `NVIM_APPNAME=BeastVim-finder-nvim-013` and a `gh` that hangs: Ctrl-C during the GitHub login check cancels with no error, no message and no picker; left alone it shows the toast "GitHub did not answer in time" after 5 s and `:Beast log finder` shows the warning. One review pass (`code-reviewer`) found no blocking issues. A first full-finder run at the end of Phase 5 showed 3 unexplained failures under load that passed on rerun; not traced.
