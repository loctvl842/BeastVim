---
name: searchcount-nvim-013
description: Truthful health check, Util.debounce, and an on_win label instead of the deprecated on_line, for the searchcount lib
generated: 2026-12-24
---

> PM Spec: [docs/pm-specs/searchcount-nvim-013.md](../pm-specs/searchcount-nvim-013.md)

# Summary

Three small changes in `lua/beast/libs/searchcount/` plus a docs phase, one PR, one phase per PM change in shipping order: fix the health check (P2), replace the hand-rolled timer by `Util.debounce` (P3), then replace the deprecated `on_line` decoration callback by an ephemeral eol extmark set from `on_win` (P1), with render tests written first. User-visible behavior is unchanged.

---

# Context

## Problem

`health.lua:8-26` requires 0.10 and warns unless 'shortmess' has both `S` and `s`; in the real config (`ltToOCFcSI`) it always warns, and `s` would hide the wrap messages the `messages` lib turns into the "Search wrapped" toast (`options.txt:5910`, `5934`). `schedule_refresh` (`init.lua:162-176`) hand-rolls a `uv` timer (with a `vim.uv or vim.loop` shim) next to the shared `Util.debounce`. The label uses `on_line` (`init.lua:146`, `:186`), deprecated since 0.12 (`deprecated.txt:72`), and no spec renders it.

### Solution

`health.lua` checks 0.13, `S` set and `s` unset, each with its own warning. The refresh is one `Util.debounce`. The label is one ephemeral extmark set in `on_win`; `on_line`, `label_row` and `label_text` are gone. A Screen spec covers the label.

---

# Research

### Repo Search
- Searched for: `on_line`, `schedule_refresh`, `vim.uv or vim.loop`, `Util.debounce`, `shortmess` in `lua/`; the lib's callers (`statusline/components/search_count.lua`, `beast/init.lua`); `Screen` use in `test/libs/**`; the codemap section (`docs/CODEMAP/libraries.md:787-799`).
- Found: `Util.debounce` (`lua/beast/util/debounce.lua`) is the shared trailing-edge debouncer, used by indent, explorer and git, with the same schedule-on-main-loop semantics. `option.lua:133` appends only `cS` to 'shortmess'. `h.clear` publishes `Util` to specs (`test/helper.lua:49`). The existing specs "refreshes after the cursor moves and the debounce elapses" and "collapses a burst of moves into one refresh" cover the debounce. `test/libs/messages/router_spec.lua` shows the Screen pattern (`Screen.new`, `n.feed`). The probe of this review rendered the label with `on_line`, `on_range` and an `on_win` extmark alike on 0.13.0. The CODEMAP section is stale: it lists `is_wrap()` (does not exist) and omits `refresh()`.
- Reuse opportunity: Yes: `Util.debounce`, the Screen pattern of the messages spec.

### Built-in / Existing Lib Check
- Checked: `nvim_set_decoration_provider` (`api.txt:3457-3520`), 'shortmess' (`options.txt:5889-5945`), `searchcount()` (`vimfn.txt`, unchanged).
- Found: extmarks set in `on_win` are used (`api.txt:3473-3476`); `ephemeral` extmarks are for decoration providers. One caveat noted in the docs: removing or updating extmarks is not allowed in `on_line`/`on_range`; setting an ephemeral one in `on_win` is.
- Decision: **Use** the built-in `on_win` path, **Reuse** `Util.debounce` and the Screen pattern, **Build** nothing new.

---

# Architecture Changes

- Modified: `lua/beast/libs/searchcount/health.lua` - floor 0.13; check `S` set and `s` unset (Phase 1).
- Modified: `lua/beast/libs/searchcount/init.lua` - `Util.debounce` (Phase 2); `on_win` extmark, drop `on_line` and its two locals (Phase 3).
- Modified: `test/libs/searchcount/searchcount_spec.lua` - label render specs (Phase 3, written first); a health spec (Phase 1).
- Modified: `docs/CODEMAP/libraries.md` - searchcount section (Phase 4).
- Modified: `nvim-0.13/TRACKER.md` - the `searchcount` row (Phase 4).

## Implementation Phases

## Phase 1: Truthful health check - PM Change 1 (P2)

1. **Rewrite the checks** (File: `lua/beast/libs/searchcount/health.lua`)
   - Action: `has("nvim-0.13")` ("Neovim >= 0.13", otherwise the existing error with the 0.13 wording and return). Keep the `searchcount()` and Toast checks. Replace the combined shortmess check by two: `S` present (ok "Native [n/m] message is off (the counter shows it instead)", else warn "add S to 'shortmess'"), and `s` absent (ok "Wrap messages are on (they feed the Search wrapped notice)", else warn "remove s from 'shortmess': the Search wrapped notice cannot appear").
   - Why: PM scenarios 1-3; the combined check warns on a healthy setup.
   - Depends on: None
   - Risk: Low
2. **Spec the checks** (File: `test/libs/searchcount/searchcount_spec.lua`)
   - Action: new describe "health": stub `vim.health.start/ok/warn/error/info` in the child to record calls, set 'shortmess' to (a) `ltToOCFcS` -> no warn, (b) with `s` -> a warn mentioning `s`, (c) without `S` -> a warn mentioning `S`. Call `require("beast.libs.searchcount.health").check()`.
   - Why: first coverage of the health module.
   - Depends on: Step 1
   - Risk: Low

Commits: `fix(searchcount): stop the health check warning about a healthy shortmess`, `test(searchcount): cover the health check`.

## Phase 2: Shared debounce - PM Change 2 (P3)

1. **Use `Util.debounce`** (File: `lua/beast/libs/searchcount/init.lua`)
   - Action: replace `refresh_timer` and `schedule_refresh` (`init.lua:160-176`) by `local schedule_refresh = Util.debounce(DEBOUNCE_MS, function() M.refresh(api.nvim_get_current_win()); vim.cmd.redrawstatus() end)`, keeping the name so the four call sites (`setup` autocmds, CmdlineLeave, `on_key`) stay as they are. Create it lazily or at module level (module level is fine: `Util` is published before libs load; confirm in the spec run).
   - Why: one debounce implementation; drops the `vim.uv or vim.loop` shim.
   - Depends on: None
   - Risk: Low (callable object; `__call` makes `schedule_refresh()` identical at call sites, but `autocmd callback = schedule_refresh` passes the event table as an argument, which the debouncer would forward to `fn`; `fn` ignores arguments)

Commit: `refactor(searchcount): use Util.debounce for the delayed recount`.

## Phase 3: Label from `on_win` - PM Change 3 (P1)

1. **Render specs first** (File: `test/libs/searchcount/searchcount_spec.lua`)
   - Action: new describe "label" with a Screen (about 40x6, `cmdheight` 1): buffer `{ "local a", "x", "local z" }`, `setup()`, `/local`, cursor on the last match, wait for the debounced refresh, then expect the count text (`2/2`) after `local z` on that line only; another case: cursor on a non-match line shows no label; `:noh` removes it. Run against the CURRENT code first (they must pass), then keep green through the change.
   - Why: nothing tests the label today; the change is only safe with them.
   - Depends on: Phase 2
   - Risk: Medium (Screen timing: wait in the child with `vim.wait` for `get()`, then `screen:expect`)
2. **Switch the provider** (File: `lua/beast/libs/searchcount/init.lua`)
   - Action: in `on_win`, after the existing eligibility checks, set `api.nvim_buf_set_extmark(buf, NS, cursor[1] - 1, 0, { virt_text = { { "  " }, { " " .. result.text .. " ", "BeastSearchCountFloat" } }, virt_text_pos = "eol", ephemeral = true })`; delete `on_line`, `label_row`, `label_text`; register `{ on_win = on_win }`. Update the file header comment if it mentions `on_line`.
   - Why: `on_line` is deprecated; `on_win` extmarks are used (`api.txt:3473-3476`) and the probe rendered it.
   - Depends on: Step 1
   - Risk: Medium (decoration-provider behavior; mitigated by the render specs and a manual check; fallback is `on_range`)

Commits: `test(searchcount): render specs for the end-of-line label`, `refactor(searchcount): draw the label from on_win instead of the deprecated on_line`.

## Phase 4: Docs and tracker

1. **CODEMAP** (File: `docs/CODEMAP/libraries.md`, searchcount section ~787-799)
   - Action: replace the stale lines: `get(win)` returns the cached count, `refresh(win)` recomputes it, `format()`, `setup()` (`on_win` decoration provider, debounced autocmds, `on_key` Esc); drop `is_wrap()`.
   - Why: the section lists an API that does not exist.
   - Depends on: Phase 3
   - Risk: Low
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: `searchcount` row: `done`, scope `searchcount-nvim-013 (#PR)`, Notes: the rejected items (`vim.on_key`/getchar change, `searchcount()` unchanged, `on_range`, `vim.pos`/`Iter`/`vim.fs`, no bench) and the leads: `on_line` is still used in `finder/match_hl.lua:187` and `log/highlight.lua:64`. PR number added after the PR opens.
   - Why: the tracker ships with the work.
   - Depends on: Phase 3
   - Risk: Low

Commits: `docs(codemap): correct the searchcount section`, `docs(nvim-0.13): mark the searchcount lib done`.

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/searchcount` after every phase (baseline 18; the end adds the health and label specs). `make test-parallel` once before the PR. `stylua --check` on the touched files.
- Bench: none exists; no cost added (the label work moves from a per-row callback to one call per window redraw).
- Manual (PM scenarios) in `NVIM_APPNAME=BeastVim-searchcount-nvim-013 nvim`: `/word`, `n`, `N`, `:noh`, moving off a match, switching windows (label and pill as before); `:checkhealth beast.libs.searchcount` has no warning; scenarios 2 and 3 by changing 'shortmess' (covered by the health spec). A `termcast` recording of the label can go in the PR description.

# Success Criteria

- [x] No health warning on the real BeastVim setup; a wrong 'shortmess' gives a specific warning (spec covers all three cases).
- [x] Label and pill behave as before; the new render specs pass on the old and the new code.
- [x] No `on_line`, `label_row`, `label_text`, `refresh_timer` or `vim.uv or vim.loop` left in the lib.
- [x] `make test TEST_FILE=test/libs/searchcount` passes (18 plus new), `make test-parallel` green, stylua clean.
- [x] CODEMAP section matches the code; tracker row `done` with rejected items and leads.

---

# Completed

2026-12-24. Phase 1 made the health check truthful, Phase 2 moved the recount to `Util.debounce`, Phase 3 draws the label from `on_win`, Phase 4 fixed the CODEMAP and the tracker.

- `870c0af` docs(searchcount): add the nvim 0.13 upgrade specs
- `dee9915` fix(searchcount): stop the health check warning about a healthy shortmess
- `d3e44d0` test(searchcount): cover the health check
- `331d599` refactor(searchcount): use Util.debounce for the delayed recount
- `47812e6` test(searchcount): render specs for the end-of-line label
- `d83224a` refactor(searchcount): draw the label from on_win instead of the deprecated on_line
- `2b47d8d` docs(codemap): correct the searchcount section
- `bbf8079` docs(nvim-0.13): mark the searchcount lib done
- (Deviation from the spec text: the debouncer is a callable table, which `nvim_create_autocmd` rejects as `callback`, so the autocmd gets a one-line wrapper function. The label specs needed `redraw!` because a plain redraw skips an unchanged window and the provider does not run.)

Verification: `make test TEST_FILE=test/libs/searchcount` 18 -> 25 passing (3 health specs, 4 label specs; the label specs pass on the old and the new code). `make test-parallel`: 2342 tests in 114 files pass. `stylua --check` clean. No bench exists for the lib. Code review: PASS (label specs mutation-tested).
