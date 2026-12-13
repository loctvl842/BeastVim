---
name: packer-logging
description: Packer takes a Log logger and records its setup summary, install failures, every caught error and (at debug) every real load, without changing any toast
generated: 2026-12-13
---

> PM Spec: [docs/pm-specs/packer-logging.md](../pm-specs/packer-logging.md)

# Summary
Packer becomes the first lib to use `Log`. It takes one `Log.get("packer")` logger per module, writes one `setup done` line per start, one entry per failure episode (whole `err`), and one debug line per real load. Existing toasts and `vim.notify` calls stay untouched. One prerequisite: `Log.setup` must run before packer is required, which is not the case today.

---

# Context

## Problem
Packer catches and swallows many failures (init, config, build, lib setup, early colorscheme, PackChanged, UI actions) and reports them only as a short-lived toast or message, some not at all (`pcall(vim.cmd.colorscheme)`, corrupt or unwritable `packer-failures.json`). Nothing records lazy-load triggers or install skips. `Log` now exists but no lib calls it, and packer cannot call it yet: `lua/beast/init.lua` does `require("beast.libs.packer")` (line 43) long before `Log.setup` (line 78), and `Log.get` before `setup` errors (`config` has no `cfg` yet).

### Solution
`Log` is set up first in `beast.setup`, so packer gets `local log = Log.get("packer")` at the top of each module. Each catch site gets one `log.<level>(fixed message, ctx)` call next to the existing toast. A `setup done` summary closes `packer.setup`. Lazy loads write debug lines from the two functions every trigger funnels through (`state.load`, `do_load` in `packer.lazy`). The test helper publishes a working `Log` so packer modules load in specs.

---

# Research

### Repo Search
- Searched for: `Log.get`, `Log.` in `lua/`, `test/`, `scripts/`; every `vim.notify`, `Toast`, `pcall`, `xpcall`, `error(` in `lua/beast/libs/packer/**`; where `packer` and `Log` are required in `lua/beast/init.lua`; log spec helpers; packer specs.
- Found: no lib calls `Log.get` yet (only `log/health.lua`). Packer has ~30 notify/Toast sites and ~12 pcall sites, listed in the phases below. `require("beast.libs.packer")` is at `lua/beast/init.lua:43`, `Log.setup` at `:78`. `Log.get` before `Log.setup` reads `cfg.levels` of an unset `cfg`. `test/helper.lua` publishes `Util/Theme/Git/View`, not `Log`. `test/libs/log/helpers/log.lua` already gives a private state dir (`L.start`) and `L.entries(path)` to read parsed entries. Only `failures_spec.lua` exists for packer.
- Reuse opportunity: Yes. Log helpers for specs, `profile.measure` (already times every load: no new timers needed), `failures.reason_for`, DEVELOPMENT.md "Logging message convention".

### Built-in / Existing Lib Check
- Checked: `Log` API (`get`, `enabled`, `set_level`), `vim.log`, the Log dev spec (`docs/dev-specs/log-init-v0.13.0.md`), `scripts/bench-startup.sh`.
- Found: `Log.get` caches one logger per name, so several modules calling `Log.get("packer")` share one. Entries carry `file:line` of the call site (so no tail calls). Spam control is built in (first 5 per second per call site), so no dedup here. `BEAST_LOG=*=off` silences everything for the startup bench.
- Decision: **Reuse** Log and the test helpers. **Build** only the call sites, the reorder, one spec file.

### Decisions taken (flag if you disagree)
- **Key for the plugin name is `name`** (as in the approved PM spec), not `src`: the DEVELOPMENT.md table defines `src` as "finder source, plugin or server name", but inside packer `src` is also the plugin's download address (`spec.src`), which must not be logged (may carry a token). `name`, `names`, `trigger`, `detail`, `kind` get added to the DEVELOPMENT.md key table so other libs reuse them.
- **Logging goes beside the existing messages, never replaces them.** Converting packer's `vim.notify` calls to `Toast` is a separate cleanup (PM spec, out of scope).
- **`Log` ordering fix lives in `lua/beast/init.lua`**, not as a lazy `Log` lookup inside packer: packer must not depend on `_G.Log` being set at an arbitrary time.

---

# Architecture Changes
- `lua/beast/init.lua` (modified): move `_G.Log = require(...)` + `Log.setup(cfg.log or {})` above `local packer = require("beast.libs.packer")` and update the comment.
- `test/helper.lua` (modified): when `globals` is on, also publish a set-up `Log` writing to a temp state dir, so any lib that calls `Log.get` loads in a spec.
- `lua/beast/libs/packer/init.lua` (modified): logger; `setup done`, `install failed`, `install skipped, retry window`, init/config/build/colorscheme/lib errors, PackChanged install/update/delete lines.
- `lua/beast/libs/packer/state.lua` (modified): logger; load failures, circular and unknown dependency, unknown lib, debug `plugin loaded` / `lib loaded`.
- `lua/beast/libs/packer/failures.lua` (modified): logger; WARN on corrupt record and on unwritable record (both silent today).
- `lua/beast/libs/packer/import.lua` (modified): logger; invalid spec, failed module, circular import.
- `lua/beast/libs/packer/triggers/cmd.lua` (modified): logger; error re-running the triggering command.
- `lua/beast/libs/packer/ui.lua` (modified): logger; update, delete, retry actions.
- `test/libs/packer/logging_spec.lua` (new): behavior of every state and scenario in the PM spec.
- `DEVELOPMENT.md` (modified): add `name`, `names`, `trigger`, `detail`, `kind` to the context key table.
- `docs/CODEMAP/libraries.md` (modified via `/update-codemap`): packer logs through `Log`.

## Log catalogue (the contract the phases implement)

| Level | Message | Context | Where |
|---|---|---|---|
| INFO | `setup done` | `plugins eager lazy libs skipped failed ms` | end of `packer.setup` |
| WARN | `install failed` | `n names err` (whole `packadd_err`) | `init.lua`, after `vim.pack.add` failure with `#failed > 0` |
| ERROR | `install failed` | `n=0 err` (whole) | same place, when nothing could be attributed to a plugin |
| INFO | `install skipped, retry window` | `n names` | `init.lua`, when `is_blocked` skipped some |
| ERROR | `plugin init failed` / `plugin config failed` / `plugin build failed` / `lib init failed` / `lib load failed` / `lib setup failed` | `name err` (+ `code`, `cmd` for builds) | catch sites |
| ERROR | `colorscheme load failed` | `name err` | early colorscheme |
| WARN | `colorscheme apply failed` | `name err` | the two `pcall(vim.cmd.colorscheme, ...)` |
| WARN | `colorscheme config invalid` | none | invalid `colorscheme` option |
| WARN | `failure record unreadable` / `failure record not written` | `path err?` | `failures.lua` |
| WARN | `dependency unknown` | `name dep` | `state.load_dependencies` |
| ERROR | `dependency circular` | `name chain` (`a>b>a`) | `state.check_circular_dependency` |
| ERROR | `plugin load failed` | `name err` | `state.load` (packadd or config) |
| WARN | `lib unknown` | `name` | `state.load_lib` |
| WARN | `spec invalid` / `spec import failed` / `import circular` | `import err?` | `import.lua` |
| ERROR | `command rerun failed` | `cmd err` | `triggers/cmd.lua` |
| INFO | `plugin installed` / `plugin updated` / `plugin deleted` | `name` | `PackChanged` |
| INFO | `install retried` | `name ok` | UI retry action (update and delete success come from `PackChanged`, not from the UI) |
| ERROR | `update failed` / `delete failed` | `name err` | UI actions |
| DEBUG | `plugin loaded` / `lib loaded` | `name trigger detail ms` | `state.load`, `do_load` |

Rules for every call site (from DEVELOPMENT.md): plain statement, never `return log.x(...)`; the error value is passed whole, never `tostring`-cut or summarized (using `tostring(err)` for a string error is fine); no plugin `src`/URL, no full build command line (`cmd` = first word only); no call in a loop over items (one entry with `n`/`names`); no call from `triggers/event.lua`, `triggers/keys.lua`, `triggers/module.lua` or `profile.lua`.

---

## Implementation Phases

## Phase 1: Foundation - Log first, packer gets a logger, `setup done`
Goal: the smallest slice that proves the wiring end to end; mergeable on its own.

1. **Reorder Log before packer** (File: `lua/beast/init.lua`)
   - Action: move the two `Log` lines (and their comment) above `local packer = require("beast.libs.packer")`.
   - Why: `Log.get` before `Log.setup` errors; packer modules call `Log.get` at load.
   - Depends on: None
   - Risk: Medium. Check nothing in `Log.setup` needs a later global (`Toast` is already guarded with `_G.Toast` in a `vim.schedule`; `Util` is not used by `log/*`).
2. **Publish a working Log in specs** (File: `test/helper.lua`)
   - Action: in the `globals` branch, set `XDG_STATE_HOME` to a temp dir if the spec did not, then `_G.Log = require("beast.libs.log"); Log.setup({ rotate = false })`.
   - Why: every packer module will call `Log.get` at load; `failures_spec.lua` must keep passing.
   - Depends on: None
   - Risk: Medium. Specs that already set `XDG_STATE_HOME` or call `Log.setup` themselves (log specs use `L.start`) must keep working: do not overwrite an env the spec set, and `h.clear({ globals = false })` stays untouched.
3. **Logger + `setup done`** (File: `lua/beast/libs/packer/init.lua`)
   - Action: `local log = Log.get("packer")` at the top. Take `Util.hrtime()` at the start of `M.setup`; at the end log `setup done` with `plugins` (`state.total()`), `eager`, `lazy` (count of `eager_specs`/`lazy_specs`), `libs` (`state.lib_total()`), `skipped` (count blocked by `failures.is_blocked`), `failed` (count of `state.failed_plugins`), `ms`.
   - Why: STATE 1 of the PM spec; the single healthy-start line.
   - Depends on: Steps 1, 2
   - Risk: Low. Counts are collected in loops that already exist; do not add loops that log.

Verify: `make test` passes; `NVIM_APPNAME=BeastVim nvim` then `:BeastLog packer` shows one `setup done` line.

## Phase 2: Install path - failed, skipped, retried, unreadable records
Goal: PM scenarios 2 and the install half of 5.

1. **`install failed` and `install skipped, retry window`** (File: `lua/beast/libs/packer/init.lua`)
   - Action: in the `not packadd_ok` branch, one `log.warn("install failed", { n, names = table.concat(failed, ","), err = packadd_err })` when `#failed > 0`, `log.error("install failed", { n = 0, err = packadd_err })` otherwise (next to the existing Toast). After the `is_blocked` loop, one `log.info("install skipped, retry window", { n, names })` if any were skipped.
   - Why: STATE 2 and 3. `packadd_err` already carries the traceback via `xpcall(..., debug.traceback)`.
   - Depends on: Phase 1
   - Risk: Low
2. **Silent record failures** (File: `lua/beast/libs/packer/failures.lua`)
   - Action: logger; in `all()` log `failure record unreadable` (`path`, `err`) when the file exists but does not decode to a table; in `save()` log `failure record not written` (`path`) when `io.open(..., "w")` returns nil. Missing file stays silent (normal first start).
   - Why: scenario 5; these were silent.
   - Depends on: Phase 1
   - Risk: Low. `all()` runs once per process (memoized), so no hot path.

Verify: stub `vim.pack.add` to throw in the spec; corrupt the record file; see the lines.

## Phase 3: Caught errors and dependency problems
Goal: PM scenarios 3 and 6 and the error half of 5.

1. **Plugin and lib error sites** (File: `lua/beast/libs/packer/init.lua`)
   - Action: add a `log.error` (fixed message from the catalogue, `name`, whole `err`) beside each existing notify: init (plugin and lib), config (eager), build (`Build cmd failed`, `Build failed` incl. `code` and `cmd`, `Build errored`), early colorscheme load, lib require, lib setup, `Error in config`. The build failure inside `vim.system`'s callback is logged inside its existing `vim.schedule`, never in the fast callback. Add `colorscheme config invalid` and `colorscheme apply failed` for the two `pcall(vim.cmd.colorscheme, ...)` sites.
   - Why: STATE 4, scenarios 3 and 5.
   - Depends on: Phase 1
   - Risk: Low
2. **State errors** (File: `lua/beast/libs/packer/state.lua`)
   - Action: logger; `dependency circular` (`chain` = `table.concat(loading_stack, ">")`), `dependency unknown`, `plugin load failed` (packadd and config branches), `lib unknown`.
   - Why: scenario 6.
   - Depends on: Phase 1
   - Risk: Low
3. **Import and cmd trigger** (Files: `lua/beast/libs/packer/import.lua`, `lua/beast/libs/packer/triggers/cmd.lua`)
   - Action: logger; log `spec invalid` (both `src` and `import`), `spec import failed` (`import`, whole `err`), `import circular`, `command rerun failed`.
   - Why: every caught failure is recorded once (PM rule).
   - Depends on: Phase 1
   - Risk: Low

Verify: one spec case per row of the catalogue in this phase.

## Phase 4: Loads and Packer-window actions
Goal: PM scenarios 4 and 7 (debug loads, update/delete/retry).

1. **`plugin loaded` / `lib loaded` debug lines** (Files: `lua/beast/libs/packer/state.lua`, `lua/beast/libs/packer/init.lua`)
   - Action: in `state.load`, after a successful load, `log.debug("plugin loaded", { name, trigger = reason.type, detail = reason.detail, ms = profile total })`; in `do_load` of `packer.lazy`, `log.debug("lib loaded", ...)`. Both sit after the `loaded`/early-return guards, so repeat triggers write nothing. Guard with `Log.enabled(log, vim.log.levels.DEBUG)` only if building the context costs anything beyond reading existing fields.
   - Why: STATE 5, scenario 4.
   - Depends on: Phase 1
   - Risk: Medium. `state.load` is also called inside the `vim.pack.add` load callback for every eager plugin: that is a loop at debug level only, and acceptable (debug is off by default), but check `setup done` stays the only default-level line.
2. **`PackChanged` lines** (File: `lua/beast/libs/packer/init.lua`)
   - Action: `plugin installed` / `plugin updated` / `plugin deleted` (`name`) in the `PackChanged` callback.
   - Why: history of what an update did.
   - Depends on: Phase 1
   - Risk: Low
3. **UI actions** (File: `lua/beast/libs/packer/ui.lua`)
   - Action: logger; `update failed` / `delete failed` (`name`, whole `err`) beside the existing notify; `install retried` (`name`, `ok`) in `retry_install`. Update and delete success is logged by `PackChanged` (step 2), so UI actions add no duplicate success line.
   - Why: scenario 7.
   - Depends on: Step 2
   - Risk: Low

Verify: with `BEAST_LOG=packer=debug`, press the key for a lazy lib, then again: one line, then none.

## Phase 5: Verify, document, benchmark
Goal: prove no startup regression and leave the conventions in the docs.

1. **Benchmark** - run `./scripts/bench-startup.sh` with logging on and with `BEAST_LOG=*=off`; compare with the pre-change numbers on `main` (record before starting Phase 1).
2. **Docs** (File: `DEVELOPMENT.md`) - add `name`, `names`, `trigger`, `detail`, `kind` to the key table.
3. **Codemap** - run `/update-codemap` so `libraries.md` notes packer logs through `Log`.
   - Risk: Low

---

# Testing Strategy
- Headless tests: new `test/libs/packer/logging_spec.lua`, one case per PM state/scenario, run in a child nvim with a private state dir (`test/libs/log/helpers/log.lua`: `L.start`, `L.entries`). Stub only what leaves the process: `vim.pack.add` (throws the real multi-plugin git error text), `vim.pack.update/del`, `vim.system`. Cases: healthy `setup done` is the only default-level line; install failed (1 and N plugins) keeps the whole `err`; skipped within retry window; corrupt and unwritable record file; config/init/build errors; circular and unknown dependency; `BEAST_LOG=packer=debug` writes one load line and a repeat trigger writes none; Log disabled (unwritable dir) and `BEAST_LOG=*=off` leave toasts and loads unchanged. Existing `failures_spec.lua` must still pass. Run `make test`.
- Bench: `scripts/bench-startup.sh` (logging on vs `BEAST_LOG=*=off`) and `scripts/bench-log.lua` unchanged. Packer touches startup, so the startup bench is mandatory.
- Manual: PM spec scenarios 1-8 in a real `NVIM_APPNAME=BeastVim nvim`, then `:BeastLog packer`. Break a plugin config on purpose, point one spec at a missing repo, and press `u`/`d`/retry in the Packer window.

# Success Criteria
- [ ] A healthy start writes exactly one Packer line (`setup done`) at the default level.
- [ ] A failed install writes one WARN `install failed` with names and the whole error; the toast is unchanged.
- [ ] Plugin init/config/build and lib load/setup errors write an ERROR with the complete traceback.
- [ ] A later start that skips a known-broken plugin writes one `install skipped, retry window`.
- [ ] `BEAST_LOG=packer=debug`: each real lazy load of a plugin or lib writes one line (name, trigger, detail, ms); repeats write nothing.
- [ ] Missing colorscheme, corrupt record and unwritable record each write a WARN.
- [ ] Unknown and circular dependencies are logged with plugin and chain.
- [ ] Update, delete and retry from the Packer window are recorded; failures include the full error.
- [ ] With an unwritable log folder or `BEAST_LOG=*=off`, plugins load and toasts show as before.
- [ ] `make test` passes; startup bench shows no regression versus `main`.
- [ ] No call site tail-calls the logger, logs a URL, or logs from a trigger/hot path.
