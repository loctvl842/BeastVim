---
name: statusline-nvim-013
description: Statusline 0.13 review - escape % in fragment text, nvim_strwidth, vim.diagnostic.count, health floor 0.13, first engine specs
generated: 2026-12-24
---

> PM Spec: [docs/pm-specs/statusline-nvim-013.md](../pm-specs/statusline-nvim-013.md)

# Summary

Four small changes to `lua/beast/libs/statusline/`, one phase each, shipped in one PR: a 0.13 health floor, `nvim_strwidth` for text widths, `vim.diagnostic.count` for the project-wide count, and `%` escaping in `util.assemble` (a reproduced bug: branch `fix/100%x` makes the `%!` result illegal, E539, and Neovim resets 'statusline'). Phase 5 (added at the user's request) reuses the assembled text of event-cached components on every redraw. Phase 4 starts by adding the first engine specs against the current code, then the failing `%` spec, then the fix. A last phase updates docs and the tracker.

---

# Context

## Problem

`util.assemble` (`util.lua:68-87`) puts `frag.text` into the format string unescaped, so any `%` in a branch (`git_branch.lua:76-79`) or a commit author (`git_commit.lua:24`) is parsed as a statusline item (`options.txt:6454-6455`, `:6469-6470`). `diagnostics.lua:6-9` materializes every diagnostic to count four severities (3.69 ms at 10 000). `vim.fn.strdisplaywidth` (0.12 us) is used where `nvim_strwidth` (0.05 us) gives the same width (`init.lua:67`, `util.lua:13,36`). `health.lua:14` still gates on 0.10. The engine (assemble, truncate, cache) has no tests; only `git_branch` has (3 specs).

### Solution

After the change: `assemble` emits `%%` for every `%` in fragment text (widths are measured on the raw text, so the math is unchanged), diagnostics come from `vim.diagnostic.count(nil)`, widths from `nvim_strwidth`, health requires `nvim-0.13`, and `test/libs/statusline/` covers the engine.

Baseline (0.13.0): `make test TEST_FILE=test/libs/statusline` 3/3 pass; `nvim --clean --headless -l scripts/bench-statusline.lua` Beast 4.56 us/render (lualine 90.26 us).

---

# Research

### Repo Search
- Searched for: `strdisplaywidth`, `vim.diagnostic.get`, `nvim-0.10`, `%` handling in `lua/beast/libs/statusline`, other users of `statusline.util.assemble` (`grep -rn 'statusline.util\|assemble('`), existing statusline tests, the CODEMAP statusline section (`docs/CODEMAP/libraries.md:716-740`).
- Found: `strdisplaywidth` only at `init.lua:67`, `util.lua:13`, `util.lua:36`. `assemble` is called only by `init.lua:282-286` (three regions). No component emits a raw `%` item (the only `%` in component strings are the `git log --format` argument and Lua patterns). Tests: only `test/libs/statusline/git_branch_spec.lua`. No test of assemble, truncate or the cache.
- Reuse opportunity: Yes - the test harness (`h.clear`, `n.exec_lua`) and the `git_branch_spec` fixture style; the existing bench script.

### Built-in / Existing Lib Check
- Checked: `%%` (statusline docs), `nvim_strwidth` (`vim.api`), `vim.diagnostic.count`, `vim.diagnostic.status()`, `%0{}`, `%#(...%#)`, Lua-function 'statusline', `nvim__redraw`.
- Found: `%%`, `nvim_strwidth` and `vim.diagnostic.count` are documented builtins and verified by probe on 0.13.0 (see `nvim-0.13/proposals/statusline.md`). The others were rejected there with probes.
- Decision: **Use** the three builtins; **Build** only the new specs.

---

# Architecture Changes

- Modified: `lua/beast/libs/statusline/health.lua` - 0.13 floor.
- Modified: `lua/beast/libs/statusline/init.lua` - `nvim_strwidth` at line 67.
- Modified: `lua/beast/libs/statusline/util.lua` - `nvim_strwidth` at lines 13 and 36; `%` escaping in `assemble`; per-fragment-list text cache.
- Modified: `lua/beast/libs/statusline/hlgroup.lua` - `generation()` counter.
- Modified: `scripts/bench-statusline.lua` - fair bench against lualine, heirline, mini.statusline, windline (median of 9 runs).
- Modified: `lua/beast/libs/statusline/components/diagnostics.lua` - `vim.diagnostic.count`.
- Modified: `lua/beast/libs/statusline/components/init.lua` - drop the "Native % items pass through" doc line.
- New: `test/libs/statusline/diagnostics_spec.lua`, `test/libs/statusline/engine_spec.lua`.
- Modified: `docs/CODEMAP/libraries.md` (statusline section), `nvim-0.13/TRACKER.md` (statusline row).

## Implementation Phases

## Phase 1: Health floor 0.13 (PM change 1, P4)

1. **Raise the gate** (File: `lua/beast/libs/statusline/health.lua`)
   - Action: replace `vim.fn.has("nvim-0.10")` and both messages with `nvim-0.13` ("Neovim >= 0.13" ok, "Neovim 0.13+ required" error).
   - Why: matches the compat policy used by the other upgraded libs.
   - Depends on: None
   - Risk: Low
2. **Verify**: `NVIM_APPNAME=BeastVim nvim --headless +'checkhealth beast.libs.statusline' ...` or open `:checkhealth beast.libs.statusline` in tmux: line reads `Neovim >= 0.13`, no new warning.
- Commit: `refactor(statusline): require nvim 0.13 in the health check`

## Phase 2: `nvim_strwidth` (PM change 2, P3)

1. **Swap the width call** (Files: `lua/beast/libs/statusline/init.lua:67`, `util.lua:13`, `util.lua:36`)
   - Action: `vim.fn.strdisplaywidth(x)` becomes `vim.api.nvim_strwidth(x)`.
   - Why: 0.05 vs 0.12 us per call, same width for all text the bar emits (probe: ASCII, nerd-font icons, braille, CJK, combining marks equal; only a tab differs, and fragments have none).
   - Depends on: None
   - Risk: Low
2. **Bench**: run `nvim --clean --headless -l scripts/bench-statusline.lua` before (4.56 us) and after; no regression.
- Commit: `perf(statusline): measure fragment width with nvim_strwidth`

## Phase 3: `vim.diagnostic.count` (PM change 3, P2)

1. **Characterization spec first** (File: `test/libs/statusline/diagnostics_spec.lua`)
   - Action: in a child Nvim, set diagnostics of mixed severities in two buffers, call the component provider, assert the fragments (text, hl) for: all four levels, a subset (empty levels hidden, no trailing space on the last), none (`{}`). Run it against the current code: it must pass.
   - Why: pins the output before the swap.
   - Depends on: None
   - Risk: Low
2. **Use the builtin count** (File: `lua/beast/libs/statusline/components/diagnostics.lua`)
   - Action: `local counts = vim.diagnostic.count(nil)`; read `counts[sev.ERROR] or 0` etc.; remove the loop.
   - Why: about 15x less work per `DiagnosticChanged` at 10 000 diagnostics (probe: 3.69 ms to 0.25 ms), identical counts.
   - Depends on: step 1
   - Risk: Low
3. **Re-run the spec**: unchanged results.
- Commit: `perf(statusline): count diagnostics with vim.diagnostic.count`

## Phase 4: Escape `%` in fragment text (PM change 4, P1)

1. **Engine specs against the current code** (File: `test/libs/statusline/engine_spec.lua`)
   - Action: add specs that pass today: `assemble` wraps a fragment in `%#group#text%*` and joins components with the separator; an `hl`-less fragment is bare text; `truncate.fit` drops the lowest priority first and keeps region order; the cache gating (a component with `update` runs its provider once until its event fires, and `scope = "buffer"` keeps per-buffer results).
   - Why: the engine has no tests; lock behavior before touching `assemble`.
   - Depends on: None
   - Risk: Low
2. **Failing spec for the bug** (same file)
   - Action: (a) a fragment `fix/100%x` must come out of `assemble` as `fix/100%%x`, and `vim.api.nvim_eval_statusline(render(), {})` must not raise and must contain `fix/100%x`; (b) end to end through `git_branch`: a repo on branch `fix/100%x` (reuse the fixture idea from `git_branch_spec.lua`) renders without error; (c) a width check: `truncate.fit` input widths are measured on the raw text (a `%` fragment counts one cell). Run: (a) and (b) fail on the current code with E539.
   - Depends on: step 1
   - Risk: Low
3. **Escape in `assemble`** (File: `lua/beast/libs/statusline/util.lua`)
   - Action: for each fragment text, `if text:find("%", 1, true) then text = text:gsub("%%", "%%%%") end` before appending; add a short comment pointing at `:help 'statusline'` (`%%`). Do not touch `render()`'s own `%<`, `%#...#` and `%=` items.
   - Why: documented builtin escape; the fast-path `find` keeps the common case free.
   - Depends on: step 2
   - Risk: Medium (the one change that alters emitted strings; only for text with `%`)
4. **Doc line** (File: `lua/beast/libs/statusline/components/init.lua`)
   - Action: change the Fragment `text` field doc from "Native % items pass through" to "Literal text; `%` is escaped by the engine".
   - Depends on: step 3
   - Risk: Low
5. **Verify**: all statusline specs pass; bench shows no regression against 4.56 us (the fast path should not move it); E2E in tmux: `NVIM_APPNAME=BeastVim` in a repo on `fix/100%x` shows the full bar and the name (PM scenarios 1 to 4), plus `main` for scenario 3 (bar unchanged).
- Commits: `test(statusline): cover the engine`, then `fix(statusline): escape % in fragment text`

## Phase 5: Cache the assembled text per component (PM change 5, added at implementation, requested by the user)

Finding that motivated it: with a fair bench, Beast is about 10 to 16 us per `%!` evaluation, in the same band as heirline, mini.statusline and windline (the old "20x faster than lualine" was a mis-measurement of lualine, which rebuilds on events and evaluates a static string on redraw, 0.69 us). Per redraw Beast re-runs `hlgroup.ensure` (hash string per fragment) and re-concatenates every fragment even for components served from the event-gated cache.

1. **Spec first** (File: `test/libs/statusline/engine_spec.lua`): `assemble` of the same cached fragments table twice returns the identical string; after `hlgroup.clear_all()` (colorscheme change) the highlight groups are re-created on the next render (the group has its new color); a cache invalidation event (component `update`) produces the new text. Pass on current code (they describe behavior that must not change).
2. **Generation counter** (File: `lua/beast/libs/statusline/hlgroup.lua`): `M.generation()` incremented by `clear_all()`.
3. **Per-fragment-list text cache** (File: `lua/beast/libs/statusline/util.lua`): a weak-keyed table `fragments -> { gen, str }`; `assemble` uses the cached string when the generation matches, otherwise builds it (with the `%` escape and `hlgroup.ensure`) and stores it. Providers that run every redraw return a fresh table each time, so they naturally miss; event-gated (cached) components hit. No change to component specs or the public API.
4. **Optional, only if the bench shows it pays**: cache each list's total width the same way, avoid per-render item tables in `build_visible_items`.
5. **Bench**: Beast render before/after with the fixed bench (median of 9 runs), reported next to the other plugins. Risk: Medium (stale text or stale colors if invalidation is wrong): covered by step 1.
- Commit: `perf(statusline): reuse the assembled text of cached components`

## Phase 6: Compare against the best statusline plugins (added at implementation, requested by the user)

1. **Fix the Beast side of the bench** (File: `scripts/bench-statusline.lua`)
   - Action: the bench lists `C.filename`, which does not exist (the list silently stops at the `nil`), so Beast renders fewer components than the competitors. Use the real component set (mode, git_branch, git_commit, diagnostics, position, filetype, shiftwidth, encoding) and print the rendered text so the comparison is auditable.
   - Why: a fair comparison needs the same content on both sides.
   - Risk: Low
2. **Add the other plugins** (File: `scripts/bench-statusline.lua`, plugins shallow-cloned under `.deps/bench-plugins/`, git-ignored, never vendored)
   - Action: lualine (present locally), heirline (present locally), mini.statusline, windline: each configured with the same visible content (mode, branch, diagnostics, filetype, position, encoding) and measured the same way (`nvim_eval_statusline` of its `%!` expression, 3x1000 renders, warm). Report each result as µs/render plus the ratio, and note anything that cannot be made equivalent.
   - Risk: Low (bench only; skipped when a plugin is absent, like lualine today)
3. **Report**: record before/after numbers for Beast and the comparison table in the PR and in `docs/development/benchmarking.md` (statusline row).
- Commit: `test(statusline): fair bench against lualine, heirline, mini.statusline and windline`

## Phase 7: Docs and tracker

1. **CODEMAP** (File: `docs/CODEMAP/libraries.md`, statusline section): update the `util.lua` line to mention `%` escaping and the tests listing if the section carries one.
2. **Tracker** (File: `nvim-0.13/TRACKER.md`, statusline row): Status `done`, Scopes `statusline-nvim-013 (#PR)`, Notes: dropped P5 (SSH host badge: new feature, only useful over SSH); rejected: `%0{}`, `%#(...%#)`, group `%=`/`%<` (no groups), Lua-function 'statusline' (invalid type), global render function (0.19 us for a global), `nvim__redraw` (internal), `vim.fs` in git_branch, `vim.diagnostic.status()` (current buffer only, raw `%#` strings), `v:useractive`/`Iter:count`/`vim.pos`/`DirReadPost`/`filetype=directory`. Lead: `IGNORED_FILETYPES` lacks `beast-key-hint` and `beast-explorer-prompt`. Add the PR number once known.
   - Risk: Low
- Commit: `docs(statusline): update codemap and the 0.13 tracker`

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/statusline` after every phase (3 existing + new `diagnostics_spec`, `engine_spec`). `make test-parallel` once before the PR.
- Bench: `nvim --clean --headless -l scripts/bench-statusline.lua` (Phase 5 first fixes the Beast side of the bench, so re-take the baseline after that fix and compare phases against it) before Phase 2 and after Phases 2 and 4; threshold 1000 us hard, baseline 4.56 us.
- Lint/format: `stylua` on touched files (repo style).
- Manual (PM scenarios): in tmux with `NVIM_APPNAME=BeastVim-statusline-nvim-013`: scenario 1 (branch `fix/100%x`, then switch away), scenario 2 (commit author `Ana 100% Dev`), scenario 3 (branch `main`, bar identical), scenario 4 (narrow terminal, same parts dropped), and `:checkhealth beast.libs.statusline` shows `Neovim >= 0.13`.

# Success Criteria

- [x] Branch `fix/100%x`: the full custom bar stays and shows the name.
- [x] Author with `%` shows literally.
- [x] Ordinary branches render byte for byte as before.
- [x] Diagnostic counts, colors and hiding match before and after (spec).
- [x] `:checkhealth beast.libs.statusline` mentions 0.13, no new warnings.
- [x] Statusline tests pass; engine and diagnostics specs exist.
- [x] Bench: faster than the baseline taken with the fixed bench; comparison against lualine, heirline, mini.statusline and windline reported.
- [x] Tracker row `done` with the notes above; one worktree `BeastVim-statusline-nvim-013`, branch `feat/statusline-nvim-013`, one PR.

---

## Completed

2026-12-24. Phases in the order they shipped: fair bench first (so every later number is comparable), then health floor, `nvim_strwidth`, `vim.diagnostic.count`, engine specs and the `%` fix, the highlight-refresh spec, the render-speed phase (cached assembled text, `nvim_get_option_value` in the context), stylua, docs and tracker.

- `65b3683` test(statusline): fair bench against lualine, heirline, mini.statusline and windline (the old bench measured lualine without a window context and listed a component that does not exist)
- `0dd6c78` refactor(statusline): require nvim 0.13 in the health check
- `a672b28` perf(statusline): measure fragment width with nvim_strwidth
- `e45ce40` perf(statusline): count diagnostics with vim.diagnostic.count
- `6630714` test(statusline): cover the engine (the two `%` specs failed on the old code with E539, as intended)
- `7669038` fix(statusline): escape % in fragment text
- `b9f1ece` test(statusline): pin the highlight refresh of cached components
- `5faa454` perf(statusline): read buffer options with nvim_get_option_value
- `22407ce` perf(statusline): reuse the assembled text of cached components
- `6675ab4` style(statusline): format with stylua
- docs commit: CODEMAP, benchmarking.md, tracker

Verification: `make test-parallel` 2346 tests in 116 files pass (statusline: 14). End to end in tmux with `NVIM_APPNAME=BeastVim-statusline-nvim-013`: branch `fix/100%x` keeps the full bar, a live `git switch` updates it, `:colorscheme` re-colors it, author `Ana 100% Dev` shows literally. Bench (median of 9 runs of 1000, `nvim_eval_statusline`; machine noise is about +-1 us, so compare within one session): Beast about 9.2 us before the render changes (equivalent content) and about 6.3 to 8.4 us after; full component set about 9.4 before and 7.5 to 8.3 after. Same session, other plugins: heirline 9.9 to 13.8, mini.statusline 10.0 to 10.7, windline 5.9 to 8.0, lualine 34.6 to 39.5 rebuild-and-redraw (0.26 to 0.69 redraw only, it rebuilds on events). The earlier "20x faster than lualine" claim was a mis-measurement.
