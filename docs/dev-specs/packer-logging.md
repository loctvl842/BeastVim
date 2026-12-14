---
name: packer-logging
description: Packer takes a Log logger and records its setup summary, install failures, every caught error and (at debug) every real load, without changing any toast
generated: 2026-12-13
---

> PM Spec: [docs/pm-specs/packer-logging.md](../pm-specs/packer-logging.md)

# Summary
Packer becomes the first lib to use `Log`. It takes one `Log.get("packer")` logger per module, writes one `setup done` line per start, one entry per failure episode (whole `err`), and one debug line per real load. Existing toasts and `vim.notify` calls stay untouched. No ordering work is needed: `Log` is core now and `beast.setup` sets it up before packer is required.

---

# Context

## Problem
Packer catches and swallows many failures (init, config, build, lib setup, early colorscheme, PackChanged, UI actions) and reports them only as a short-lived toast or message, some not at all (`pcall(vim.cmd.colorscheme)`, corrupt or unwritable `packer-failures.json`). Nothing records lazy-load triggers or install skips. `Log` is core (`lua/beast/log`, global `Log`, set up first in `beast.setup`, before `require("beast.libs.packer")`) but no lib calls it yet. This spec only adds log calls to packer. Anything about `Log` itself (including making the `Log` global available in specs) belongs to the Log work, not here.

### Solution
Packer gets `local log = Log.get("packer")` at the top of each module. Each catch site gets one `log.<level>(fixed message, ctx)` call next to the existing toast. A `setup done` summary closes `packer.setup`. Lazy loads write debug lines from the two functions every trigger funnels through (`state.load`, `do_load` in `packer.lazy`). Nothing changes in `lua/beast/init.lua` or the test helpers.

---

# Research

### Repo Search
- Searched for: `Log.get` in `lua/`, `test/`, `scripts/` (after the refactor that moved Log to `lua/beast/log`); every `vim.notify`, `Toast`, `pcall`, `xpcall`, `error(` in `lua/beast/libs/packer/**`; where `packer` and `Log` are required in `lua/beast/init.lua`; log spec helpers; packer specs.
- Found: no module outside `lua/beast/log` calls `Log.get` yet. Packer has ~30 notify/Toast sites and ~12 pcall sites, listed in the phases below. `lua/beast/init.lua:46-47` already does `_G.Log = require("beast.log")` + `Log.setup(cfg.log or {})` before `require("beast.libs.packer")` (line 49). `beast.log.config` now has default settings at load, so `Log.get` works even before `setup`. Running specs does not write to the real `beast.log` (specs use private state dirs). Only `failures_spec.lua` exists for packer.
- Reuse opportunity: Yes. Log, `profile.measure` (already times every load: no new timers needed), `failures.reason_for`, DEVELOPMENT.md "Logging message convention".

### Built-in / Existing Lib Check
- Checked: `Log` API (`get`, `enabled`, `set_level`), `vim.log`, the Log dev spec (`docs/dev-specs/log-init-v0.13.0.md`), `scripts/bench-startup.sh`.
- Found: `Log.get` caches one logger per name, so several modules calling `Log.get("packer")` share one. Entries carry `file:line` of the call site (so no tail calls). Spam control is built in (first 5 per second per call site), so no dedup here. `BEAST_LOG=*=off` silences everything for the startup bench.
- Decision: **Reuse** Log. **Build** only the call sites; no new tests (confirmed in review).

### Decisions
- **Key for the plugin name is `name`** (confirmed in review), not `src`: the DEVELOPMENT.md table defines `src` as "finder source, plugin or server name", but inside packer `src` is also the plugin's download address (`spec.src`), which must not be logged (may carry a token). `name`, `names`, `trigger`, `detail` get added to the DEVELOPMENT.md key table so other libs reuse them.
- **Logging goes beside the existing messages, never replaces them.** Converting packer's `vim.notify` calls to `Toast` is a separate cleanup (PM spec, out of scope; confirmed in review). The messages as they stand are inventoried below.
- **Specs rely on a `Log` global in the child nvim** supplied by the Log side (not by this spec). If a packer spec fails on `Log` being nil, that is reported to the Log work, not patched here.

---

# Architecture Changes
- `lua/beast/libs/packer/init.lua` (modified): logger; `setup done`, `install failed`, `install skipped, retry window`, init/config/build/colorscheme/lib errors, PackChanged install/update/delete lines.
- `lua/beast/libs/packer/state.lua` (modified): logger; load failures, circular and unknown dependency, unknown lib, debug `plugin loaded` / `lib loaded`.
- `lua/beast/libs/packer/failures.lua` (modified): logger; WARN on corrupt record and on unwritable record (both silent today).
- `lua/beast/libs/packer/import.lua` (modified): logger; invalid spec, failed module, circular import.
- `lua/beast/libs/packer/triggers/cmd.lua` (modified): logger; error re-running the triggering command.
- `lua/beast/libs/packer/ui.lua` (modified): logger; update, delete, retry actions.
- `DEVELOPMENT.md` (modified): add `name`, `names`, `trigger`, `detail` to the context key table (`kind` dropped: no call site uses it).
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
| ERROR / WARN | `spec invalid` / `spec import failed` / `import circular` | `import err?` (level mirrors the existing message) | `import.lua` |
| ERROR | `command rerun failed` | `cmd err` | `triggers/cmd.lua` |
| INFO | `plugin installed` / `plugin updated` / `plugin deleted` | `name` | `PackChanged` |
| INFO | `install retried` | `name ok` | UI retry action (update and delete success come from `PackChanged`, not from the UI) |
| ERROR | `update failed` / `delete failed` | `name err` | UI actions |
| DEBUG | `plugin loaded` / `lib loaded` | `name trigger detail ms` | `state.load`, `do_load` |

Rules for every call site (from DEVELOPMENT.md): plain statement, never `return log.x(...)`; the error value is passed whole, never `tostring`-cut or summarized (using `tostring(err)` for a string error is fine); no plugin `src`/URL, no full build command line (`cmd` = first word only); no call in a loop over items (one entry with `n`/`names`); no call from `triggers/event.lua`, `triggers/keys.lua`, `triggers/module.lua` or `profile.lua`.

## Messages the user sees today (unchanged by this spec)

Packer shows these as small stacked messages in the top-right corner (a title tag, here "BeastVim", at the end of the line). `vim.notify` calls render the same way because `vim.notify` is overridden by the notify lib. Each row gets a log line next to it (table above), except the pure UI hints, which write nothing.

```
                                          Could not install "json": repository not found  BeastVim
                                          Could not install 3 plugins: json, yaml, toml   BeastVim
                                          Error in config for nvim-cmp: ...module not f.. BeastVim
                                          Build failed for blink.cmp: cargo not found     BeastVim
                                          Circular dependency detected: a -> b -> a       BeastVim
                                          gitsigns.nvim is already up to date             BeastVim
```

| Kind | Message today | Log line next to it |
|---|---|---|
| Toast, WARN | `Could not install "<name>": <reason>` / `Could not install N plugins: a, b` | `install failed` |
| Toast, ERROR | `vim.pack.add failed:\n<error>` (no plugin attributable) | `install failed` (ERROR) |
| Toast, WARN | `Circular import detected: <path>` | `import circular` |
| Toast, INFO | `<name> installed` (retry ok), `<name> is already loaded`, `<name> is already up to date` | `install retried` (retry only); the other two are UI hints: no log |
| Toast, WARN | `<name> is a library and can't be deleted / updated`, `<name> is a builtin plugin and can't be deleted`, `Not a failed plugin - nothing to retry` | none (UI hints, nothing failed) |
| Toast, INFO (silent) | `Loading <name>` | none (`plugin loaded` at debug replaces its usefulness) |
| notify, ERROR | `Error in init for <name>`, `Error in config for <name>`, `Error loading lib <mod>`, `Error in setup for lib <mod>`, `Failed to load <name>` | `plugin init / config failed`, `lib load / setup failed`, `plugin load failed` |
| notify, ERROR | `Build cmd failed`, `Build failed`, `Build errored for <name>` | `plugin build failed` |
| notify, ERROR | `packer: early colorscheme load failed for <name>` | `colorscheme load failed` |
| notify, WARN | `packer: invalid colorscheme config...` | `colorscheme config invalid` |
| notify, ERROR | `Circular dependency detected: a -> b -> a` | `dependency circular` |
| notify, WARN | `packer: '<x>' declares unknown dependency '<y>'...`, `packer: unknown lib '<x>'` | `dependency unknown`, `lib unknown` |
| notify, ERROR / WARN | `Spec cannot have both 'src' and 'import'`, `Failed to load specs from <mod>`, `Module <mod> did not return a table` | `spec invalid`, `spec import failed` |
| notify, ERROR | `Error executing <cmd>` | `command rerun failed` |
| notify, ERROR | `Failed to delete / update <name>[: <err>]`, `Failed to update <name>: remote unreachable` | `delete failed`, `update failed` |
| notify, WARN | `No plugin or lib under cursor`, `No plugin under cursor` | none (UI hint) |
| none today | colorscheme apply failed, failure record unreadable or unwritable, install skipped, PackChanged | WARN / INFO lines only: this is the "silent today" part |

---

## Implementation Phases

## Phase 1: Foundation - packer gets a logger, `setup done`
Goal: the smallest slice (one file) that proves the wiring end to end; mergeable on its own.

1. **Logger + `setup done`** (File: `lua/beast/libs/packer/init.lua`)
   - Action: `local log = Log.get("packer")` at the top. Take `Util.hrtime()` at the start of `M.setup`; at the end log `setup done` with `plugins` (`state.total()`), `eager`, `lazy` (count of `eager_specs`/`lazy_specs`), `libs` (`state.lib_total()`), `skipped` (count blocked by `failures.is_blocked`), `failed` (count of `state.failed_plugins`), `ms`.
   - Why: STATE 1 of the PM spec; the single healthy-start line.
   - Depends on: None
   - Risk: Low. Counts are collected in loops that already exist; do not add loops that log.

Verify: `NVIM_APPNAME=BeastVim nvim`, then `:BeastLog packer` shows one `setup done` line; `make test` passes.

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

Verify (manual): point one spec at a missing repo, corrupt the record file, restart, read `:BeastLog packer`.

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

Verify (manual): break a plugin config on purpose, add an unknown dependency, then read `:BeastLog packer`.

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
2. **Docs** (File: `DEVELOPMENT.md`) - add `name`, `names`, `trigger`, `detail` to the key table (`kind` dropped: unused).
3. **Codemap** - run `/update-codemap` so `libraries.md` notes packer logs through `Log`.
   - Risk: Low

---

# Testing Strategy
- Headless tests: none added (confirmed in review: this spec only adds log calls). The existing suite must still pass: `make test`.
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
- [ ] `make test` passes (no new tests); startup bench shows no regression versus `main`.
- [ ] No call site tail-calls the logger, logs a URL, or logs from a trigger/hot path.

## Completed

2026-12-13. Phases 1-5 implemented; review requested at the end instead of per task.

- `3c9ff03` docs(packer): pm and dev spec for packer logging
- `c3515b8` feat(packer): log setup summary through Log
- `9b62ab7` feat(packer): log install failures, skipped plugins and unreadable failure records
- `4fa795f` feat(packer): log caught errors, dependency problems and import failures
- `19cd06b` feat(packer): log lazy loads at debug, PackChanged and Packer window actions
- `110db34` docs(packer): logging keys and codemap note (`kind` key dropped: unused; codemap updated by a targeted edit, not a full regeneration)

Verified: stylua clean; headless smoke runs with a private state dir showed `setup done`, `install failed` (whole traceback), `failure record unreadable`, `lib unknown`, `dependency unknown`, `plugin config failed`, `spec invalid`, `spec import failed`, and the debug `plugin loaded` / `lib loaded` lines. Startup bench (20 warm runs): 45.48 ms before, 43.71 ms with logging, 44.01 ms with `BEAST_LOG=*=off` (wall-clock 62.7 / 58.8 / 60.6 ms): no regression. The Phase 1 diff passed the code-reviewer agent.

Not verified: `make test` (not run), `PackChanged` lines and the Packer window actions (update, delete, retry), real build failures, circular dependency and command-rerun paths (written, not exercised). Known: Log's spam control (5 per second per call site) collapses bursts of debug `lib loaded` lines at startup into one `suppressed` line.
