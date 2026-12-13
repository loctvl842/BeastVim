---
name: log-init-v0.13.0
description: Log lib - global Log over nvim 0.13 vim.log, one shared beast.log, per-lib levels, startup rotation with numbered gzip archives, :BeastLog viewer
generated: 2026-12-10
---

> PM Spec: [docs/pm-specs/log-init-v0.13.0.md](../pm-specs/log-init-v0.13.0.md)

# Summary

Add `lua/beast/log/`, a lib that wraps nvim 0.13's `vim.log`. `Log.get(name)` returns one `vim.log.new({ name = "beast" })` logger per lib name, each with its own level and a `format_func` closed over that name, so all libs append to `~/.local/state/BeastVim/logs/beast.log` (UTC, pid, level letter, lib, `file:line`, message, `k=v`). Startup rotates by size into numbered gzip archives using copy-then-truncate, prunes by age and count, and a lazy `:BeastLog` command views and filters the file. `_G.Log` is published from `lua/beast/init.lua` before the other libs.

---

# Context

## Problem
BeastVim has no durable diagnostics. Toasts vanish, caught errors (380 `pcall`s) leave nothing, and `vim.log` alone has no rotation, no pid, no per-lib levels, no viewer and uses local time. Libs need one shared way to log before they can be instrumented (later specs, one lib each).

### Solution
A self-contained `beast.log` lib: public API (`get`, `set_level`, `enabled`, `setup`), a pure formatter, an async rotation module, and a lazily loaded command module. Nothing else in the repo changes except one eager `Log.setup` call and the `_G.Log` global in `lua/beast/init.lua`, plus docs.

Verified by spike (2026-12-10): several loggers with the same `name` append cleanly to one file from two processes, `debug.getinfo(3)` in `format_func` reports the real call site, and `vim.log.set_level` on one logger leaves the others alone. Each logger writes its own `[START]` line (local time, written by nvim) on first write.

---

# Research

### Repo Search
- Searched for: `vim.log`, `stdpath("log")`, `stdpath('state')`, `nvim_create_user_command`, `_G.Toast`, `rev-parse`/git sha helpers, gzip handling, existing log/debug utilities, `loaded_gzip`.
- Found: no logger exists. Only `vim.notify` calls (87) and `pcall`s (380). `lua/beast/init.lua:79` publishes `_G.Toast` eagerly (pattern to copy for `_G.Log`); `bigfile` is the closest small lib to mirror (`M.meta`, read-only `config.lua` proxy, `health.lua`). `lsp/init.lua:119` and `starter/init.lua:495` register `Beast*` user commands inside lib setup. The root `init.lua` sets `vim.g.loaded_gzip = 1` (bundled gzip plugin disabled for startup time), so `.gz` buffers do NOT open as text: archives are decompressed by `:BeastLog archives` itself with `gzip -dc` (found when implementing Phase 3; the first draft of this spec assumed the plugin). `lua/beast/profile.lua` is a profiler, not a logger.
- Reuse opportunity: Yes - lib layout (`init/config/health/meta`), read-only config proxy, `Util.mod` loading, `vim.ui.select` replacement lib for the archive picker, `Toast` for user notices.

### Built-in / Existing Lib Check
- Checked: nvim 0.13 `vim.log` (`runtime/lua/vim/log.lua`), `vim.uv` (`fs_stat`, `fs_copyfile`, `fs_rename`, `fs_unlink`, `fs_scandir`, `fs_utime`, `fs_mkdir`, `gettimeofday`, `os_getpid`), `vim.system`, `vim.fs`, `vim.fn.stdpath("log"|"config")`, `os.date("!...")`, `vim.ui.select`, git libs.
- Found: `vim.log` covers file open (append, lazy), level filter, format hook, a `[START]` marker (not wanted: local time, one per lib, so its writer is bypassed). It does not cover rotation, pid, UTC, per-lib scoping, filtering UI. `vim.log` opens files with `io.open(..., "a")` (O_APPEND), which is what makes truncate-while-open safe. Git lib not reused for the sha: it would pull the git lib into startup; reading `.git/HEAD` is a few `io.open`s.
- Decision: **Use** `vim.log` for writing; **Reuse** lib conventions, `vim.ui.select`, `Toast`; **Build** formatter, rotation, command, config/env parsing.

---

# Architecture Changes

- `lua/beast/log/init.lua` (new) - `M.meta`, `M.setup(opts)`, `M.get(name)`, `M.set_level(name, level)`, `M.enabled(logger, level)`; logger cache; no-op logger when the file is unwritable.
- `lua/beast/log/config.lua` (new) - defaults, `Beast.Log.Config`, read-only proxy, `BEAST_LOG` parsing, level-name to `vim.log.levels` mapping.
- `lua/beast/log/format.lua` (new) - builds the `format_func` for a lib name: UTC ms timestamp, pid, level letter, name, relative `file:line`, message, `k=v`.
- `lua/beast/log/rotate.lua` (new) - startup rotation: prune, shift, copy-then-truncate, async gzip, plain-archive retry, lock.
- `lua/beast/log/cmd.lua` (new) - `:BeastLog` implementation, loaded on first use only.
- `lua/beast/log/health.lua` (new) - `:checkhealth` for dir writable, gzip present, size, archives.
- `lua/beast/init.lua` (modified) - `_G.Log = require("beast.log")`, `Log.setup(cfg.log or {})` before notify/toast; add `log` to the config type if one exists.
- `test/log/*_spec.lua` (new) - format, levels/env, rotate, cmd, disabled.
- `scripts/bench-log.lua` (new) - suppressed-call cost, written-call cost, setup cost.
- `docs/CODEMAP/libraries.md`, `docs/development/lib-conventions.md`, `docs/development/benchmarking.md`, `DEVELOPMENT.md` (modified) - lib entry, logging section, bench row, logging rules (logging convention for libs).

### Key design decisions

1. **One logger per lib name, all `name = "beast"`.** `vim.log.new` derives the path from `name` only, so every logger shares `beast.log`. The display lib name lives in our `format_func` closure, not in `name`. No wrapper function sits between the caller and the writer, so `debug.getinfo(3)` in `format_func` is the real call site.
2. **Format.** `2026-12-10T08:12:03.412Z pid=8123 W finder  picker.lua:88  message  k=v`. Time from `vim.uv.gettimeofday()` + `os.date("!%Y-%m-%dT%H:%M:%S")`. Source path relative to `stdpath("config")`, else basename. First arg is the message (strings as is, others `vim.inspect` single line); a following table is context rendered as `k=v` with sorted keys (strings containing spaces quoted); any other extra args appended via `vim.inspect`. Multi-line text (tracebacks) is written as continuation lines starting with a tab, so `:BeastLog` keeps them with their parent line. **Writing, entry size and spam control.** `vim.log` takes no cross-process lock: it opens the file with `O_APPEND` and does `write` + `flush` through C stdio, so an entry stays whole only if it fits the 4096-byte stdio buffer (measured 2026-12-12, 4 nvims x 300 lines: 0/1200 corrupted at 4000 bytes or less, 1014/1200 at 4090, about 1120+/1200 at 8 KB and above). A single `uv.fs_write` on an `O_APPEND` fd has no such limit: 4 processes x 100 appends of 20 KB, 200 KB and 2 MB payloads gave 0 corrupted lines. `vim.log` also writes a local-time `[START] ... logging initiated` line each time it opens a file (one per lib), which does not belong in a UTC log. So the formatter does the writing for every entry: it appends the whole entry with one `uv.fs_write` on a shared lazily opened `O_APPEND` fd and returns `nil`, so `vim.log` only does level filtering and never opens the file (changed after Phase 1: the first design returned entries up to 4000 bytes to `vim.log` and wrote only longer ones itself). Nothing but entries is ever written to `beast.log`. A safety cap `max_entry` (default 256 KB) truncates with `...[truncated]` beyond that only. Spam control (per process): a key `lib + file:line` allows `spam.burst` (default 5) entries per `spam.window_ms` (default 1000); further entries from the same key are dropped and counted. When the window ends, the next entry from that key (or `VimLeavePre`) first writes one line `suppressed  dropped=57 key=finder:picker.lua:88`. The first entries of any error are therefore always kept in full; only the repeats of one spamming call site are lost. `spam.burst = 0` disables it.
3. **Levels.** Names `trace|debug|info|warn|error|off`, default `info`. Resolution for a lib, first match wins: runtime override (`set_level`, `*` included), `BEAST_LOG` entry for the lib, `BEAST_LOG` `*`, `levels[lib]`, `level`. `BEAST_LOG` always beats the settings, so `BEAST_LOG=*=off` silences every lib (even when the user's config sets per-lib levels); within each source the lib beats `*`. Unknown names or levels in `BEAST_LOG` are ignored and reported with one WARN line.
4. **Rotation is deferred, async where it matters, and lock-guarded.** `Log.setup` only schedules `Rotate.run(log, done)` after `VimEnter` (immediately via `vim.schedule` when setup runs late); setting `rotate = false` skips it. The run does a few metadata calls (`mkdir`, `scandir`, `stat`, `rename`, `unlink`, each microseconds) and hands the two operations that grow with the data to libuv: `fs_copyfile` (threadpool) and `gzip` (`vim.system`). The main thread never waits on either. It is safe next to writers because copy-then-truncate does not depend on write ordering (every writer opens with O_APPEND). Steps:
   (a) lock: `fs_mkdir(logs/beast.log.lock)` is atomic; if it exists and is younger than 60 s another instance is running, so stop (and leave its lock alone);
   (b) prune archives older than `keep_days` (mtime) or numbered above `keep_max`;
   (c) if `beast.log` is larger than `rotate_size`: shift `beast.log-N(.gz)` to `-(N+1)` from the highest down (renames keep mtime; the last one falls off), then `fs_copyfile(beast.log, beast.log-1)` async, then truncate with `fs_open("r+")` + `fs_ftruncate(fd, 0)`;
   (d) if `compress` and `gzip` is executable, one `gzip -f` over every plain `beast.log-N` (this is also the retry of an earlier failed or missing gzip, so it runs even when no rotation was due); on failure log ERROR and leave the plain files;
   (e) remove the lock; when the file was rotated, the callback writes a `rotated` INFO line and repeats the start line so the new `beast.log` begins with this session's header.
   Any exception inside a callback is logged ERROR, releases the lock and ends the run.
   **Interruption safety** (nvim quits or crashes mid-run): after (b) only an older file is missing; during (c) a numbering gap; after the copy but before the truncate the content exists in both files (duplicate, harmless); after the truncate but before gzip a plain `beast.log-1` remains and the next run compresses it; a stale lock expires after 60 s. Lines written between copy and truncate are lost (milliseconds, accepted). Lines this process writes between startup and the end of the run land in the archive, not the new file.
   **Limits:** the size check happens once per session, so a session that stays open for days can exceed `rotate_size` until the next start.
5. **Unwritable log dir.** After rotation `setup` probes with `fs_open(path, "a")`. On failure `Log` swaps in a shared no-op logger for every `get`, and schedules one `Toast` (scheduled because Toast is set up after Log). Mid-session failures are left to `vim.log`'s own error notify.
6. **Startup header.** After the probe, the `beast` logger writes `start  nvim=0.13.0 sha=<short> cwd=<cwd>`. The sha comes from reading `<config>/.git/HEAD` and the ref file or `packed-refs`; `unknown` on any failure.
7. **`:BeastLog`.** Registered in `setup` with a tiny stub (completion data is static: lib names come from the loaded loggers, plus `archives`, `set`, `level=`, `pid=`); `cmd.lua` is required on first invocation. No arguments: `:split` the real `beast.log` read-only, cursor at the end. With filters: read the file, keep lines matching lib/level/pid plus their tab continuation lines, show in a scratch read-only buffer (`filetype=beastlog`, `nofile`). `archives` lists `beast.log-N(.gz)` with size and mtime (UTC) through `vim.ui.select`; a plain archive opens like the live file, a `.gz` is decompressed with `gzip -dc` (async) into a read-only scratch buffer, because the bundled gzip plugin is disabled in `init.lua`. `set <lib> <level>` calls `Log.set_level` (`*` for all).

---

---

## Pseudo code

### A. What every lib does (usage, applied one lib at a time in later specs)

```lua
-- top of lib/init.lua (or the submodule that logs); no require, Log is global
local log = Log.get(M.meta.name)            -- "finder", cached; level from setup/BEAST_LOG

-- 1. lifecycle -> INFO (a few lines per user action, never per keystroke)
log.info("picker opened", { source = src, cwd = cwd })
log.info("job exit", { cmd = cmd[1], code = code, ms = elapsed })

-- 2. swallowed failure -> ERROR, written explicitly where the lib handles it
local ok, err = pcall(fn)
if not ok then log.error("fn failed", { err = err }) end

-- 3. fallback / degraded -> WARN
log.warn("index stale, rebuilding", { files = n })

-- 4. decisions and inputs, non-hot path -> DEBUG (off by default)
log.debug("source resolved", { source = src, reason = "cwd is git root" })

-- 5. expensive context: guard so a suppressed call does no work
if Log.enabled(log, vim.log.levels.DEBUG) then
  log.debug("items", { sample = vim.inspect(items, { depth = 2 }) })
end

-- 6. async callbacks (uv callbacks, vim.system on_exit) are fine:
--    the writer only uses io.write/os.date/vim.inspect, no vim.api calls
vim.system(cmd, {}, function(out) log.info("git done", { code = out.code }) end)
```

Rules the lib follows: never log from statusline, scroll, decoration providers, `on_key`, per-redraw callbacks (a bench result must not depend on logging; `BEAST_LOG=*=off` silences every lib); user-facing messages stay `Toast`; a message is a short constant string and variable data goes in the `k=v` table (greppable).

### B. Illustrative per-lib instrumentation points (scope for the later specs, not this one)

```text
finder   INFO  picker open/close, source start/exit(code, ms)    ERROR swallowed source/parse failures
git      INFO  repo attach, blame job exit(code)                 WARN  fallback to slow path; ERROR status parse
lsp      INFO  server start/attach/exit(code)                    WARN  server missing, retry
session  INFO  save/restore(files, ms)                           ERROR restore failure
packer   INFO  install/update/clean per plugin(ms)               ERROR build failure with stderr tail
review   INFO  agent adapter connect/disconnect                  ERROR protocol parse errors
messages INFO  ui2 attach                                        (message mirroring is its own spec)
```

### C. Log lib internals

```lua
-- Log.setup(opts)
cfg = config.setup(opts)                       -- env BEAST_LOG overrides opts
if rotate.due(cfg) then after_VimEnter(rotate.run, cfg) end   -- async, off the main thread
if not probe_append(path) then
  disabled = true; vim.schedule(function() Toast("Logging disabled: cannot write " .. path, "WARN") end)
end
Log.get("beast").info("start", { nvim = ver, sha = git_sha(), cwd = vim.uv.cwd() })

-- Log.get(name)
if disabled then return NOOP end
return loggers[name] or create(name)
create(name):
  level  = runtime[name] or cfg.levels[name] or env[name] or env["*"] or cfg.level
  logger = vim.log.new({ name = "beast", level = level, format_func = format.new(name) })
  loggers[name] = logger

-- format.new(name) returns:
function(min_level, level, msg, ctx, ...)
  if level < min_level then return nil end     -- cheap early exit
  local info = debug.getinfo(3, "Sl")           -- format_func <- writer <- the lib's call
  local key = name .. ":" .. rel(info.source) .. ":" .. info.currentline
  local pending = spam.check(key)               -- nil = allowed; table = drop (counted)
  if pending == DROP then return nil end
  local line = fmt("%s pid=%d %s %-7s %s:%d  %s%s\n", utc_ms(), pid, LETTER[level], name, rel(info.source), info.currentline, text(msg), kv(ctx, ...))
  line = spam.summary(key) .. line             -- "suppressed key=... dropped=N" when a window just ended
  if #line > cfg.max_entry then line = line:sub(1, cfg.max_entry - 16) .. "...[truncated]\n" end
  fd = fd or uv.fs_open(path, "a", 420)         -- O_APPEND, shared by all scopes
  if fd then uv.fs_write(fd, line, -1) end      -- one syscall, whole entry, any size
  return nil                                    -- vim.log writes nothing, never opens the file
end
-- VimLeavePre: spam.flush() writes pending "suppressed" summaries
```

## Implementation Phases

## Phase 1: Core API - `Log.get`, formatter, levels, global
Minimum slice: libs can log to `beast.log` with correct lines and levels. No rotation yet.

1. **Config** (File: `lua/beast/log/config.lua`)
   - Action: defaults (`level="info"`, `levels={}`, `rotate_size=5*1024*1024`, `keep_days=7`, `keep_max=7`, `compress=true`, `max_entry=256*1024`, `spam={ burst=5, window_ms=1000 }`), `---@class Beast.Log.Config`, read-only proxy per lib-conventions, `parse_env(str)` returning `{ default?, levels }`, `to_level(name)`.
   - Why: single source of truth; env parsing isolated and testable.
   - Depends on: None
   - Risk: Low

2. **Formatter** (File: `lua/beast/log/format.lua`)
   - Action: `M.new(name)` returns `format_func`; implements decision 2; call site is `debug.getinfo(3)`; pid cached once; entries over 4000 bytes take the single-`uv.fs_write` path, `max_entry` cap, per-call-site rate limit with suppressed summary and `VimLeavePre` flush (decision 2).
   - Why: pure, unit-testable; the only place that touches `debug.getinfo`.
   - Depends on: None
   - Risk: Medium (stack depth must stay at exactly one frame above the writer; covered by a spec that asserts `file:line`)

3. **Public API** (File: `lua/beast/log/init.lua`)
   - Action: `M.meta`, `M.setup(opts)` (writes config, applies env, probes writability), `M.get(name)` (cached `vim.log.new{ name="beast", level=resolved, format_func=Format.new(name) }`, no-op logger when disabled), `M.set_level(name, level)` (`*` supported; stores override for loggers created later), `M.enabled(logger, level)` (`vim.log.get_level(logger) <= level`, so callers can skip building expensive context).
   - Why: the lib's whole public surface.
   - Depends on: Steps 1-2
   - Risk: Medium (no-op logger must have the same surface as `vim.Log`)

4. **Publish the global** (File: `lua/beast/init.lua`)
   - Action: before the notify/toast block add `_G.Log = require("beast.log")` and `Log.setup(cfg.log or {})`.
   - Why: every lib can use `Log` with no require; set up before Toast so later specs can log from Toast.
   - Depends on: Step 3
   - Risk: Low

5. **Specs** (File: `test/log/format_spec.lua`, `levels_spec.lua`)
   - Action: child nvim with `XDG_STATE_HOME` pointing to a temp dir. Assert line shape and UTC `Z`, correct `file:line` for direct calls, `k=v` rendering, continuation lines, per-lib level suppression, `BEAST_LOG` precedence and bad input, `set_level` before/after `get`, two loggers one file, entries over 4000 bytes truncated with the marker and ending in a newline, a multi-process test (4 child processes x 300 entries of 3900 bytes, plus 4 x 100 entries of 20 KB, 200 KB and 1 MB with a checksum per entry: zero corrupted lines and every long entry byte-identical), a long error (100 KB message) written whole, `max_entry` truncation marker, and spam control (1000 identical calls in a loop produce 5 lines plus one `suppressed ... dropped=995`; the same message from a different call site is unaffected; the first entry is always whole; `burst=0` disables).
   - Depends on: Steps 1-4
   - Risk: Low

## Phase 2: Rotation, retention, startup header
Independent of the viewer; mergeable on its own.

1. **Rotation module** (File: `lua/beast/log/rotate.lua`)
   - Action: `M.run(log, done?)` implementing decision 4; `copyfile` and `gzip` are async, callbacks are wrapped so a failure is logged ERROR (to `log`), releases the lock and ends the run; `done(rotated?)` is called at the end (used by `Log.setup` and by specs). Does not use `beast.libs.async` (that is a main-thread coroutine scheduler, not a callback orchestrator).
   - Why: keeps `init.lua` small; one place for filesystem logic; zero main-thread blocking.
   - Depends on: Phase 1
   - Risk: High (data loss window, concurrent instances, interruption mid-chain; mitigated by lock, copy-then-truncate and the ordered steps in decision 4)

2. **Hook into setup + header** (File: `lua/beast/log/init.lua`)
   - Action: `M.setup` runs the writability probe and writes the start line (decision 6) synchronously, then, unless `rotate = false`, schedules `Rotate.run(own_logger, done)` after `VimEnter`. `done` writes `rotated` and re-writes the start line when the live file was rotated. The `rotate` setting (default true) is the only addition to the PM spec's settings.
   - Depends on: Step 1
   - Risk: Low (nothing runs on the startup path but the probe and a scheduled call; measured in Phase 4 bench)

3. **Specs** (File: `test/log/rotate_spec.lua`)
   - Action: fixtures in temp dir; backdate with `vim.uv.fs_utime`. Cases (use `Rotate.run(cfg, done)` with `vim.wait` on `done`): below threshold no-op; above threshold produces `beast.log-1.gz` (wait with `vim.wait`) and empty `beast.log`; shift `-1,-2,-3`; `keep_max` cap; `keep_days` prune; `compress=false`; gzip missing (PATH emptied) leaves plain archive and later startup compresses it; stale and fresh lock; interruption at each step (call the chain with a step limit, then run a fresh chain: no data loss beyond the documented window, no error); the new `beast.log` starts with `rotated` and start lines; the main thread is never blocked (a 1 ms timer in the child nvim ticks at least every 5 ms while a 6 MB rotation runs); second instance appending during rotation keeps working; unwritable dir gives no-op logger and no error.
   - Depends on: Steps 1-2
   - Risk: Medium (async gzip timing in tests)

## Phase 3: `:BeastLog` and health
1. **Command** (File: `lua/beast/log/cmd.lua`, `init.lua` stub)
   - Action: decision 7. Argument grammar: bare word = lib, `level=E|W|...`, `pid=N`, `archives`, `set <lib> <level>`. Completion lists lib names seen by `Log.get`, levels, `archives`, `set`. Toasts for user notices (e.g. "no matching lines"). No keymaps.
   - Depends on: Phase 1
   - Risk: Medium (reading a large live file; reads only the live file, which is capped at roughly `rotate_size` plus session growth)

2. **Health** (File: `lua/beast/log/health.lua`)
   - Action: log dir writable, file size vs `rotate_size`, gzip executable, archive count and total size, configured vs effective levels.
   - Depends on: Phase 1
   - Risk: Low

3. **Specs** (File: `test/log/cmd_spec.lua`)
   - Action: filter by lib, level, pid keeps continuation lines; `set` changes level at runtime; `archives` lists and opens a `.gz` as text.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 4: Bench and docs
1. **Bench** (File: `scripts/bench-log.lua`)
   - Action: measure `Log.setup` without rotation, a suppressed `log.debug` at info (target: sub-microsecond class, no I/O), a written `log.info`, and rotation of a 6 MB file (longest main-loop stall while it runs, measured with a 1 ms `uv` timer; target under 5 ms). Last line `BENCH name=log ... status=PASS|FAIL`. Run `./scripts/bench-startup.sh` before and after Phase 2 and compare.
   - Risk: Low

2. **Docs** (File: `docs/CODEMAP/libraries.md`, `docs/development/lib-conventions.md`, `docs/development/benchmarking.md`, `DEVELOPMENT.md`)
   - Action: lib tree entry; new "Logging" section (scope = `M.meta.name`, level policy, never log in hot paths, a bench result must not depend on logging; `BEAST_LOG=*=off` silences every lib); bench row; keep the `DEVELOPMENT.md` "Logging message convention" section (already written with this spec) in sync with the final API: message shape (short constant, lowercase, no variable data, one line), context keys (`err`, `code`, `ms`, `n`, `path`, `src`, `cmd`, handles) and no secrets, errors passed whole and never shortened by the caller, levels, efficiency rules, why entries must go through `Log`. Do not touch auto-generated files.
   - Risk: Low

---

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/log` (new specs above); also `make test` to confirm no regression from the `init.lua` change.
- Bench: `nvim --clean --headless -l scripts/bench-log.lua`; `./scripts/bench-startup.sh` before/after (hyperfine numbers are authoritative). Because `Log` is a global used by hot libs later, the bench pins the suppressed-call cost.
- Type check: `lua-language-server --check . --checklevel=Warning` (command in DEVELOPMENT.md); `vim.Log` private fields may need `---@diagnostic` handling in the no-op logger.
- Manual (PM spec scenarios, run with `NVIM_APPNAME=BeastVim`):
  - 1, 2, 3: write lines and an explicit `log.error` after a failing pcall, inspect with `:BeastLog level=E`.
  - 4: `BEAST_LOG=finder=debug nvim`, then `:BeastLog set finder trace`.
  - 5: two nvims, `:BeastLog pid=<n>`.
  - 6, 7: pad `beast.log` over 5 MB (`yes line | head -c 6000000`), restart, verify `beast.log-1.gz`; repeat with `PATH` lacking `gzip`.
  - 8: `:BeastLog archives`.
  - 9: `chmod -w` the log dir, start nvim, expect a single toast.
  - Open a second nvim during rotation of the first and confirm both keep logging.

# Success Criteria

From the PM spec:
- [x] Every line shows UTC time (ms, ISO 8601 with Z), pid, level, lib, file:line, message and details
- [x] Two nvim instances write to one file without corrupted lines
- [x] `Log` is a global available to every lib without a require
- [x] `Log.get(name)` returns a logger with trace, debug, info, warn, error; each lib has its own level
- [x] An explicit `log.error(...)` after a lib's own pcall appears as an ERROR line pointing at the calling line
- [x] keep_days, keep_max, rotate_size, compress, level and levels are settings
- [x] A start line records nvim version, BeastVim version, pid and folder
- [x] BEAST_LOG sets levels per lib at startup; `*` sets all
- [x] :BeastLog opens, filters by lib, level and pid, changes levels, and opens archives
- [x] Starting with a file over 5 MB produces beast.log-1.gz and an empty beast.log, older archives shifted up
- [x] Archives older than keep_days or beyond keep_max are gone after startup
- [x] Rotation does not noticeably delay startup
- [x] No log calls exist in statusline, scroll or key-to-paint code
- [x] A bench result does not depend on logging (hot paths never log); `bench-log.lua` PASS and `Log` adds nothing measurable to startup (60.9 vs 59.9 ms, sigma about 3 ms)
- [x] A read-only log folder does not break neovim and shows at most one toast

Technical gates:
- [x] `make test` passes; `lua-language-server --check` clean at Warning
- [x] `bench-log.lua` PASS; `bench-startup.sh` shows no measurable regression versus before Phase 2
- [x] `lib-conventions.md` checklist satisfied (`M.meta`, read-only config, `health.lua`, docs entry)
- [x] Suppressed log call performs no I/O and no table allocation beyond its arguments

---

# Decisions for you

1. **Header at setup vs deferred.** Recommend writing it at setup (one `io.open` at startup, ~tens of microseconds); we measure in the bench and defer to `VimEnter` only if it shows up.
2. **Filtered view as scratch buffer vs quickfix.** Recommend a read-only scratch buffer (keeps tab continuation lines, supports `/` search); quickfix is the alternative if you want jump-to-source.
3. **Gaps in the PM spec resolved here, tell me if wrong:** a `.lock` directory for concurrent rotation; `.log-N` plain archives (no `.gz`) are retried at the next startup; `:BeastLog set` with no filter lib uses `*`.

---

## Completed

2026-12-13 - All four phases: core API (Phase 1), async rotation and start line (Phase 2), `:BeastLog` and health (Phase 3), bench and docs (Phase 4).

- `85e0f51` docs(log): pm spec, dev spec and logging message convention for the Log lib
- `d7fbfc2` feat(log): config with defaults, BEAST_LOG parsing and level resolution
- `4cfb10d` feat(log): formatter with whole long entries and per call site spam control
- `dd93bc9` feat(log): Log.get, set_level, enabled and unwritable-dir fallback
- `ce16386` feat(log): publish the Log global before the other libs
- `da8df2c` test(log): specs for format, long entries, spam control, levels and unwritable dir
- `b1e4b01` style(messages): stylua formatting of the ui2 guard
- `352b7fb` fix(log): call site for C frames and string chunks, BEAST_LOG beats settings, keep held loggers on re-setup
- `6ae8025` docs(log): level order, calling rules and summary key order after the phase 1 review
- `2fe0207` feat(log): async rotation with numbered gzip archives, pruning and session start line
- `7f4ea87` test(log): rotation, retention, lock and concurrent append specs
- `9f3febf` docs(log): rotation design as built (deferred run, async copy and gzip, rotate setting)
- `6f16a74` feat(log): :BeastLog (view, filter, archives, set, completion) and :checkhealth
- `d404b68` test(log): :BeastLog filters, set, archives, completion and health
- `c92975b` docs(log): archives are decompressed by :BeastLog, the gzip plugin is disabled in init.lua
- `5871d4d` feat(log): bench for call cost, setup and rotation stall; logging conventions and bench row in dev docs
- `7190634` fix(log): plain scratch buffer names in :BeastLog
- `d614236` fix(log): rotation robustness - single finish, stale-lock takeover, failed copy or truncate, keep_max 0
- `202b3b2` test(log): done throwing, keep_max 0, interrupted-run resume, wait on content
- `c7e4511` docs(log): bench env, archive opening and bench wording match the code

Verification: `make test` 2063 passed (63 new in `test/log`: format 21, levels 14, rotate 15, cmd 15 incl. health); `stylua --check lua test scripts` clean; LuaLS reports nothing in the log lib or its specs (71 older warnings elsewhere); `scripts/bench-log.lua` PASS (suppressed call 68 ns in the interpreter, written entry 3.3 us, 100 KB entry 180 us, `Log.setup` 0.4 ms, rotation main-loop stall 2.3 ms); startup 59.9 ms before vs 60.9 ms with `Log` (hyperfine, 40 runs, sigma about 3 ms, unchanged within noise). Two code reviews (phase 1, phases 2-4) found no blocking issues; their warnings were fixed. Mutation check: raising the 4000-byte threshold above the stdio buffer makes the 4-process spec fail.

Deviations from the spec as first written (the spec text was updated to match): level order is runtime, `BEAST_LOG` lib, `BEAST_LOG` `*`, `levels[lib]`, `level`; rotation does metadata calls synchronously and only the copy and gzip asynchronously, and `Rotate.run(log, done)` replaces `due`/`run(config, done)`; new `rotate` setting; archives are decompressed by `:BeastLog` with `gzip -dc` because `init.lua` disables the bundled gzip plugin; `test/helper.lua` forwards `LUA_PATH` and accepts `env`. Also reformatted `lua/beast/libs/messages/init.lua` with stylua (pre-existing check failure).

### Follow-up: highlighting (2026-12-13)

Asked after the spec was completed, so it is not in the PM spec. `beast.log` and its plain archives (`beast.log-N`) get filetype `beastlog` through `vim.filetype.add` in `Log.setup`, so `:e`, the finder and `:BeastLog` all agree (before, `:BeastLog` left the real file's filetype empty). `highlight.lua` paints lines with a decoration provider (only visible lines; entries over 100 KB cost the same, only the first 400 bytes of a line are parsed), registered on the first `beastlog` buffer; `highlights.lua` uses three calm tiers from the theme palette (chosen from a rendered preview of four options, "Balanced tiers"): time, pid, source, context keys, continuation lines and `suppressed` at `dimmed2` (4.6:1 on the Monokai Pro background), the lib name and context values at `dimmed1` (7.8:1), the message at the normal text color; only the level letter is colored (bold, accent colors), and nothing is italic. The first version linked to `Comment` (2.9:1, italic) and looked too dim next to the bright message. Specs: `test/log/highlight_spec.lua` (pure `spans()`, filetype for every way of opening the file, rendered screen attributes). Note for `vim.filetype.add`: a pattern key must not end in `$` (it is anchored by itself, and `$` makes it never match).

### Follow-up: Log is core, set up first (2026-12-13)

`Log` is BeastVim itself, not a lib, so it moved from `lua/beast/libs/log/` to `lua/beast/log/` (specs to `test/log/`, requires `beast.log.*`), and lost its `M.meta` (a lib-only contract). `beast.setup` now publishes `_G.Log` and runs `Log.setup(cfg.log)` as its first statements, before `beast.libs.packer`, `beast.option` and the modules `Util.mod` loads, because the convention is `Log.get` at the top of a module and those modules (Key, Git, View, Treesitter, Mason, packer) would otherwise fail on a nil `Log` once instrumented. There is deliberately no guard and no source-order test: a module loaded before `Log` exists must fail loudly. The paths in the sections above were updated to the new location. `docs/dev-specs/packer-logging.md` (a separate spec) still mentions the old path.

### Follow-up: vertical window and `q` (2026-12-13)

`:BeastLog` (live file, filtered views and decompressed archives) opens a full-height vertical window at the right edge, like `:help` moved with `wincmd L`, instead of a bottom split. Every `beastlog` buffer, however it was opened, gets a buffer-local `q` (from the `FileType` autocmd in `Log.setup`) that quits the log: it closes the window (unless it is the only one) and deletes the buffer, so it does not stay in the buffer list. Specs: `test/log/cmd_spec.lua` ("opens in a vertical split on the right", "quits with q").
