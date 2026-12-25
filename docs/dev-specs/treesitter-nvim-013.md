---
name: treesitter-nvim-013
description: Neovim 0.13 upgrade of the treesitter lib in eight phases - dead shims, diff pin, installer fs and downloads, Toast and Log, function options, get_captures for the sticky header
generated: 2026-12-24
---

> PM Spec: [docs/pm-specs/treesitter-nvim-013.md](../pm-specs/treesitter-nvim-013.md)

# Summary

One PR, eight small phases, in the PM spec's order. Phases 1 to 4 and 6 keep behavior identical; phase 5 changes the install message wording (Toast and Log); phase 7 swaps the sticky header's highlight replay to `vim.treesitter.get_captures` behind a golden parity test and a before/after bench. Proposals: P1 to P5 and P7 to P9 of `nvim-0.13/proposals/treesitter.md` (P6 deferred). 0.13 is the floor.

Scope 1 of 1 of the treesitter 0.13 upgrade, so no split-out specs.

---

# Context

## Problem

The lib has code that can never run on 0.13 (version fallbacks, an unreachable `diff` parser pin), notices outside Toast and Log, hand-rolled curl and filesystem code where 0.13 has builtins, `v:lua` option strings evaluated per line, and a sticky-header color replay built on private highlighter methods.

### Solution

The same lib with one path per behavior: builtin `vim.fs`, `vim.net.request`, function-valued `indentexpr`/`foldexpr`, `get_captures` for the header, Toast plus Log for install notices.

Baseline on 0.13.0 (before any change):
- `make test TEST_FILE=test/libs/treesitter`: 9/9 pass.
- `nvim --clean --headless -l scripts/bench-context.lua`: ContextGet 24.94 us, RenderNoChange 5.32 us, RenderFull 106.23 us, SingleRefresh 135.79 us, MultiWinTick 440.33 us (threshold 2000 us).
- `:checkhealth vim.deprecated` in the real config: empty.

---

# Research

## Repo Search
- Searched for: `vim.notify`, `Log.get`, `Toast(` in `lua/beast/libs/treesitter/`; `child_with_descendant`, `max_start_depth`, `hl_cache`, `vim.highlight`, `has("nvim-0.12")`; `fn.mkdir`, `fn.delete`; `foldexpr`, `indentexpr`; existing tests `test/libs/treesitter/*_spec.lua`, bench `scripts/bench-context.lua`; how other libs call `Toast` and `Log.get` (`explorer/init.lua:14`, `lua/beast/init.lua:43,89`).
- Found: three `vim.notify` (`init.lua:74`, `install.lua:270`, `install.lua:355`) and no logger; dead shims at `context/context.lua:44-61,97-98,105-107`, `context/render.lua:216-226,270`, `health.lua:9-13`; 5 `vim.fn.mkdir` and 9 `pcall(vim.fn.delete, ..., "rf")` in `install.lua`; option strings at `init.lua:124` (indentexpr) and `init.lua:158` (foldexpr, via `View.win.wo`); two existing specs (`context_fold_spec.lua`, `indent_spec.lua`) with a `h`/`t`/`n` harness and a vendored fixtures dir `test/libs/treesitter/fixtures`.
- Reuse opportunity: Yes. `Log.get(M.meta.name)` and the global `Toast(message, level, opts)`; the existing spec harness and fixtures.

## Built-in / Existing Lib Check
- Checked (0.13.0 runtime and probes): `vim.fs.mkdir` (since 0.13.0), `vim.fs.rm` (since 0.11), `vim.net.request` (`runtime/lua/vim/net.lua:163-172`: curl `--fail --location --retry 3`; a 404 calls back `err = "Request failed with status 404"` and leaves no file; 338 ms vs 307 ms median for curl by hand), Lua functions in "expr" options (`options.txt:439-464`; `==` calls it, `nvim_set_option_value` accepts it), `vim.treesitter.get_captures` (`treesitter.txt:987`), bundled `diff` parser (`news.txt` TREESITTER).
- Found: all apply. No public API to invalidate the query cache (the `runtimepath` touch stays); `vim.treesitter.indentexpr` is `nil`.
- Decision: **Use** the builtins above. **Reuse** Toast, Log and the spec harness. **Build** only the golden parity test and the failure-path test.

---

# Architecture Changes

- `lua/beast/libs/treesitter/context/context.lua` - modified: drop the `:parent()` fallback, the single-TSNode branch and stale comments (phase 1).
- `lua/beast/libs/treesitter/context/render.lua` - modified: drop the `get_hl` fallback and the `vim.highlight` operand (phase 1); replace `highlight_contexts` internals by `get_captures` (phase 7).
- `lua/beast/libs/treesitter/health.lua` - modified: 0.13 gate and message (phase 1).
- `lua/beast/libs/treesitter/parsers.lua` - modified: delete the `diff` entry (phase 2).
- `lua/beast/libs/treesitter/install.lua` - modified: `vim.fs.mkdir`/`vim.fs.rm`, empty query directory removal (phase 3); `vim.net.request` downloads (phase 4); Toast and Log (phase 5).
- `lua/beast/libs/treesitter/init.lua` - modified: Toast and Log for the install failure (phase 5); function-valued `indentexpr` and `foldexpr` (phase 6).
- `test/libs/treesitter/install_spec.lua` - new: failure path and downloads (phases 3 to 5).
- `test/libs/treesitter/options_spec.lua` - new: the options hold functions, survive `:e` (phase 6).
- `test/libs/treesitter/context_highlight_spec.lua` - new: golden extmark parity (phase 7).
- `docs/CODEMAP/libraries.md` - modified: treesitter section (phase 8).
- `nvim-0.13/TRACKER.md` - modified: treesitter row (phase 8).

---

# Implementation Phases

Each phase ends in its own commit (or small series), and `make test TEST_FILE=test/libs/treesitter` passes before the next one starts. Stylua formatting applies (`make lint` or the repo's formatter).

## Phase 1: Dead shims and health gate - PM Change 1 (P1)

1. **Sticky-header ancestors** (File: `lua/beast/libs/treesitter/context/context.lua`)
   - Action: in `get_parent_nodes` keep only the `child_with_descendant` descent (lines 44-61); in `context_range` take `nodes[#nodes]` directly (105-107); fix the comment at 97-98 (`max_start_depth` is a plain restriction on 0.13).
   - Why: the `:parent()` fallback, the 0.9 branch and the "ignored earlier" note cannot run on 0.13.
   - Depends on: None. Risk: Low.
2. **Highlight color lookup** (File: `lua/beast/libs/treesitter/context/render.lua`)
   - Action: `get_hl` becomes a direct `buf_query:get_hl_from_capture(capture)` (216-226); the priority default becomes `vim.hl.priorities.treesitter` (270).
   - Why: `hl_cache` fallback and the renamed `vim.highlight` are dead. This `get_hl` is removed again in phase 7; do it here only to keep phase 1 complete and independent.
   - Depends on: None. Risk: Low.
3. **Health gate** (File: `lua/beast/libs/treesitter/health.lua`)
   - Action: `has("nvim-0.13")` and message "Neovim >= 0.13" (9-13).
   - Depends on: None. Risk: Low.

Verify: tests 9/9, `bench-context` not above the baseline by more than noise, `:checkhealth beast.libs.treesitter` shows "OK Neovim >= 0.13".

## Phase 2: Drop the `diff` parser pin - PM Change 2 (P2)

1. **Remove the entry** (File: `lua/beast/libs/treesitter/parsers.lua`)
   - Action: delete the `diff` table (`:184-187`).
   - Why: 0.13 bundles the parser; `ensure_parser` returns early when a parser exists.
   - Depends on: None. Risk: Low.

Verify: in the real config `vim.treesitter.language.inspect("diff")` succeeds, the finder diff preview and `git` preview still color, tests pass.

## Phase 3: Installer filesystem calls - PM Change 3 (P4, P5)

1. **`vim.fs.mkdir` / `vim.fs.rm`** (File: `lua/beast/libs/treesitter/install.lua`)
   - Action: replace the 5 `vim.fn.mkdir(p, "p")` by `vim.fs.mkdir(p, { parents = true })` and the 9 `pcall(vim.fn.delete, p, "rf")` by `vim.fs.rm(p, { recursive = true, force = true })`. Keep a `pcall` only where today's code deliberately ignores a failure during cleanup after a failed step.
   - Why: builtin Lua, errors are not hidden.
   - Depends on: None. Risk: Low.
2. **Remove an empty query directory** (File: `lua/beast/libs/treesitter/install.lua`)
   - Action: at the point where `ensure_queries` (and the `install_queries` completion) learn that nothing was written for `lang`, call `uv.fs_rmdir(query_dst)`; it fails harmlessly on a non-empty directory. One local helper shared by both sites (no duplication).
   - Why: a language with no upstream queries leaves an empty folder.
   - Depends on: Step 1. Risk: Low.
3. **Tests** (File: `test/libs/treesitter/install_spec.lua`, new)
   - Action: a spec with `XDG_DATA_HOME` pointing to a temp dir: after `ensure_queries("definitely_not_a_lang_xyz")` with downloads stubbed to fail, `queries/<lang>` does not exist; after a success it exists.
   - Depends on: Step 2. Risk: Low.

## Phase 4: Downloads through `vim.net.request` - PM Change 4 (P8)

1. **`download_query` and tarball** (File: `lua/beast/libs/treesitter/install.lua`)
   - Action: `download_query(url, target, on_done)` calls `vim.net.request(url, { outpath = target }, function(err) ... end)` and reports `on_done(not err)`; the stat-and-unlink block (80-90) goes away. The tarball step (`:274-286`) uses the same call (default retry 3 replaces `--retry 3`). `tar`, `tree-sitter generate` and `tree-sitter build` stay on `async_cmd`.
   - Why: builtin; same curl underneath; a failed request leaves no file (probe).
   - Depends on: Phase 3. Risk: Medium. Callbacks run in the main loop context of `vim.net.request`; keep the existing `vim.schedule` behavior for the callers (`on_done` is invoked from a scheduled function today).
2. **Tests** (File: `test/libs/treesitter/install_spec.lua`)
   - Action: stub `vim.net.request` in the child nvim: a success writes the file and `ensure_queries` reports `changed = true`; a failure calls back `"Request failed with status 404"` and reports `changed = false` with no file left.
   - Depends on: Step 1. Risk: Low.

Verify: a real install in a scratch config (`NVIM_APPNAME=BeastVim-nvim013-treesitter`, empty data dir): open a Lua file, the parser and queries download, colors appear (PM scenario 1).

## Phase 5: Toast and Log for install notices - PM Change 5 (P3)

1. **Logger and notices** (Files: `lua/beast/libs/treesitter/install.lua`, `lua/beast/libs/treesitter/init.lua`)
   - Action: `local log = Log.get("treesitter")` at the top of each module (main thread, per `DEVELOPMENT.md`). `install.lua:270` becomes `Toast("Installing <lang> parser...", vim.log.levels.INFO)` plus `log.info("parser installing", { name = lang })`; `:355` becomes `Toast("Parser installed: <lang>", INFO)` plus `log.info("parser installed", { name = lang })`. In `init.lua:74` the failure becomes `log.error("parser install failed", { name = lang, err = err })` (a plain statement, not `return log.error(...)`) and a short `Toast("Failed to install parser for '<lang>'", vim.log.levels.WARN)`. `installing[lang] = nil` stays first so a later open retries.
   - Why: project rules (Toast for notices, Log with a constant message and the whole `err` in the context).
   - Depends on: Phase 4. Risk: Low. The Toast text is a user-visible change; the three moments and levels stay.
2. **Tests** (File: `test/libs/treesitter/install_spec.lua`)
   - Action: stub `vim.net.request` to fail; call `Treesitter.ensure_parser("lua_fake")`; assert one warning toast (stub `_G.Toast`), no `vim.notify`, one error entry in the log (use the helper pattern in `test/log/levels_spec.lua`), and that a second `ensure_parser` call retries.
   - Depends on: Step 1. Risk: Medium (log assertion harness).

Verify: PM scenarios 1 and 2 by hand (force a failure with an unreachable URL: temporarily point `parsers.lua` at a bad repo in the scratch config), and `BEAST_LOG=treesitter=info` shows the entries.

## Phase 6: Function-valued `indentexpr` and `foldexpr` - PM Change 6 (P7)

1. **Assign functions** (File: `lua/beast/libs/treesitter/init.lua`)
   - Action: `apply_indentexpr` sets `vim.bo[buf].indentexpr = require("beast.libs.treesitter.indent").indentexpr` (`:124`); the fold branch sets `View.win.wo(win, "foldexpr", vim.treesitter.foldexpr)` (`:158`). `View.win.wo` uses `nvim_set_option_value`, which accepts functions (probe).
   - Why: measured 0.1 ms vs 0.4 to 0.8 ms (930-line `gg=G`) and 0.2 ms vs 0.5 to 1.4 ms (fold, 744 lines x 5 passes); builtin; no `v:lua` lookup per line.
   - Depends on: None. Risk: Low. `:set indentexpr?` now prints `<Lua ...>`.
2. **Tests** (File: `test/libs/treesitter/options_spec.lua`, new)
   - Action: in a Lua buffer after `start_buf`, `type(vim.bo.indentexpr) == "function"` and `type(vim.wo.foldexpr) == "function"` (when `fold.enable`); after `:e` re-fires FileType both are still functions; `==` on a mis-indented line gives the same result as the existing `indent_spec` expectations.
   - Depends on: Step 1. Risk: Low.

Verify: `scripts/bench-indent-scope.lua` is unrelated; run `nvim --clean --headless -l` the probe from the proposals file again with the real module and record the timing in the PR.

## Phase 7: Sticky header highlights via `get_captures` - PM Change 7 (P9)

1. **Golden snapshot from the OLD code first** (File: `test/libs/treesitter/context_highlight_spec.lua`, new)
   - Action: before touching `render.lua`, add a spec that builds a sticky header for three fixtures (a Lua function with a nested `if`, a Markdown file with a fenced Lua block, a TSX component) and reads back the float buffer's extmarks in the header namespace as `{ row, col, end_row, end_col, hl_group (name), priority, conceal }` sorted by row, col, priority. Capture the output once with the current implementation and commit it as the golden table in the spec. Skip a fixture with `t.pending` if its parser or query is unavailable (same pattern as `context_fold_spec.lua`). Also one case with no treesitter highlighter (syntax fallback): the float gets the source `filetype`.
   - Why: P9's only real risk is a visible difference; this proves sameness.
   - Depends on: None. Risk: Medium. Passes on the old code.
2. **Swap the implementation** (File: `lua/beast/libs/treesitter/context/render.lua`)
   - Action: in `highlight_contexts` keep the `highlighter.active[bufnr]` check and the syntax fallback; for each context range call `vim.treesitter.get_captures(bufnr, start_row, end_row + 1)`, skip captures that start before `start_row`, clip captures that end past `(end_row, end_col)` exactly as the current `is_after` logic does, and add the extmark with `hl_group = "@" .. cap.capture .. "." .. cap.lang`, `priority = (tonumber(cap.metadata.priority) or vim.hl.priorities.treesitter) + pri_offset`, `conceal` from `cap.metadata` as today. Remove the private calls, `get_hl` and the `buf_highlighter.tree:for_each_tree` walk.
   - Why: public API instead of private highlighter internals (user decision, accepting about 5 us per range).
   - Depends on: Step 1. Risk: Medium. Per-capture priority offset order must equal today's (the golden test checks it).
3. **Bench before and after** (File: `scripts/bench-context.lua`, no change)
   - Action: run `nvim --clean --headless -l scripts/bench-context.lua` three times before step 2 and three times after; record medians in the PR. Pass: all numbers below the 2000 us threshold and RenderFull within about 10 percent of 106 us; anything beyond goes back to the user.
   - Depends on: Step 2. Risk: Low.

Verify: golden spec passes unchanged; PM scenarios 3 and 4 by hand (Lua, Markdown with a Lua block, TSX, and a no-parser file).

## Phase 8: Docs and tracker - PM Change 8

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, treesitter section `:606-625`)
   - Action: note downloads through `vim.net.request`, Toast and Log for install notices, function-valued `indentexpr`/`foldexpr`, header highlights via `get_captures`, and the new specs.
   - Depends on: Phases 1 to 7. Risk: Low.
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: treesitter row to `done`; Scopes `treesitter-nvim-013 (#PR)` (number once known); Notes: P6 deferred (async and off the main thread, no visible gain, adds disk state and an expiry rule); `c` and `lua` pins left (dead on 0.12 too); rejected items with reasons: `runtimepath` touch stays (no public cache invalidate), `vim.treesitter.indentexpr` is nil, `language.add` same behavior, incremental selection and `@noconceal` nothing to adopt; leads: `key` hint vocabulary (UNVERIFIED), `lsp/health.lua` still checks 0.12.
   - Depends on: Phase 7. Risk: Low.
3. **Cleanup after merge** (not in the PR)
   - Action: delete `nvim-0.13/proposals/treesitter.*` and its `.review/` state.

---

## Phase 9: Indent scans only the rows it depends on (added after review of the core design)

Found while reviewing the lib beyond the context float: `indent.lua` scanned the whole tree for `indents` captures on the first indent after every edit (cache keyed by the tree root id, invalidated by every edit): 213 us at 93 lines, 1.9 ms at 930, 10 ms at 4650.

1. **Ranged capture scan** (File: `lua/beast/libs/treesitter/indent.lua`)
   - Action: `get_captures(bufnr, root, lang, lnum)` scans rows `[min(lnum, prevnonblank(lnum)) - 1, lnum + 1)` (`iter_captures` also yields the ancestors that overlap them); in a tree with errors it scans the whole top-level node the line is in, because the walk reads the children of each ancestor there. The per-buffer cache (and its never-cleared state) is removed.
   - Verify: after an edit `get_indent` is 17 to 39 us at any size; 0 differing lines against the old implementation over about 66000 line checks (Lua, TSX, TypeScript, JavaScript, C, C++, Python, clean and 10 broken variants each, two seeds). A first version without the error widening differed on 78 C and 128 Python lines of broken code; the widening fixed it.
   - Trade-off: bulk re-indent (`gg=G` on 930 lines) goes from about 11 ms to about 17 ms.
2. **ERROR-node test** (File: `test/libs/treesitter/indent_errors_spec.lua`, fixtures `broken.c` and `queries/c/indents.scm`)
   - Action: 46 lines of C with a stray `(`; every line must indent like the whole-tree scan did (line 36: 12, not 8). The test fails with the widening removed.

## Phase 10: One `get_lang`

1. **Share it** (Files: `parsers.lua`, `init.lua`, `context/init.lua`): `get_lang(buf)` was copied in `init.lua` and `context/init.lua`; it now lives in `parsers.lua` and both call it.

## Phase 11: Log what `indentexpr` swallows

1. **Log the error** (File: `lua/beast/libs/treesitter/indent.lua`, test in `indent_spec.lua`): `M.indentexpr` returned -1 on any error with no trace. It now logs `indent failed` with the whole error, the line and the buffer (a failure path, not a hot path). The test forces an error and checks one entry.

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/treesitter` after every phase. New: `install_spec.lua` (phases 3 to 5), `options_spec.lua` (phase 6), `context_highlight_spec.lua` (phase 7). Existing 9 stay green throughout.
- Bench: `nvim --clean --headless -l scripts/bench-context.lua` after phases 1 and 7 (the hot paths: `get_parent_nodes`, `highlight_contexts`); baseline ContextGet 24.9 us, RenderFull 106.2 us, MultiWinTick 440.3 us.
- Manual (worktree, `NVIM_APPNAME=BeastVim-nvim013-treesitter nvim`): PM scenarios 1 and 2 (install and install failure, with `BEAST_LOG=treesitter=info`), scenarios 3 and 4 (header colors on Lua, Markdown, TSX, no-parser file), `:checkhealth beast.libs.treesitter`, `:checkhealth vim.deprecated`, and a look at `~/.local/share/<appname>/site/queries` for empty directories.

# Success Criteria

- [x] Existing 9 tests plus the new specs pass.
- [x] `:checkhealth beast.libs.treesitter` says Neovim >= 0.13 and has no new warnings; `:checkhealth vim.deprecated` empty.
- [x] Lua, Markdown-with-Lua-block and TSX look the same as before (golden test passes with the old-code snapshot).
- [x] A missing parser shows the two info toasts; a forced failure shows one warning toast and one log entry with the whole error; no `vim.notify` remains in the lib.
- [x] No empty `queries/<lang>` directory after opening a language with no upstream queries.
- [x] `indentexpr` and `foldexpr` are functions after `start_buf` and after `:e`.
- [x] Context bench: all numbers under 2000 us, RenderFull within about 10 percent of 106 us, results recorded in the PR.
- [x] Tracker row set to `done` in the same PR.


---

## Completed

2026-12-24. Phases 1 to 8: dead shims and health gate, `diff` pin dropped, `vim.fs` in the installer with empty query directories removed, downloads through `vim.net.request`, Toast and Log for install notices, function-valued `indentexpr` and `foldexpr`, sticky header highlights through `vim.treesitter.get_captures`, codemap and tracker.

- `b5c2f6e` docs(treesitter): add the nvim 0.13 pm and dev specs
- `adc15d1` refactor(treesitter): drop shims for versions older than 0.13
- `b0aab5f` refactor(treesitter): stop pinning the diff parser bundled in 0.13
- `6e11012` refactor(treesitter): use vim.fs in the installer and drop empty query dirs
- `b039700` test(treesitter): isolate the installer spec data dir
- `f41d5a5` refactor(treesitter): download queries and parsers with vim.net.request
- `16248c2` refactor(treesitter): route install notices through Toast and the error through Log
- `6f78bbf` refactor(treesitter): set indentexpr and foldexpr to Lua functions
- `a5adcfd` test(treesitter): pin the sticky header highlights before changing how they are read
- `df5fcf5` fix(bench): stub Log in the context bench now that the installer takes a logger
- `2042e1a` refactor(treesitter): read the sticky header highlights through vim.treesitter.get_captures
- `c1a6170` docs(treesitter): update the codemap and mark the lib done in the nvim 0.13 tracker

- `ecf6491` perf(treesitter): ask get_captures for the exact header range
- `bde8325` perf(treesitter): scan only the rows an indent depends on
- `54f5b3f` refactor(treesitter): share one get_lang between the lib and the context header
- `eea5c68` fix(treesitter): log the indent errors indentexpr swallows
- `24b0ad8` docs(treesitter): record phases 9 to 11 in the dev spec and codemap

Notes found while implementing:
- The golden table of `context_highlight_spec.lua` was captured from the old code and matches exactly for Lua and Markdown (including `#offset!` conceal ranges). In the tsx table the priority numbers are lower than the old ones: the old code gave helper captures starting with `_` (never drawn) a priority slot, the new code does not. The relative stacking order is unchanged.
- `get_captures` ignores `#offset!`, so `highlight_contexts` reads `metadata[id].range` itself (the Markdown golden proves it).
- `bench-context.lua` needed a `Log` stub once the installer took a logger (own commit).
- An empty 200 response to a query download is no longer rejected (the old code unlinked 0-byte files); raw.githubusercontent.com answers 404 for a missing file.

Verification: `make test TEST_FILE=test/libs/treesitter` 24/24 (9 before; phases 9 to 11 added `indent_errors_spec` and an indent failure test). `stylua --check lua test scripts` clean. A real install of the `gitignore` parser through the new downloader in a scratch data dir succeeded (parser and queries written, missing language left no folder).
Bench (`scripts/bench-context.lua`, median of 3, threshold 2000 us): before Phase 7 get 25.8 us, render_full 110.2 us, single 142.1 us, multiwin3 478.7 us. After Phase 7 get 26.9 us, render_full 115.8 us, single 148.2 us, multiwin3 453.2 us. RenderFull is about 5 percent above before, inside the 10 percent budget. A first version of the swap asked `get_captures` for whole rows through `end_row + 1`, which also fetched the next row when a header ends at column 0 (46 captures fetched, 29 used) and measured 155 us; passing exact `{row, col}` start and stop positions fixed it (`vim.treesitter.get_captures` itself costs about 0.1 us more per capture than the old loop, measured on 315 captures).
