---
name: mason-lsp-nvim-013
description: Mason and lsp libs on Neovim 0.13 - tests for mason, Toast and Log for both, 0.13 floor, replace-on-register and capabilities through vim.lsp.config('*')
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/mason-nvim-013.md](../pm-specs/mason-nvim-013.md) and [docs/pm-specs/lsp-nvim-013.md](../pm-specs/lsp-nvim-013.md)

# Summary

One dev spec for two small libs (`mason`, 133 lines; `lsp`, 741 lines), one worktree, one PR, nine phases. Mason first: tests, then Toast, then Log. Then lsp: 0.13 floor, Toast, Log, replace-on-register, and shared capabilities through `vim.lsp.config('*')`. Native root lookup (P7) is the separate spec `lsp-native-roots` and is not here. Proposals, file:line evidence and probe results: `nvim-0.13/proposals/mason-lsp.md` (approved).

Worktree: `git worktree add ~/.config/BeastVim-mason-lsp-nvim-013 -b feat/mason-lsp-nvim-013 origin/main` (test with `NVIM_APPNAME=BeastVim-mason-lsp-nvim-013 nvim`).

---

# Context

## Problem

`mason/init.lua` has no tests, uses `vim.notify` with a typed prefix (`:86,100`) and logs nothing. `lsp` also logs nothing, warns through `vim.notify` (`capabilities.lua:32`), checks for Neovim 0.11/0.12 in `health.lua:13-20`, merges on re-register (`init.lua:197`) and hand-builds a per-server capabilities snapshot plus a chained `before_init` (`init.lua:182-195`).

### Solution

Mason gets a spec with a stubbed registry, then Toast and `Log.get("mason")`. The lsp lib gets the same Toast and Log treatment, the floor change, `vim.lsp.config[name] = cfg` on register, and one `vim.lsp.config('*', { capabilities })` kept current by `Lsp.add_capabilities`, which removes the snapshot and `before_init` code from `register`.

---

# Research

## Repo Search
- Searched for: `Log.get`, `Toast(`, `vim.notify`, `before_init`, `capabilities`, `add_capabilities`, `first_client_seen`, `has("nvim-0.`, `beast.libs.mason`, `Mason.`, `Lsp.` callers, `test/helper.lua`, `test/libs/explorer/fixture.lua`, `scripts/bench-lsp.lua`, `DEVELOPMENT.md` logging convention.
- Found:
  - Mason is only reached through the `Mason` global (`lua/beast/init.lua:70`) and `ensure_package`; no caller inside this repo (extensions are external plugins).
  - `test/helper.lua:26-45` publishes a no-op `Log` stub (`get()` returns a shared logger). It does not publish `Toast`; explorer specs set `_G.Toast` themselves (`test/libs/explorer/fixture.lua:5,21-22` has a recorder that is callable and has `update`/`dismiss_id`).
  - `scripts/bench-lsp.lua:41` loads only `beast.libs.lsp.capabilities` in `nvim --clean`, with no `Log` global. The explorer bench got a no-op `Log` stub when its modules started taking a logger at load (docs/dev-specs/explorer-log-and-fs.md, Completed).
  - lsp tests that change: `init_spec.lua:79-131` (snapshot, `before_init` installed, late contributor via `before_init`, chaining) and `init_spec.lua:228-236` (mocks `vim.notify` for the late warning).
  - `vim.notify` is the notify lib's override (`notify/init.lua:27`); `Toast(message, level, opts)` (`toast/init.lua:50-52`).
  - Probes on 0.13.0 (from the proposals file): `vim.lsp.config.x = {...}` replaces and `= nil` errors; a server's own `before_init` replaces a `*` one but `capabilities` deep-merge across `*` and the server; `vim.lsp.config('*', ...)` merges across calls.
- Reuse opportunity: Yes. Stub `Log` from `test/helper.lua`, the `Toast` recorder pattern from `test/libs/explorer/fixture.lua`, `Log`/`Toast` as they are, the bench-stub precedent from explorer.

## Built-in / Existing Lib Check
- Checked: `vim.lsp.config` (`*`, assign), `vim.lsp.is_enabled`, `Log`, `Toast`, `vim.uv.hrtime`.
- Found: all needed pieces exist.
- Decision: **Use** `vim.lsp.config['name'] = cfg`, `vim.lsp.config('*', ...)`, `Log`, `Toast`. **Build** only the stubbed-registry mason spec, a small `sync_capabilities` helper, and the call sites.

---

# Architecture Changes

- `test/libs/mason/init_spec.lua` - new: stubbed `mason`/`mason-registry` in `package.loaded`, Toast recorder, Log recorder.
- `lua/beast/libs/mason/init.lua` - modified: Toast for the two warnings, `Log.get("mason")` lines.
- `lua/beast/libs/lsp/health.lua` - modified: one 0.13 check.
- `lua/beast/libs/lsp/init.lua` - modified: comments, `Log.get("lsp")`, `register` assigns config and stops building the snapshot/`before_init`, `sync_capabilities`, `add_capabilities` syncs.
- `lua/beast/libs/lsp/capabilities.lua` - modified: Toast and Log for the late-contributor warning.
- `lua/beast/libs/lsp/attach.lua` - modified: one log line at the big-buffer detach.
- `test/libs/lsp/init_spec.lua` - modified: Toast recorder instead of `vim.notify` mock, replace-on-register spec, capabilities specs replaced.
- `scripts/bench-lsp.lua` - modified: no-op `Log` stub (capabilities module takes a logger at load).
- `nvim-0.13/TRACKER.md` - modified: mason `done`, lsp `in progress`.
- `docs/CODEMAP/libraries.md` - modified only if the public API text changes (it should not).

---

## Implementation Phases

Each phase ends in its own commit (or series), and `make test TEST_FILE=test/libs/<lib>` passes before the next begins. Conventional commits, no co-author line from the repo rules beyond the one the harness adds.

## Phase 1: Mason tests - safety net first (PM mason Change 1, P3)
1. **Spec file** (File: `test/libs/mason/init_spec.lua`)
   - Action: before each, `h.clear()`, then in the child: stub `package.loaded["mason"] = {}` and `package.loaded["mason-registry"]` with a fake (`get_package`, `has_package`, `refresh(cb)`, `update(cb)`), fake packages (`is_installed`, `install(opts, cb)` that records and lets the test complete it), `_G.Toast` recorder, and `vim.notify` recorder (the current code still uses it in this phase).
   - Cases: all installed (callback runs, once, synchronously after `refresh` callback); one to install (callback waits, then runs after the install callback with `success=true`); same package from two calls (one `install`, both callbacks); unknown package (warning recorded, other names still processed, callback runs); failed install (warning with the error text, callback still runs); registry cache miss (`has_package` false first, `update` called once, then proceeds).
   - Why: pins today's behavior; `vim.schedule_wrap` callbacks need `vim.wait` in the child.
   - Depends on: None. Risk: Low (tests only).

## Phase 2: Mason warnings as Toast (PM mason Change 2, P4)
1. **Replace the two `vim.notify` calls** (File: `lua/beast/libs/mason/init.lua:86,100`)
   - Action: `Toast(string.format("Unknown package '%s'", name), "WARN", { title = "Mason" })` and `Toast(string.format("Failed to install '%s': %s", name, tostring(err)), "WARN", { title = "Mason" })`; drop the `[beast.mason]` prefix.
   - Why: project convention (notices via Toast).
   - Depends on: Phase 1. Risk: Low.
2. **Update the spec** (File: `test/libs/mason/init_spec.lua`): assert on the Toast recorder (message, level `"WARN"`, `title = "Mason"`), no `vim.notify` call.

## Phase 3: Mason log lines (PM mason Change 3, P5)
1. **Logger and lines** (File: `lua/beast/libs/mason/init.lua`)
   - Action: `local log = Log.get("mason")` at the top. INFO `install started` (`name`) just before `pkg:install`; INFO `install done` (`name`, `ms` from `vim.uv.hrtime()` delta) on success; ERROR `install failed` (`name`, `err` whole, not `tostring`-shortened) on failure, next to the Toast; WARN `package unknown` (`name`) in the unknown branch; WARN `registry reload forced` in the `any_missing` branch (`names` comma-joined). Nothing for an installed package. Plain statements, never `return log.x(...)`.
   - Why: DEVELOPMENT.md logging convention; all call sites run on the main thread (the install callback is `vim.schedule_wrap`ped, the registry callback too).
   - Depends on: Phase 2. Risk: Low.
2. **Specs** (File: `test/libs/mason/init_spec.lua`): replace `_G.Log.get` with a recorder before requiring the module (as the explorer log spec does) and assert entries and context keys, and that an already installed package logs nothing.

## Phase 4: lsp health expects 0.13 (PM lsp Change 1, P1)
1. **Health check** (File: `lua/beast/libs/lsp/health.lua:12-20`)
   - Action: `if vim.fn.has("nvim-0.13") == 1 then health.ok("Neovim >= 0.13") else health.error("Neovim 0.13+ required"); return end`.
   - Why: 0.13 floor for the repo.
   - Depends on: None. Risk: Low.
2. **Comments** (File: `lua/beast/libs/lsp/init.lua:3`, and the `:lsp stop (Neovim 0.12)` text in `unregister`): name 0.13 / drop the version.
3. **Spec**: the existing `:checkhealth runs cleanly` test stays; add a spec that the health output contains `Neovim >= 0.13`.

## Phase 5: lsp warning as Toast (PM lsp Change 2, P4)
1. **Toast** (File: `lua/beast/libs/lsp/capabilities.lua:31-37`): `Toast("...same words...", "WARN", { title = "LSP" })`, same text, same level.
2. **Tests** (File: `test/libs/lsp/init_spec.lua:228-236`): set `_G.Toast` to a counter recorder (count WARN) instead of mocking `vim.notify`. `:Beast lsp info` keeps `vim.notify` and its test.
   - Depends on: None. Risk: Low.

## Phase 6: lsp log lines (PM lsp Change 3, P5)
1. **Loggers** (Files: `lsp/init.lua`, `lsp/attach.lua`, `lsp/capabilities.lua`): `local log = Log.get("lsp")` at the top of each file that logs.
2. **Lines**:
   - `lsp/init.lua register`: DEBUG `server skipped` (`name`) in the `enabled() == false` branch; INFO `server registered` (`name`) after `vim.lsp.enable`. `unregister`: INFO `server unregistered` (`name`).
   - `lsp/attach.lua:164-168`: INFO `client detached, big buffer` (`name = client.name`, `buf = ev.buf`) before the scheduled detach.
   - `lsp/capabilities.lua add`: WARN `late capabilities contributor` next to the Toast.
   - Not logged: `capabilities.get`, root lookup, `skip_big_buffers`, LspAttach key binding (per attach hot path).
3. **Bench stub** (File: `scripts/bench-lsp.lua`): define a no-op `Log` before `require("beast.libs.lsp.capabilities")` (the module now takes a logger at load).
4. **Specs**: recorder for `_G.Log.get`; assert registered, skipped, unregistered, and the late warning line; the detach line through the existing bigfile-guard route if cheap, else by a direct call of the attach callback.
   - Depends on: Phase 5. Risk: Low-Medium (bench stub; the child `Log` stub in `test/helper.lua` already covers specs).

## Phase 7: register replaces the native config (PM lsp Change 4, P2)
1. **Assign instead of merge** (File: `lua/beast/libs/lsp/init.lua:197`): `vim.lsp.config[name] = lsp_cfg` in place of `vim.lsp.config(name, lsp_cfg)`.
   - Why: probe-verified replace semantics; the old merge made stale keys survive.
   - Depends on: Phase 6. Risk: Medium (public behavior: a second partial register no longer keeps the first's keys; no caller in this repo registers twice).
2. **Comments** (File: `lsp/init.lua:161-164` and `:203-208`): describe replace semantics; `unregister` still says the entry cannot be deleted (assigning `nil` errors on 0.13).
3. **Spec** (File: `test/libs/lsp/init_spec.lua`): register `fake_replace` with `filetypes = {"a"}` and `foo = 1`, register again with `cmd` only, assert `foo` and `filetypes` are gone and `cmd` is the second.

## Phase 8: capabilities through `vim.lsp.config('*')` (PM lsp Change 5, P6)
1. **`sync_capabilities`** (File: `lua/beast/libs/lsp/init.lua`)
   - Action: `local function sync_capabilities() vim.lsp.config("*", { capabilities = M.capabilities() }) end`; call it from `M.setup` and from `M.add_capabilities` (after `caps.add`), not from `capabilities.lua` (keeps the bench free of `vim.lsp.config`). `register` calls it once if `M.setup` has not run (module-level `synced` flag), so a register before setup still gets the shared capabilities.
   - Why: native global config; late contributors reach every server that starts after the add, same guarantee as today.
   - Depends on: Phase 7. Risk: Medium.
2. **Remove the snapshot and `before_init`** (File: `lua/beast/libs/lsp/init.lua:182-195`): delete the block. A caller's `before_init` and `capabilities` are passed through untouched; native merge combines a server's own `capabilities` with `*`.
3. **Specs** (File: `test/libs/lsp/init_spec.lua:79-131`): replace the four snapshot/before_init cases with: `vim.lsp.config("*").capabilities` contains a contributor after setup; a contributor added later is in `vim.lsp.config.fake_caps.capabilities` (resolved) without re-registering; a server's own `capabilities` merge with `*` (marker from both present); a caller's `before_init` is stored unchanged (`vim.lsp.config.fake_chain.before_init == fn`); the stored config passes the capabilities validator.
4. **Bench**: `nvim --clean --headless -l scripts/bench-lsp.lua` must stay near 167 us (the measured `get()` is unchanged).
   - Risk notes: a function contributor is evaluated at add time (documented in the `add_capabilities` comment); contributors that never call `add` after a change would be stale, none exist in this repo.

## Phase 9: Docs - tracker and codemap
1. **Tracker** (File: `nvim-0.13/TRACKER.md`): `mason` row `done`, scope `mason-lsp-nvim-013 (#PR)`, notes: 0.13 changes nothing for mason, items were project conventions and tests. `lsp` row `in progress`, scopes `mason-lsp-nvim-013 (#PR)` and `lsp-native-roots` (open), notes: dropped or kept-rejected proposals (foldtext, dynamic completion registration, `reuse_client`, `cmd` cwd, `attached_buffers`, the `registerCapability` wrapper, `Lsp.info` stays on `vim.notify`, mason registry dance), leads (`util/lsp.lua` `get_active_clients` guard, `treesitter/health.lua` still checks 0.12).
2. **Codemap** (File: `docs/CODEMAP/libraries.md`): update only if the lsp or mason descriptions changed (expected: no).
   - Delete `nvim-0.13/proposals/mason-lsp.*` only after the last scope (`lsp-native-roots`) merges, per the upgrade skill.

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/mason` and `make test TEST_FILE=test/libs/lsp` after each phase; `make test TEST_FILE=test/libs/bigfile` after Phase 8 (it starts clients with `root_markers`); full `make test` before the PR.
- Red first: in Phases 2, 3, 5, 6, 7, 8 run the new or changed spec against the old code once and see it fail.
- Bench: `nvim --clean --headless -l scripts/bench-lsp.lua`, baseline 167.33 us median (threshold 1000 us), after Phases 6 and 8.
- Lint: `stylua --check` on the touched files.
- Manual (PM scenarios): in the worktree config, headless run with the real Log: register a fake server twice (lsp scenario 3), contributor then server with own capabilities (scenario 4), late contributor Toast and log line (scenario 5), big file detach (scenario 6), `:checkhealth beast.libs.lsp`; mason scenarios by a stubbed registry run and `:Beast log mason` / `:Beast log lsp`. One real run: delete a Mason package, open a file of that language and watch install started and done in `:Beast log mason`.

# Success Criteria

- [x] `:Beast log mason` shows install started, done, unknown, failed and registry reload lines; nothing for installed packages
- [x] Unknown and failed packages are Toasts titled "Mason", no typed prefix
- [x] Mason specs cover installed, pending, duplicate, unknown, failed and cache-miss cases
- [x] lsp health expects 0.13; the late-contributor warning is a Toast titled "LSP"; `:Beast log lsp` shows registered, skipped, unregistered, detached and late lines and nothing on file open
- [x] Registering a server twice leaves only the second call's settings
- [x] A server with its own capabilities also receives contributors, a caller's `before_init` is untouched, a late contributor reaches servers started after it
- [x] mason and lsp tests pass, bigfile tests pass, `stylua --check` clean
- [x] lsp bench stays at about 167 us, no bench regression
- [x] Tracker rows updated in this PR

# Completed

2026-12-25. All nine phases done in `~/.config/BeastVim-mason-lsp-nvim-013` on `feat/mason-lsp-nvim-013`.

- Phases 1-3 mason: tests with a stubbed registry, Toast for the two warnings, `Log.get("mason")`. Phases 4-8 lsp: 0.13 health check, Toast for the late warning, `Log.get("lsp")` (plus a no-op `Log` in the bench), replace-on-register, capabilities through `vim.lsp.config('*')`. Phase 9: tracker and codemap.

Commits:
- `cd362fa` docs(mason,lsp): add the Neovim 0.13 upgrade specs
- `f4f2b40` test(mason): characterize ensure_package with a stubbed registry
- `7b02636` refactor(mason): show package problems as Toast
- `a6c0064` feat(mason): log package installs and failures through the shared Log
- `87ac096` refactor(lsp): require Neovim 0.13 in the health check
- `a349e7b` refactor(lsp): show the late contributor warning as Toast
- `daa4d2f` feat(lsp): log server registration, big-buffer detach and late contributors
- `a3bede2` fix(lsp): replace the earlier config when a server is registered again
- `897152e` refactor(lsp): share capabilities through vim.lsp.config('*')
- `6342bbf` docs(nvim-0.13): record the mason and lsp scopes in the tracker and codemap
- `fc143fc` docs(lsp): align capabilities comments with the shared config

Verification: mason 11 of 11, lsp 28 of 28, bigfile 49 of 49, full `make test-parallel` 2374 tests pass, `stylua --check lua test scripts` clean; lsp bench 151 to 250 us across runs (same checkout before the change: 186 to 250 us, machine noise, threshold 1000 us); real run with the real Log in the worktree config: second register replaced the settings, a late contributor reached the resolved config, the "LSP" Toast fired, `beast.log` had registered, late contributor and unregistered lines; code-reviewer: PASS WITH WARNINGS (comment on function contributors and one em dash fixed). Notes: an unknown mason package logs "registry reload forced" before "package unknown" (the reload runs first); the big-buffer detach log line has no dedicated assertion (the bigfile guard specs cover the path).
