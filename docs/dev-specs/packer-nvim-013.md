---
name: packer-nvim-013
description: Packer Neovim 0.13 upgrade - tests first, old-version code removed, one plugin-dir helper, Toast notices, names-only installed set, cancellable vim.async update probe
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/packer-nvim-013.md](../pm-specs/packer-nvim-013.md)

# Summary

Seven phases, one per PM change, each a small commit that passes the packer specs before the next starts. Phase 1 adds characterization tests, phases 2 to 5 are behavior-preserving cleanups (old-version code, plugin-dir helper, `notice` helper for the 27 messages, names-only `vim.pack.get`), phase 6 replaces the blocking `git ls-remote` probe with a cancellable `vim.async` task, phase 7 updates docs and the tracker. 0.13 is the floor, so no fallback code is added. Proposals: `nvim-0.13/proposals/packer.md` (P8, P5, P2, P3, P1, P4).

---

# Context

## Problem

`ui.lua` blocks the editor in two places: `prime_installed` runs `vim.pack.get()` with git work per plugin (138.9 ms, 24 plugins) and `update_plugin` runs `vim.system({ "git", "ls-remote", ... }):wait()` (0.81 s). 27 call sites use `vim.notify` where the project uses Toast, `init.lua` and `ui.lua` still contain a 0.10-era `systemlist` fallback and `vim.loop` (deprecated, `deprecated.txt` line 211), and `site/pack/core/opt/<name>` is rebuilt by hand in five places. Only `failures.lua` has tests (14).

### Solution

After the change: `state.prime_installed()` asks `vim.pack.get(nil, { info = false })`; one `config.plugin_dir(name)` owns the folder join and the build hook uses `ev.data.path`; a tiny `packer/notice.lua` shows every message through Toast (falling back to `vim.notify` only before the `Toast` global exists); the update probe is a per-plugin `vim.async` task that is closed when the window closes or `u` is pressed again. Specs cover state, import, the build hook, `prime_installed`, the notices and the probe.

---

# Research

### Repo Search
- Searched for: `vim.notify`, `vim.loop`, `site/pack/core/opt`, `vim.pack.get`, `ls-remote`, `Toast` nil-guards, async helpers, test helper stubs.
- Found:
  - 27 `vim.notify` sites: `init.lua` 11 (lines 115, 125, 137, 169, 211, 270, 365, 454, 550, 582, 592), `ui.lua` 6 (1455, 1481, 1497, 1504, 1519, 1539), `state.lua` 5 (63, 95, 151, 161, 205), `import.lua` 4 (11, 27, 41, 48), `triggers/cmd.lua:31`.
  - **`Toast` is published at `lua/beast/init.lua:89`, but `packer.lazy("beast.theme", { init = ... })` runs at `init.lua:72`.** `M.lazy` catches an `init` failure and notifies (`packer/init.lua:550`), so a Toast call there can run before the global exists. No other lib nil-guards `Toast` (none needed: they load after line 89). `packer.setup` itself runs at `init.lua:543`, after Toast.
  - `site/pack/core/opt` joined by hand at `init.lua:87, 182, 343`, `health.lua:69`, `failures.lua:49`.
  - `vim.loop`: `init.lua:92`, `ui.lua:1303` (`vim.uv or vim.loop`), `ui.lua:1586`. Fallback branch `init.lua:119-139`.
  - `lua/beast/libs/async.lua` exists: a time-budgeted coroutine executor (`uv_check`, 10 ms budget) for CPU work in finder. It does not wrap processes or cancel them.
  - `ui.lua` closes through `M.close()` (`ui.lua:1670`), which `BufLeave` and `WinEnter` autocmds call (`ui.lua:1588-1604`): the single place to cancel probes.
  - Tests: `test/helper.lua` starts a child Nvim with a stub `Log`; no `Toast` stub, so specs stub it. `config.lua` is a read-only proxy over a `methods` table, so a helper is added as `methods.plugin_dir`.
- Reuse opportunity: `h.clear` and `n.exec_lua` for specs; `config.lua` `methods` for the helper; `Log.get("packer")` already in every module.

### Built-in / Existing Lib Check
- Checked: `vim.async` (`lua-async.txt`), `vim.pack.get` (`pack.txt`, source `pack.lua:1683`), `SystemObj:close()` (`news.txt`), `ev.data.path` (`pack.txt` `vim.pack-events`), `beast.libs.async`.
- Probes on 0.13.0:
  - `await` of a `vim.system` call keeps the main loop free (69 timer ticks during a 1.4 s `ls-remote`).
  - `task:close()` took the running `git ls-remote` from 1 process to 0, **only because the await callback returns the SystemObj**.
  - **After the await the task resumes in a fast event** (`vim.in_fast_event()` true, `nvim_get_current_buf` raises E5560). `async.await(vim.schedule)` (the pattern `vim.async.sleep` uses internally) or `vim.schedule_wrap(done)` brings it back to the main loop: both probed `fast = false, api_ok = true`.
  - `Task:status()` reports `completed` for a closed task, so closed-vs-finished is tracked with our own token, not the status.
  - Calling `vim.pack.get()` before the first `vim.pack.add` runs the lockfile sync (`pack.txt`: "done on the very first vim.pack function call"), so the helper must not be built on `vim.pack.get` for the early-colorscheme check.
- Decision: **Use** `vim.async`, `vim.pack.get({ info = false })`, `ev.data.path`. **Reuse** `config.lua` and the test helper. **Build** `notice.lua` (about 10 lines) and the specs. `beast.libs.async` is not reused (different purpose).

---

# Architecture Changes

| Path | New or modified | What and why |
|---|---|---|
| `test/libs/packer/state_spec.lua` | new | dependency order, unknown dependency, circular dependency, load failures (phase 1) |
| `test/libs/packer/import_spec.lua` | new | the 4 import errors and the circular import notice (phase 1) |
| `test/libs/packer/setup_spec.lua` | new | PackChanged build hook directory, install/update/delete bookkeeping (phase 1, extended in 3) |
| `test/libs/packer/installed_spec.lua` | new | `prime_installed` asks for names only (phase 5) |
| `test/libs/packer/notice_spec.lua` | new | Toast with title and level, fallback before Toast exists, early init failure (phase 4) |
| `test/libs/packer/probe_spec.lua` | new | update probe result, cancel, replace, no report after close, Toast off the fast event (phase 6) |
| `lua/beast/libs/packer/init.lua` | modified | drop fallback and `vim.loop` (2); `ev.data.path`, `config.plugin_dir` (3); `notice` (4) |
| `lua/beast/libs/packer/config.lua` | modified | `methods.plugin_dir(name)` (3) |
| `lua/beast/libs/packer/failures.lua`, `health.lua` | modified | use `config.plugin_dir` (3) |
| `lua/beast/libs/packer/notice.lua` | new | `notice(msg, level)`: Toast with `{ title = "BeastVim" }`, `vim.notify` fallback when `_G.Toast` is nil (4) |
| `lua/beast/libs/packer/state.lua`, `import.lua`, `triggers/cmd.lua` | modified | `notice` instead of `vim.notify` (4); `state.prime_installed()` moved here (5) |
| `lua/beast/libs/packer/ui.lua` | modified | `vim.uv` (2); `notice` (4); `state.prime_installed()` caller (5); probe task, cancel in `M.close` (6) |
| `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` | modified | codemap and tracker row (7) |
| `docs/pm-specs/packer-nvim-013.*`, `docs/dev-specs/packer-nvim-013.*` | new | the specs ship in the PR like the other libs |

## Implementation Phases

Commits follow Conventional Commits, one or two per phase, for example `test(packer): ...`, `refactor(packer): ...`, `perf(packer): ...`. No agent co-author line. Each phase: `make test TEST_FILE=test/libs/packer` passes before the next starts.

## Phase 1: Tests first - PM change 1 (P8)

1. **State spec** (File: `test/libs/packer/state_spec.lua`)
   - Action: in a child Nvim, require `beast.libs.packer.state`; stub `vim.cmd.packadd`, `Toast`, `vim.notify`. Cases: a dependency loads first, an unknown dependency reports once with the plugin and dep name, a cycle raises with `a -> b -> a`, a failing `packadd` or `config` marks the operation failed and reports.
   - Why: characterizes `load`, `load_dependencies`, `check_circular_dependency` (`state.lua:57-205`) before the messages move.
   - Depends on: None. Risk: Low.
2. **Import spec** (File: `test/libs/packer/import_spec.lua`)
   - Action: cases for a spec with both `src` and `import`, a module that fails to load, one that returns a non-table, and a circular import.
   - Why: covers `import.lua:11, 27, 41, 48, 87`.
   - Depends on: None. Risk: Low.
3. **Setup spec for the build hook** (File: `test/libs/packer/setup_spec.lua`)
   - Action: stub `vim.pack.add`, `package.loaded["beast.libs.packer.builtin"] = {}` (the real one needs `gh` and `Icon`), call `packer.setup({ spec = { { src = ..., name = "x", build = fn } } })`, fire `PackChanged` with `{ kind = "install", spec = { name = "x" }, path = <the real opt dir> }`, assert the function build receives that directory and the runtimepath is restored; also string and Ex builds, and `delete` bookkeeping.
   - Why: pins the directory the build runs in (`init.lua:343-366`) so phase 3 cannot change it.
   - Depends on: None. Risk: Medium (heavier fixture). Mitigation: if the fixture grows, stub `profile` and `ui`.
4. In these specs, capture notices by stubbing `vim.notify`; phase 4 switches the stub to `Toast`.

Verify: `make test TEST_FILE=test/libs/packer` (14 plus new). Commit: `test(packer): cover state, import and the build hook before the 0.13 cleanup`.

## Phase 2: Old-version code - PM change 2 (P5)

1. **Drop the fallback** (File: `lua/beast/libs/packer/init.lua:92,119-139`)
   - Action: `is_win = vim.fn.has("win32") == 1`; remove `if vim.system then ... else ... end`, keep the `vim.system` branch body.
   - Why: the `systemlist` and `lcd` branch is unreachable.
   - Depends on: Phase 1. Risk: Low.
2. **`vim.uv`** (File: `lua/beast/libs/packer/ui.lua:1303,1586`)
   - Action: `vim.uv.new_timer()`, `vim.uv.hrtime()`.
   - Depends on: None. Risk: Low.

Verify: `rg 'vim\.loop|vim\.system then|systemlist' lua/beast/libs/packer` returns nothing; specs pass. Commit: `refactor(packer): drop the pre-0.10 fallback and the deprecated vim.loop`.

## Phase 3: One plugin-dir helper - PM change 3 (P2)

1. **Helper** (File: `lua/beast/libs/packer/config.lua`)
   - Action: `methods.plugin_dir(name)` returns `vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt", name)` (no argument: the folder).
   - Why: one owner of the layout assumption; built on `stdpath`, not `vim.pack.get`, because the early colorscheme runs before the first `vim.pack.add` (the lockfile sync trigger).
   - Depends on: Phase 1. Risk: Low.
2. **Callers** (Files: `init.lua:87,182,343`, `health.lua:69`, `failures.lua:49`)
   - Action: `run_cmd(spec, dir)` takes the directory from the caller; the PackChanged handler passes `ev.data.path`; the other four call the helper. `failures.lua` requires `config` (plain module).
   - Why: the build step uses the folder Neovim reports.
   - Depends on: Step 1. Risk: Low. `failures_spec` re-run proves the leaf module still loads in isolation.
3. Extend `setup_spec` with a `path` different from the default, asserting the build receives `ev.data.path`.

Verify: specs; `rg 'site/pack/core/opt' lua/beast/libs/packer` returns only the helper. Commit: `refactor(packer): one plugin-dir helper, build hook uses ev.data.path`.

## Phase 4: Notices through Toast - PM change 4 (P3)

1. **Helper** (File: `lua/beast/libs/packer/notice.lua`)
   - Action: `return function(msg, level) if _G.Toast then Toast(msg, level, { title = "BeastVim" }) else vim.notify(msg, level, { title = "BeastVim" }) end end`.
   - Why: `Toast` is published at `lua/beast/init.lua:89`, after `packer.lazy("beast.theme", { init })` at `:72`, whose failure notice would otherwise call a nil global. One helper instead of 27 guards.
   - Depends on: Phase 1. Risk: Low.
2. **Replace the 27 sites** (Files: `init.lua` 11, `ui.lua` 6, `state.lua` 5, `import.lua` 4, `triggers/cmd.lua` 1)
   - Action: `notice(msg, vim.log.levels.X)`, same text and level. `triggers/cmd.lua:31` gains the title through the helper. A message with a stderr tail (`init.lua:125, 137`) may contain newlines: check how Toast renders a multi-line string and pass `vim.split(msg, "\n", { trimempty = true })` if it joins them badly.
   - Why: one channel. Do not touch the 14 existing `Toast(...)` calls.
   - Depends on: Step 1. Risk: Low. Keep every `log.<level>` line as is.
3. **Specs** (File: `test/libs/packer/notice_spec.lua`; update stubs in the phase 1 specs to `Toast`)
   - Action: with `_G.Toast` stubbed: message, level and title arrive; with it nil: falls back to `vim.notify`; a failing `packer.lazy` `init` before Toast exists is still reported; level mapping (error, warn).
   - Depends on: Step 2. Risk: Low.

Verify: `rg 'vim\.notify' lua/beast/libs/packer` returns only `notice.lua`; specs; E2E scenarios 1 to 3 of the PM spec (a failing `init`, a bad spec file, a broken lazy plugin) show a Toast. Commit: `refactor(packer): show every message through Toast`.

## Phase 5: Names-only installed set - PM change 5 (P1)

1. **Move and slim** (Files: `lua/beast/libs/packer/state.lua`, `ui.lua:61-72`)
   - Action: `state.prime_installed()` (idempotent flag inside) calls `vim.pack.get(nil, { info = false })` and fills `installed_plugins`; `ui.open` calls it; remove the local copy and its flag from `ui.lua`.
   - Why: `state` owns `installed_plugins` and the function becomes testable without opening a window. `info = false` returns the same plugins without the git work (138.9 ms to 0.1 ms, 24 plugins).
   - Depends on: Phase 3. Risk: Low.
2. **Spec** (File: `test/libs/packer/installed_spec.lua`)
   - Action: stub `vim.pack.get`, assert it is called once with `(nil, { info = false })`, that every returned `spec.name` is set, and that a second call does nothing.
   - Depends on: Step 1. Risk: Low.
3. Update the comments at `init.lua:229-234` and `ui.lua:61-63` that quote the git cost.

Verify: specs; manual: first `<leader>p` opens without the pause, installed plugins show as installed; `nvim --headless -l` probe on the real config: `vim.pack.get(nil, { info = false })` count equals `vim.pack.get()` count. Commit: `perf(packer): list installed plugins without the per-plugin git queries`.

## Phase 6: Cancellable update probe - PM changes 6 and 7 (P4)

1. **Probe** (File: `lua/beast/libs/packer/ui.lua`, `update_plugin` after `ui.lua:1529`)
   - Action: replace the `:wait()` probe with
     - `local probes = {}` (name to token) and a second table of tasks;
     - starting a probe first closes any existing task for that name;
     - `vim.async.run(function() ... end)` that awaits `vim.system({ "git", "ls-remote", "--exit-code", spec.src }, { text = true }, done)` and **returns the SystemObj from the await callback** (otherwise `close` kills nothing), then `vim.async.await(vim.schedule)` to leave the fast event, then reports only if `probes[name] == token`: `reachable` gives the "already up to date" notice, otherwise `log.error` and the "Failed to update ... remote unreachable" notice;
     - no `spec` keeps today's behavior (reachable);
     - a failure inside the task (for example `git` missing) is logged and noticed via `on_complete`, silent for a closed task.
   - Why: the 0.81 s freeze goes away; one probe per plugin; nothing reports after the window is gone. `vim.async` exists only in 0.13, which is the floor.
   - Depends on: Phase 4. Risk: Medium (new async path). Mitigation: the probe spec drives it with a fake `git`.
2. **Cancel on close** (File: `ui.lua:1670` `M.close`)
   - Action: close every running probe and clear the tables at the start of `M.close`.
   - Why: `BufLeave` and `WinEnter` already funnel into `M.close`.
   - Depends on: Step 1. Risk: Low.
3. **Spec** (File: `test/libs/packer/probe_spec.lua`)
   - Action: a fake `git` earlier on `PATH` (a shell script that exits 0, exits 128, or sleeps) and a stubbed `Toast`; cases: reachable gives one "up to date" notice, unreachable gives one error notice, `M.close` during a sleeping probe leaves no process (`pgrep` count 0) and no notice, a second press replaces the first (one notice), the notice arrives off the fast event (`vim.in_fast_event()` false inside the stub), a real update still shows no probe.
   - Depends on: Step 2. Risk: Medium (process handling in the harness). Mitigation: poll for process exit with `vim.wait`.

Verify: specs; PM scenarios 5 to 9 by hand (`NVIM_APPNAME=BeastVim-nvim013-packer`); confirm no UI freeze with a key press during the probe. Commit: `perf(packer): run the update probe as a cancellable vim.async task`.

## Phase 7: Docs and tracker - PM change 7 and the caller's request

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, packer section)
   - Action: run the `update-codemap` skill (not by hand) so it records `notice.lua`, `config.plugin_dir`, `state.prime_installed`, the probe task and the 0.13 floor.
   - Depends on: Phase 6. Risk: Low.
2. **Tracker** (File: `nvim-0.13/TRACKER.md`, row `packer`)
   - Action: Status `in progress`; Scopes `packer-nvim-013 (#PR)`, `packer-install-logo` (pending); Notes: P6 deferred (new feature with network cost), P7 dropped (lockfile already holds the new revision after an update), rejected with reasons: `pkg.json` (belongs to plugin repos, none of 24 installed ships one), manifest `scripts` instead of `build`, `:packupdate` and `:packdel`, `'packlockfile'`, `vim.pack.add` options, `PackChanged` ordering, lazy triggers on a `vim.pack` feature, `vim.async` for the build hook (single step, no cancellation need), `Iter:count()` (20x slower than the `pairs` loop: 40 ns vs 805 ns), `vim.o` tables, `winpinned`, `vim.uri`, `vim.fs`. Leads for other rows: `vim.pack.get(info = false)` where only names are needed; `vim.async` plus `Task:close()` for any blocking `vim.system(...):wait()`; `Toast` may not exist before `lua/beast/init.lua:89`.
   - Add the PR number once known.
   - Depends on: PR number. Risk: Low.
3. Delete nothing under `nvim-0.13/proposals/` yet: it is removed when the whole lib is `done` (after `packer-install-logo`).

Commit: `docs(packer): codemap and the nvim-0.13 tracker row`.

---

# Testing Strategy

- **Headless specs**: `make test TEST_FILE=test/libs/packer` after every phase (14 before; plus state, import, setup, installed, notice, probe specs). Lint as configured (`stylua`, `.luarc.json` diagnostics) on the touched files.
- **Bench**: no packer bench exists; use `scripts/bench-startup.sh 5 warm` before and after (baseline 38.45 ms mean, std 2.06, 56.0 ms wall). A regression above noise (about 2 ms) blocks the phase. Phase 5 measures the first-open cost with a one-off `vim.uv.hrtime()` probe around `state.prime_installed()` (before about 139 ms).
- **Manual E2E** (`NVIM_APPNAME=BeastVim-nvim013-packer nvim`), PM spec scenarios: 1 to 3 (notices: a failing `init`, a bad spec file, a broken lazy plugin), 4 (first window), 5 to 9 (update probe: up to date, offline, close mid-probe, press twice, real update). Be picky about the Toast text and position.
- **Leftovers**: `pgrep -f 'ls-remote'` after scenario 7 shows nothing.

# Success Criteria

- [x] Install, load, update, delete, lazy triggers, failed-install memory unchanged.
- [x] First `:Pack` window opens without the roughly 140 ms git wait.
- [x] `u` on an up-to-date plugin does not freeze the editor; same Toast; closing the window or pressing `u` again stops the probe; no stray `git` process.
- [x] 27 notices are Toasts with the same text and level; an early failing `packer.lazy` `init` is still reported.
- [x] No `vim.loop`, no `systemlist` fallback, no hand-built `site/pack/core/opt` outside `config.plugin_dir`.
- [x] `make test TEST_FILE=test/libs/packer` passes (14 plus the new specs); lint clean.
- [x] Startup within noise of 38.45 ms mean.
- [x] Codemap updated through `update-codemap`; tracker row `in progress` with this scope, the second scope `packer-install-logo` pending, and the notes above.

---

# Completed

2026-12-25. Phase 1 tests, phase 2 old-version code, phase 3 plugin-dir helper, phase 4 Toast notices, phase 5 names-only installed set, phase 6 cancellable probe, phase 7 docs and tracker.

- `1ae19c7` test(packer): cover state, import and the build hook before the 0.13 cleanup
- `725ffd0` test(packer): do not assume an order between the commands of a list build
- `cb4a225` refactor(packer): drop the pre-0.10 build fallback and vim.loop in the build step
- `34fbe08` refactor(packer): use vim.uv in the dashboard
- `6b5ae0a` feat(packer): config.plugin_dir, one owner of the plugin folder layout
- `ff1255c` refactor(packer): build hook runs in ev.data.path, other sites use config.plugin_dir
- `0a84a69` feat(packer): notice helper, Toast with a vim.notify fallback before Toast exists
- `ab64c4b` refactor(packer): setup, build and lib-load messages through notice
- `845b52e` refactor(packer): dashboard messages through notice
- `b33ada4` refactor(packer): load, import and command-trigger messages through notice
- `a6389a2` fix(packer): report a failing init instead of swallowing it
- `2bad0ef` perf(packer): state.prime_installed asks vim.pack for names only
- `3c8e9ca` refactor(packer): the dashboard primes the installed set through state
- `f191e04` feat(packer): probe, a cancellable background check that a plugin remote is reachable
- `7051cd0` perf(packer): the update probe no longer blocks the editor
- `0a7cec3` docs(packer): codemap for notice, probe, plugin_dir and prime_installed
- `1f8ee83` docs(nvim-0.13): packer row, first scope done and the install page pending
- `45f25d8` docs(packer): PM and dev spec for the 0.13 review
- `a4837cd` docs(nvim-0.13): packer tracker row gets the PR number
- `083f7ca` test(packer): do not share the _G.state name with the toast specs
- `aa06f87` test(packer): cancel_all spec tracks pids instead of counting with pgrep -f
- `017d030` fix(packer): type the probe for lua-language-server and drop an unreachable guard
- `ca4380e` fix(packer): u cancels the previous probe before it updates

Differences from the plan, all small:
- **26 notices, not 27.** Phase 2 deleted the `systemlist` fallback, which held one `vim.notify`, so phase 4 replaced 26.
- **`probe.lua` is its own module** (the plan put the probe in `ui.lua`): it can be tested with a fake `git` on `PATH`, and `ui.lua` only wires it.
- **One fix outside the plan:** a failing plugin or lib `init` was swallowed silently, because `profile.measure` already returns `ok, err` and the `pcall` around it never failed. PM scenario 1 ("an init fails, a Toast appears") described behavior that did not exist. Fixed in its own commit with two specs that fail without it. The real config logs no init failure before or after, so nothing new appears at startup.
- **A phase 1 spec was wrong and fixed:** a list build starts its commands together, so "in order" was never true.
- The shared `test/libs/packer/helpers/notices.lua` replaced three copies of the recorder.
- **Found by CI, then fixed:** (1) my specs assigned `_G.state`, and lua-language-server merges global field types across files, so the toast specs got "undefined field views" warnings: renamed. (2) The `cancel_all` spec counted sleepers with `pgrep -f`, which on Linux also matches its own `sh -c` wrapper, so it never reached zero: it now tracks the pids the fake `git` writes. (3) `probe.lua` needed type annotations for the checker.
- **Found by the real-UI E2E, then fixed:** pressing `u` twice could show two Toasts, because `vim.pack.update` waits on the network before the second probe starts and the first probe finished in that wait. `u` now cancels the previous probe before it updates.
- **Removed as dead code:** a "stale probe" guard in the task body. `vim.async` drops the result a closing task is awaiting (`_core.lua` `complete_await`), so a cancelled or replaced probe never resumes its body.

Verification:
- Packer specs: 14 before, 58 after (repeated runs stable). Whole repo `make test-parallel`: 2425 tests in 125 spec files pass. `stylua --check lua test` clean.
- Mutation checks: changing a message, the build directory, the deleted-plugin order, or any line of `probe.lua` that matters (the returned process, the hop to the main loop, the staleness guard, the cancel bookkeeping) makes a spec fail.
- First `:Pack` open, real config (24 plugins): `vim.pack.get()` 138.3 ms against `state.prime_installed()` 0.14 ms, same 24 names.
- E2E in tmux with the worktree config, a key typed 0.3 s after `u` on an up-to-date plugin is handled at +0.67 s (old code +1.42 s); the Toast arrives at the same time. PM scenarios 5 to 9: closing mid-probe leaves no Toast and no `git ls-remote` process; `u` twice gives one Toast; offline gives "Failed to update conform.nvim: remote unreachable".
- Startup (hyperfine, 40 runs each, interleaved): main 55.5 and 57.4 ms, worktree 54.3 and 55.1 ms. `scripts/bench-startup.sh` mean 38.99 ms (std 1.18) against 38.45 before.
