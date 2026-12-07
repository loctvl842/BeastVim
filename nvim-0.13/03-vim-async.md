# vim.async (|lua-async|) vs lua/beast/libs/async.lua

## TL;DR
- 0.13 adds `vim.async`: structured-concurrency tasks, `await`/`pawait`, cooperative `close()`, `iter`, `semaphore`, `timeout`, `sleep`; `vim.system`/`vim.net.request` become awaitable and closable.
- BeastVim's `beast.libs.async` is NOT the same thing: it is a CPU time-sliced scheduler (a `uv_check` stepping coroutines with a 10 ms budget). vim.async has no time-slicing, so it cannot replace the lib 1:1.
- Only 2 consumers (finder `pipeline/match.lua`, `matcher.lua`); the other ~33 `vim.system` call sites are plain callbacks, not coroutines.
- Recommendation: do not delete, do not make a shim. Narrow the lib to a "time-sliced yield" helper, move task lifecycle (cancel, wake/sleep) to vim.async when >= 0.13, and adopt `vim.async` for new I/O code (git, gh/gl, treesitter install) opportunistically.
- Priority P2 (nothing breaks), effort M (finder loader/matcher rewrite is the only risky part).

## Upstream status
- Core: PR #34473 "feat(lua): add vim.async" merged 2026-09-03. Help tag: #41798 (merged). `vim.pack` refactored onto it: #41701. Async healthchecks: #41673.
- Follow-ups merged: #42595 (async completion errors / discarded callbacks), #42726 (`Task:wait()` CTRL-C reports "interrupted"), #42695 (`SystemObj:wait()` `cond` predicate), #42734 (`vim.system` `close()` stops process, is `vim.async.Closable`), #42742 (`Task:close()` no longer hangs if a descendant holds the pipes). Open: #42335 (docs: misc, minor).
- news.txt (0.13, LUA section) lists all of the above; no deprecation entry. Not flagged experimental in news, but the module is new: expect API churn until release (`Task:_*`, `vim.async._queue/_event/_future` are private).
- Source read: `runtime/lua/vim/async.lua`, `async/_core.lua`, `_queue.lua`, `_semaphore.lua`, `_runtime.lua`, `runtime/doc/lua.txt` (vim.net.request ~L4636, vim.system ~L5424). Public surface is `vim.async` (+ `vim.async.semaphore`); `_queue`/`_event` are underscore-private.

## What it is
```lua
local async = vim.async
local task = async.run(function()            -- top-level task starts immediately
  async.sleep(1000)
  local err, stat = async.await(2, fs_stat, 'notes.txt')   -- (argc, cb-fn, ...)
  local res = async.await(3, vim.system, { 'sleep', '10' }, {})  -- closable: close() kills proc
  local ok, e = async.pawait(task2)           -- async pcall
  return 'done'
end)
task:wait(5000); task:pwait(); task:close(cb); task:detach(); task:on_complete(cb); task:status()
async.wrap(argc, fn); async.iter(tasks); async.timeout(ms, task); async.checkpoint(); async.is_closing()
local sem = async.semaphore(4)
```
Semantics that matter here:
- Ownership: a task created inside a task is a child; parent finishes only after children, unhandled child failure fails the parent and closes siblings. `:detach()` opts out.
- Cancellation is cooperative: `close()` takes effect at the next checkpoint (await/pawait/checkpoint/return). Suspended closable ops (timer, child task, `vim.system` handle) are closed first.
- `checkpoint()` explicitly does NOT yield to the event loop. `sleep(0)` / `await(1, vim.schedule)` is the way to yield; resumption goes through `vim.schedule`.
- `Task:wait()` pumps `vim.wait`; CTRL-C raises "interrupted". No preemption, no time budget, no priorities.
- `SystemObj:wait(timeout, cond)`; `SystemObj:close()`; wait escalates SIGTERM -> SIGKILL after 2 s.

## Impact on BeastVim

### Current lib surface (lua/beast/libs/async.lua, 143 lines)
`spawn(fn) -> Task`, `Task:suspend/resume/running/on_done/abort`, `yielder(ms)`. Scheduler: one `uv_check`, LIFO-ish step over `_active`, 10 ms total budget per loop tick, errors re-raised via `vim.schedule`. Consumers verified by grep: only `lua/beast/libs/finder/pipeline/match.lua` and `lua/beast/libs/finder/matcher.lua` (plus a doc mention in `finder/docs/pipeline-overhaul.md`). No other file uses `coroutine.*` or `beast.libs.async`.

### API mapping table
| BeastVim primitive | Used by | vim.async equivalent | Fit |
|---|---|---|---|
| `async.spawn(fn)` | match.lua:159, matcher.lua:321 | `vim.async.run(fn)` | Partial: run starts immediately and steps only on events, not per-tick with a budget. A top-level task is fine, but the body must self-yield. |
| `async.yielder(ms)` (counter + hrtime, `coroutine.yield()` every 100 iters once `ms` elapsed) | match.lua:161, matcher.lua:348 | `vim.async.sleep(0)` or `vim.async.await(vim.schedule)` inside a hand-written time check | No direct equivalent. Keep our time-check, replace only the raw `coroutine.yield()`. |
| global 10 ms/tick budget across all tasks | scheduler `step()` | none | Gap in vim.async: no fairness across tasks; each task yields to the loop independently. |
| `Task:abort()` (drop from queues, no cleanup) | match.lua:77,237,240,287,290; matcher | `task:close()` | Better: cooperative, runs cleanup, closes children. Needs an `is_closing()` check in the long loop (vim.async cannot interrupt a pure-CPU loop between checkpoints). |
| `Task:suspend()` / `Task:resume()` (loader sleeps until source delivers) | match.lua:194 (`suspend` + bare `coroutine.yield()`), match.lua:136 (`resume`) | `await(function(cb) wake = cb end)` and call `wake()` from `wake()` in the source callback; or a queue (`vim.async._queue` is private) | Clean replacement; removes the raw `coroutine.yield()` that today only works because we own the scheduler. |
| `Task:running()` | match.lua | `task:status()` / `not task:completed()` | Direct. |
| `Task:on_done(cb)` | (defined; no external caller found) | `task:on_complete(cb)` | Direct. Dead code today. |
| error surfacing (`vim.schedule(error(...))`) | scheduler | task failure with traceback; `raise_on_error`, `task:traceback()` | Better. |
| (none) | - | `await`, `pawait`, `wrap`, `iter`, `semaphore`, `timeout`, `sleep`, child scopes | New capability; see below. |

### Gaps both ways
vim.async lacks (needed by BeastVim finder): time-sliced CPU scheduling / cross-task budget, a public queue/event, pause-without-await primitive, 0.12 availability.
BeastVim lib lacks: awaiting I/O, results/errors from a task, cancellation propagation, child scopes, timeouts, concurrency limits, `wait()` from sync code. Nothing in the lib is irreplaceable except the budgeted stepping.

### Other consumers (not using the lib, candidate adopters)
| File | Current code | Opportunity |
|---|---|---|
| `libs/git/repo.lua` (6 `vim.system` callbacks, e.g. L52, 85, 100, 135, 156, 188), `git/apply.lua:21`, `git/blame.lua:241`, `git/blame_view.lua:187` | callback pyramid | `async.await(3, vim.system, cmd, opts)` flattens rev-parse -> show -> diff chains; `task:close()` replaces hand-rolled stale checks. Opportunity only. |
| `libs/explorer/git.lua:358,455` (`git_job` kept as handle) | stores `SystemObj`, kills on refresh | Task per refresh; `close()` now stops the process (#42734). |
| `libs/finder/source/gh/api.lua:182-496`, `gl/api.lua:144` | callback + `Handle` returned to caller for cancel; gl uses `timeout=` | Wrap in task; `async.timeout` / `iter` for parallel gh queries (completion-order). Keep the `Handle` shape or adapt callers. |
| `libs/finder/source/files.lua:160`, `live_grep/init.lua:344`, `live_grep/engine/index.lua:148` | raw `uv.spawn` with pipes, streaming | Stay on libuv (streaming stdout, rg tuning); vim.system `stdout` callback could work but no gain. Keep. |
| `libs/treesitter/install.lua:31,74,275` (`async_cmd` + curl) | callback helper | Candidate for `vim.async.wrap` + `semaphore(n)` to bound parallel parser builds; `vim.net.request` could replace the curl shell-out for downloads (verify binary download support, UNVERIFIED). |
| `libs/packer/init.lua:115` (guarded `if vim.system`), `packer/ui.lua:1530` (`:wait()` sync reachability check) | sync wait on UI path | Could use `wait(timeout)` or `cond` (#42695); `ui.lua:1530` blocks the UI on `git ls-remote` with no timeout: use `:wait(timeout)` regardless of version. |
| `libs/finder/source/gh/api.lua:72`, `gl/api.lua:192`, `git/health.lua:115`, `git/remote.lua:112` | sync `:wait()` | Fine (health/one-shots). `gl/api.lua:192` already has a timeout. |
| `libs/explorer/health.lua:335,380` | `vim.wait` polling | Fine; `SystemObj:wait(t, cond)` could replace on 0.13. |
| `libs/review`, `libs/lsp`, `libs/mason`, `libs/image` | no `coroutine`/`vim.system` hits via grep (review/lsp use their own callbacks/`vim.lsp` async) | No impact found. UNVERIFIED for dynamic uses via `vim.fn.jobstart` (grep found none). |

Breaking changes: none (additive module). `vim.system` behavior change to note: CTRL-C during `:wait()` now errors "interrupted" instead of returning code 124; `wait()` escalates to SIGKILL after 2 s. Callers at `gh/api.lua:72`, `git/health.lua:115`, `git/remote.lua:112`, `gl/api.lua:192`, `packer/ui.lua:1530` index `.code` on the result and would raise instead on CTRL-C: wrap in `pcall` where UI-facing (`packer/ui.lua:1530`).

## Migration / adoption plan
Decision: keep `lua/beast/libs/async.lua` but redefine it as the home of the one thing upstream lacks (budgeted CPU yield). It is not a thin shim: a shim `spawn -> vim.async.run` would lose per-tick budgeting and the `suspend/resume` semantics (a raw `coroutine.yield()` inside a vim.async task would be mis-read as an await and error). Delete the lib only if finder moves to an off-main-thread or chunked design (out of scope).

1. Phase 0 (now, 0.12, no behavior change): add a `Beast.Async` feature probe `M.native = vim.async ~= nil` (use `vim.async` presence, not only `has('nvim-0.13')`, since nightlies differ). Add a spec for scheduler budget behavior in `docs/development/testing.md` style so later rewrites are checked. Verify: `make test`; `scripts/bench-*.lua` finder benches unchanged.
2. Phase 1 (0.12, internal API cleanup): rename Task API to the vim.async vocabulary inside our lib - `abort -> close`, `running -> completed (inverted)`, `on_done -> on_complete`, `suspend/resume` kept. Update the two consumers. Replace match.lua:194 `suspend()` + bare `coroutine.yield()` with a single `Task:park()` helper so no consumer touches `coroutine` directly. Verify: grep shows no `coroutine.` outside `libs/async.lua`; finder E2E (type fast, abort mid-load) via tmux; `bench-ux.sh` finder scenarios no regression.
3. Phase 2 (0.13 only, behind `if vim.async`): provide an alternative backend in `libs/async.lua`: `spawn` = `vim.async.run`, `yielder` = time check + `vim.async.sleep(0)` (or `await(vim.schedule)`), `park/wake` = `await(function(cb) ... end)`, `abort` = `close()` plus `is_closing()` checks in the loops. Keep the legacy backend for 0.12. Verify: A/B bench (`bench-ux.sh all` with finder) on both backends; if the vim.async backend is slower in key-to-paint because yielding costs a loop turn without the 10 ms shared budget, stay on the legacy backend (benchmark decides, DEVELOPMENT.md mandates it).
4. Phase 3 (0.13, opportunistic, new code first): write new I/O flows (git chains in `libs/git/repo.lua`, gh/gl multi-query search, treesitter parser installs with `semaphore`) with `vim.async` behind a tiny `libs/async.lua` helper `M.run_system(cmd, opts)` that uses `await(3, vim.system, ...)` on 0.13 and a callback-to-coroutine adapter on 0.12 (a ~20-line fallback using `coroutine` + `vim.system` callback; do not reimplement structured concurrency). Do not convert existing working callback code just for style (CLAUDE.md surgical-changes rule).
5. Phase 4 (once 0.13 is the minimum): drop the legacy backend and 0.12 adapter; keep only `yielder` (time-budget helper) if still needed. Delete `Task:on_done` (dead). Verify: `lua-language-server --check`, `make test`, full UX bench.
6. Independent quick wins (any version): add a timeout to `libs/packer/ui.lua:1530` `:wait()`; on 0.13 use `proc:close()` instead of `:kill()` in explorer/gh/gl handle cancellation (verify existing `Handle` kill sites with `grep -n "kill(" lua/beast/libs`).

Feature-detection snippet:
```lua
local native = vim.async ~= nil          -- 0.13+
-- fallback for await(3, vim.system, cmd, opts) on 0.12:
local function system_co(cmd, opts)
  local co = assert(coroutine.running())
  vim.system(cmd, opts, function(res) vim.schedule(function() coroutine.resume(co, res) end) end)
  return coroutine.yield()
end
```
(Fallback only valid inside our own legacy tasks; it must not be mixed with vim.async tasks.)

## Risks and open questions
- Pure-CPU loops (matcher scoring) are not cancellable by `close()` between checkpoints; each loop must poll `vim.async.is_closing()` after its yield, else cancel latency regresses vs `abort()` (which removes the coroutine instantly).
- Per-yield cost: legacy scheduler yields by returning to a `uv_check` (cheap, shared budget). vim.async resumes via `vim.schedule` per yield; with `yielder(1)` this may add input latency. Needs `bench-ux.sh` finder A/B before committing to Phase 2.
- `vim.async` is brand new (first release); internals (`_queue`, `_event`) are private and only `semaphore` is public: a wake/park primitive must be built from `await(function(cb) ... end)`. API may still shift before 0.13 final (#42335 and follow-ups open).
- `Task:wait()` / `vim.system():wait()` CTRL-C now throws; audit sync waiters (list above).
- `vim.net.request` awaitable (`await(3, vim.net.request, url, {})`) could replace `curl` in `treesitter/install.lua`, but file-download-to-disk and redirect/TLS behavior are UNVERIFIED; treat as separate evaluation.
- Question for coordinator: is 0.12 support required after 0.13 ships? If not, Phase 2/4 collapse into a single cutover; if yes, the dual backend is permanent maintenance cost for ~2 consumers, which argues for deferring Phase 2 entirely and doing only Phases 1, 3 (new code), and 6.
