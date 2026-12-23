---
name: finder-async-requests
description: Move the finder's GitHub, GitLab and git requests from { kill } handles and nested callbacks to vim.async tasks, with one shared helper that hops back to the main loop, never answers after a close, and reports unexpected failures
generated: 2026-12-23
---

> PM Spec: [docs/pm-specs/finder-async-requests.md](../pm-specs/finder-async-requests.md)

# Summary

One spec, one worktree and one PR with one phase per PM change. Every request the finder makes to `gh`, `glab` and `git` becomes a `vim.async` task started through one helper in `source/forge.lua`; the request's handle changes from `{ kill }` to `{ close }`, the hand-written `killed` flags, `handle_of`, the `pcall(proc.kill, ...)` lines and the nested callbacks go away, and a failure that nobody expected is logged and handed to the caller as an error instead of disappearing. The test fakes are migrated first so the existing 1219 finder tests guard the rewrite. This is the split-out scope `finder-async-requests` of the 0.13 review (the proposals file is `nvim-0.13/proposals/finder.md`, P7; PR #24, the rest of the review, is merged).

Work in a worktree: `git worktree add ~/.config/BeastVim-finder-async-requests -b feat/finder-async-requests origin/main` (check `git branch -r` first), test it with `NVIM_APPNAME=BeastVim-finder-async-requests nvim`.

---

# Context

## Problem

Today a request is `vim.system(cmd, opts, on_exit)` plus `vim.schedule` inside the callback, returning `{ kill = function() pcall(proc.kill, proc, 15) end }`. The documented rule is "the callback runs on the main loop, also after `kill()`; callers that cancel must ignore it", so each layer keeps its own flag: `killed` in `source/pager.lua:27`, `source/gl.lua:28`, `source/gl/api.lua:316`; `handle_of` in `source/gl/api.lua:154`; the `generation` counter in `source/live.lua:29`. Multi-step flows are nested callbacks: `gl.search` (`@me`, then the list, then `user_exists`, in `source/gl/api.lua:316-361` and `source/gl.lua:12-60`), the pager (`source/pager.lua:23-57`), the GitHub rate limit hint (`source/gh/api.lua:194-245`), the GitLab preview (two requests joined with a `done` flag, `source/gl/api.lua:601-640`). Callers that stop a request: `session.lua:210, 298` (`pending_handle`), `source/live.lua:37`, `source/gh/preview.lua:277, 307`, `source/gh/commit_preview.lua:162, 173`. A failure inside a callback is raised inside `vim.schedule`, and nothing is logged.

### Solution

A request is a task. `forge.start(name, fn, cb, fail)` runs `fn` (straight-line code using `forge.exec`) in a `vim.async` task, hands the result to `cb` on the main loop and returns a handle with `close()`. Closing stops the running program and every child request; a closed request never calls `cb`. `forge.start` also turns an error raised inside `fn` into a result built by `fail`, and logs it.

---

# Research

### Repo Search
- Searched for: every `vim.system`, `kill`, `handle`, `pending_handle`, `st.proc`, `state.proc`, `killed`, `generation` and `forge.api(` use under `lua/beast/libs/finder/`; the callers of each api function; the test fakes of `vim.system` and every `kill` mention under `test/libs/finder/`.
- Found:
  - Providers (return a handle): `source/gh/api.lua` `search`, `files`, `commits`, `commit`, `detail` (plus the local `add_reset_hint` and `pages`); `source/gl/api.lua` `request` (local), `me`, `search`, `user_exists`, `files`, `commits`, `commit`, `detail` (plus `pages`, `handle_of`); `source/pager.lua` `collect`; `source/git/log.lua` `git` (local), `commits`, `show`, `diff`, `branches`, `base`.
  - Consumers that keep a handle and stop it: `session.lua:33, 210, 298` (`pending_handle`, set in `chain.lua:239`), `source/live.lua:30-40` (`stop()`), `source/gh/preview.lua:276-278, 306-308, 328`, `source/gh/commit_preview.lua:162-164, 173-175, 181`, `source/gl.lua:28-60` (composite). The sources `gh_pr_files`, `gh_commits`, `gh_commit_files`, `git_commits`, `git_commit_files` call the api and ignore the returned handle (the match pipeline guards their answers), so they need no change.
  - Callbacks can run synchronously: `gl.me` on a cache hit (`source/gl/api.lua:276-279`), `commit_preview.detail` on a cache hit (returns nil), `git.log.base` with nothing to compare. Keep this.
  - Tests: scripted `vim.system` in `test/libs/finder/helpers/child/gh.lua:112-158` (`hold`, `release`, `interrupt`, `killed`, objects with `wait` and `kill`), spec wrappers in `helpers/gh.lua` and `helpers/gl.lua`; the 38 mentions of `kill` are in `gh_api_spec.lua:285-291, 433-439`, `gl_api_spec.lua:359-367`, `gh_source_spec.lua:19-30, 320-358`, `gh_preview_spec.lua:381-389, 483-489, 555-637`, `log_spec.lua:82`, and the helpers. Specs run the code in a child nvim, record toasts in `_G.Toast`, and `Log` is a no-op stub.
- Reuse opportunity: Yes. Reuse `Log.get("finder")`, the toast and error-row shapes already in the sources, `forge.lua` as the home of the helper, and the scripted `vim.system` fakes.

### Built-in / Existing Lib Check
- Checked (`:help lua-async`, `vim.async.run/await/pawait/checkpoint/is_closing`, `Task:close()`, `SystemObj:close()`, `vim.async.wrap`) and probed on 0.13.0 in a child nvim and in a real terminal (tmux):
  - `await(3, vim.system, cmd, opts)` returns the `SystemCompleted`; closing the task stops the process (about 1 ms) and the code after the await never runs.
  - After `await(vim.system)` the task resumes in a **fast event**: API calls fail (`nvim_get_current_buf` raised). `await(1, vim.schedule)` returns to the main loop and API calls work. `async.sleep` already resumes on the main loop.
  - An error raised inside a detached task is **silent**: nothing is printed or stored (checked in headless and in `:messages` of a real terminal). The helper must catch it.
  - Closing is cooperative: a plain `pcall` around code that awaits catches the close request as an error; `vim.async.is_closing()` is true afterwards, so the helper checks it before reporting or answering.
  - Closing a task from inside its own running code ends that code at the `close()` call (the lines after it did not run). `session:cancel_pending()` runs inside the chain callback and closes `pending_handle`, so the handle must be inert once the request has finished (see Phase 1).
  - A nonexistent program raises `ENOENT` out of `vim.system` inside the task (caught by the helper, reported as an error).
  - Closing a parent task closes its child tasks and their processes (two `sleep 3` children, parent closed in 1 ms, neither tail ran).
  - `vim.async` is documented as part of 0.13 (`news.txt`, "lua-async"); it is the built-in the user asked for.
- Decision: **Use** `vim.async` (run, await, checkpoint, is_closing, schedule hop), **Reuse** `forge.lua`, `Log`, the existing error shapes and the scripted fakes, **Build** only the two small helpers (`forge.exec`, `forge.start`) that no module provides.

---

# Architecture Changes

- `lua/beast/libs/finder/source/forge.lua`: add `exec(cmd, opts)` and `start(name, fn, cb, fail)` (Phase 1); `wait_auth` stays.
- `lua/beast/libs/finder/source/gh/api.lua`: `search`, `commit`, `detail` on tasks (Phase 3); `files`, `commits` through the pager (Phase 4); `Beast.Finder.Gh.Handle` becomes `{ close }`.
- `lua/beast/libs/finder/source/pager.lua`: a loop inside one request (Phase 4).
- `lua/beast/libs/finder/source/gl/api.lua`, `source/gl.lua`: `request` as a function that returns the response, `me`, `search`, `user_exists`, `pages`, `detail`, `commit` on tasks, `handle_of` removed (Phases 4 and 5).
- `lua/beast/libs/finder/source/git/log.lua`: `git` on tasks (Phase 6).
- `lua/beast/libs/finder/session.lua`, `chain.lua`, `source/live.lua`, `source/gh/preview.lua`, `source/gh/commit_preview.lua`: `handle.kill()` becomes `handle:close()` (Phase 2).
- `test/libs/finder/helpers/child/gh.lua`, `helpers/gh.lua`, `helpers/gl.lua` and the specs that mention `kill`: fakes answer `await`, objects have `close` (Phases 1 and 2); new `forge_request_spec.lua` (Phase 1) and failure specs (Phase 7).
- `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md`: docs (Phase 8).

## Implementation Phases

Each phase is its own commit series, and this block runs after each one:

```sh
make test-parallel TEST_FILE=test/libs/finder      # about a minute
nvim --clean --headless -l scripts/bench-finder-matcher.lua   # PASS: full scan < 80 ms, subset < 50 ms
stylua --check lua test
```

## Phase 1: One helper, and fakes that a task can close - PM Change 1
Goal: add the shared way to run and cancel a request without changing any caller.

1. **`forge.exec(cmd, opts)`** (File: `source/forge.lua`)
   - Action: inside a task, `local res = async.await(3, vim.system, cmd, vim.tbl_extend("keep", opts or {}, { text = true }))`, then `async.await(1, vim.schedule)` and return `res`. Comment why the hop exists (after `await(vim.system)` a task resumes in a fast event where API calls fail). Read `vim.system` at call time, so the test fakes that replace it keep working.
   - Why: every request needs the same two lines; the hop is easy to forget.
   - Depends on: None
   - Risk: Low
2. **`forge.start(name, fn, cb, fail)`** (File: `source/forge.lua`)
   - Action: returns a handle `{ close = function(_, on_close) ... end }`. Inside `async.run`: `local ok, result = pcall(fn)`; `if async.is_closing() then return end` (a closed request neither answers nor reports); `if not ok then log.error("request failed", { src = name, err = result }); result = fail(message) end` with `message = "Something went wrong asking <name>. Details are in :Beast log finder"` and a default `fail = function(m) return { error = { kind = "other", message = m } } end`; set `finished = true`; call `cb(result)` through `pcall`, and when it raises, `vim.schedule(function() error(err, 0) end)` so a bug in a callback is as visible as before. The handle's `close` is a no-op once `finished`, otherwise `task:close(on_close)`.
   - Why: errors in a detached task are silent; a handle that is inert after the answer makes `session:cancel_pending()` (called inside the chain callback, closing its own request) safe.
   - Depends on: Step 1
   - Risk: Medium (the cancellation rules above were probed, not read: cover each with a test)
3. **Fakes** (Files: `test/libs/finder/helpers/child/gh.lua`, `helpers/gh.lua`)
   - Action: the objects returned by the scripted `vim.system` also get `close` (counts like `kill` today, so `killed()` keeps its meaning); keep `kill` until Phase 2. `wait` and the `interrupt` list stay.
   - Depends on: None
   - Risk: Low
4. **Spec** (File: `test/libs/finder/forge_request_spec.lua`, new)
   - Action: with the scripted fake: the result of `fn` reaches `cb` on the main loop (`vim.in_fast_event()` false, an API call works); `close()` while the process is held stops it (`killed() == 1`) and `cb` never runs; `close()` after `release()` does nothing; `close()` from inside `cb` does not cut `cb` short; an error in `fn` calls `cb` with the `fail` result and a recording `Log` gets `request failed`; an error in `cb` is raised on the main loop.
   - Depends on: Steps 1-3
   - Risk: Low

## Phase 2: The contract is close, not kill - PM Change 6 (callers)
Goal: rename the handle contract everywhere, still on the old implementations, so later phases only swap internals. Behavior unchanged.

1. **Providers return `close`** (Files: `source/gh/api.lua`, `source/gl/api.lua`, `source/pager.lua`, `source/git/log.lua`)
   - Action: every `{ kill = function() ... end }` becomes `{ close = function() ... end }` (same body); `Beast.Finder.Gh.Handle` becomes `---@field close fun(self?, on_close?)` (a `vim.async.Closable`); `handle_of` returns `close`.
   - Depends on: Phase 1
   - Risk: Low
2. **Callers call `close`** (Files: `session.lua:210, 298`, `source/live.lua:37`, `source/gh/preview.lua:277, 307`, `source/gh/commit_preview.lua:163, 174`, `source/gl.lua:55-58`)
   - Action: `x.kill()` becomes `x:close()`; the one composite in `source/gl.lua` keeps its own `killed` flag until Phase 5.
   - Depends on: Step 1
   - Risk: Low
3. **Tests** (Files: `gh_source_spec.lua:19-30`, `gh_preview_spec.lua:381-389`, `log_spec.lua:82`, `gh_api_spec.lua:285-291, 433-439`, `gl_api_spec.lua:359-367`, helpers)
   - Action: the fake sources return `{ close = ... }`; `handle.kill()` becomes `handle:close()`; drop `kill` from the scripted process objects. Names such as `kills the previous process` stay as titles.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 3: GitHub single requests - PM Change 2
Goal: `search` (with the rate limit hint), `commit` and `detail` of `source/gh/api.lua` as tasks.

1. **`search`** (File: `source/gh/api.lua:215-245`)
   - Action: `return forge.start("GitHub", function() local res = forge.exec({ "gh", "api", ... }); local result = M.parse(res, host); if rate limit then add_reset_hint(...) end; return result end, cb)`. `add_reset_hint` becomes a function that calls `forge.exec` and returns the message suffix (no callback), so cancelling the search cancels the hint.
   - Why: removes `vim.schedule_wrap`, the nested `done`, `pcall(proc.kill)`.
   - Depends on: Phase 2
   - Risk: Medium (rate limit path: cover with the existing rate limit spec)
2. **`commit`, `detail`** (File: `source/gh/api.lua:384-520`)
   - Action: same pattern; `detail` passes `fail = function(m) return { error = m } end` (its error is a string).
   - Depends on: Step 1
   - Risk: Low
3. **Tests** (File: `test/libs/finder/gh_api_spec.lua`)
   - Action: existing specs keep passing; "lets the handle kill reach the process" now asserts `close` stops the process with a held answer; add a case: the rate limit hint request is closed with the search.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 4: Page by page lists - PM Change 3
Goal: the pager as a loop in one request, for GitHub and GitLab.

1. **`pager.collect(run, normalize, cb)`** (File: `source/pager.lua`)
   - Action: `run(page)` is now a function called inside a task that returns `{ list }` or `{ error }` (no `done`, no process). `collect` returns `forge.start(name, function() local out = {} for page = 1, M.PAGES + 1 do ... end end, cb)` with the same rules (keep `PAGES` pages, the extra page only tells `truncated`, stop when a page has fewer than `PER_PAGE`). `killed` and `proc` go away.
   - Depends on: Phase 3
   - Risk: Medium (preserve the exact page and `truncated` rules: the existing pager specs under `gh_files_api_spec.lua` and `gl_api_spec.lua` are the guard)
2. **Callers of the pager** (Files: `source/gh/api.lua:283-330` `pages`, `source/gl/api.lua:461-472` `pages`)
   - Action: `run` becomes `function(page) local res = forge.exec(...); ... return { list = list } end`. `pages` passes the provider name.
   - Depends on: Step 1
   - Risk: Low
3. **Tests** (Files: `gh_files_api_spec.lua`, `gh_commits_api_spec.lua`, `gl_api_spec.lua`)
   - Action: add: closing between page 1 and page 2 starts no second request; no change to the normal page cases.
   - Depends on: Steps 1-2
   - Risk: Low

## Phase 5: GitLab requests - PM Change 4
Goal: `request`, `me`, `search`, `user_exists`, `detail`, `commit` and the composite in `source/gl.lua`.

1. **`request(host, path, fields)`** (File: `source/gl/api.lua:137-150`)
   - Action: a function that runs inside a task and returns `parse_response(forge.exec(cmd, { timeout = TIMEOUT_MS }), host)`; `handle_of` is deleted.
   - Depends on: Phase 4
   - Risk: Low
2. **`me`, `user_exists`, `search`, `detail`, `commit`** (File: `source/gl/api.lua:262-361, 601-640`)
   - Action: `me` keeps its cache and answers synchronously on a hit (so it stays callback style for the cache hit and is awaited by `search` through a small local `get_me(host)` that returns `name, err`). `search` reads in order: `@me` if needed, then the list. `detail` starts the item and notes requests as two child tasks (`async.run` inside the request) and awaits both, so closing the parent closes both. `user_exists` and `files/commits/commit` go through `forge.start("GitLab", ...)`.
   - Depends on: Step 1
   - Risk: Medium (the `@me` cache and the "both requests at once" must not become sequential or lose the `got.item.error or got.notes.error` rule)
3. **The composite** (File: `source/gl.lua:12-62`)
   - Action: the "empty answer for a named user, then check the user" flow becomes one `forge.start("GitLab", function() ... end, done)`: `api.search` is awaited (the api function returns a task: `async.await(task)`), then `user_exists`. The `killed`/`current` bookkeeping is deleted. `{ close = function() end }` for a query with a mistake stays (the answer is immediate).
   - Depends on: Step 2
   - Risk: Medium
4. **Tests** (Files: `gl_api_spec.lua`, `gl_source_spec.lua`, `gl_chains_spec.lua`, `gl_selfhosted_spec.lua`)
   - Action: existing specs must pass unchanged in meaning; `gl_api_spec.lua:359` "search: kill" asserts `close` stops the `@me` request and the list; add: closing during the user check starts nothing.
   - Depends on: Steps 1-3
   - Risk: Low

## Phase 6: Local git requests - PM Change 5
Goal: `source/git/log.lua`.

1. **`git(cwd, args, cb)`** (File: `source/git/log.lua:23-39`)
   - Action: `return forge.start("git", function() return forge.exec(vim.list_extend({ "git", "-C", cwd }, args)) end, cb)` and each public function post-processes the result as today (`cb(res)` stays the shape: `res` is the `SystemCompleted`, so the error `fail` default does not fit: pass `fail` that returns `{ code = -1, stderr = message }` and let `failure(res)` build the error as it does for any non-zero code).
   - Depends on: Phase 5
   - Risk: Low
2. **Tests** (Files: `git_commits_spec.lua`, `git_branches_spec.lua`, `chain_*_spec.lua` that use git)
   - Action: existing specs pass; add one: a closed `git log` never calls back.
   - Depends on: Step 1
   - Risk: Low

## Phase 7: Cancelling and unexpected failures end to end - PM Change 6
Goal: prove the visible behavior of the PM spec, and fix what the tests find.

1. **Tests** (Files: `test/libs/finder/async_requests_spec.lua`, new, using the scripted fakes)
   - Action: scenarios 1 to 4 of the PM spec: typing over a running search shows only the last answer and the first process is closed; closing the picker while loading leaves no process and no toast; an unexpected failure (a scripted `vim.system` that raises, and a `normalize` that raises) shows the plain message as a message row in the live picker, in the preview pane and as a toast for a chain, and the next search works; going back in a chain while the request waits never opens the level and closes the request.
   - Why: these are the user-visible rules; Phases 3 to 6 only prove each provider.
   - Depends on: Phases 1-6
   - Risk: Medium (may reveal a caller that depends on the old synchronous order)
2. **Fix** (Files: whichever caller a test shows)
   - Action: minimal, per finding, noted in the PR.
   - Depends on: Step 1
   - Risk: Medium

## Phase 8: Docs (last)
1. **Codemap** (File: `docs/CODEMAP/libraries.md`, finder section)
   - Action: `forge.lua` entry gets `exec`, `start`; the api entries say "returns a closable handle (a task)"; the "kill" wording goes.
   - Depends on: Phases 1-7
   - Risk: Low
2. **Tracker** (File: `nvim-0.13/TRACKER.md`)
   - Action: set the finder row to `done`, Scopes `finder-nvim-013 (#24)`, `finder-async-requests (#PR)`; keep the Notes of dropped and deferred proposals, remove "P7 is the split-out scope".
   - Depends on: Phase 7
   - Risk: Low
3. **After merge** (not part of the PR): delete `nvim-0.13/proposals/finder.md` (and its html and `.review/`); the lib is `done`.

---

# Testing Strategy

- Headless tests: the block above after every phase, then the whole `make test-parallel` once at the end. New: `forge_request_spec.lua` (Phase 1), `async_requests_spec.lua` (Phase 7). Changed: the specs that mention `kill` (Phase 2) and the provider specs (Phases 3 to 6). Repeat the full finder run three times at the end.
- Bench: `nvim --clean --headless -l scripts/bench-finder-matcher.lua` at the end (the matcher is untouched; this guards the matcher and sources). A micro-check of the per-request overhead is not needed: requests are tens of milliseconds and one task adds microseconds.
- Lint and types: `stylua --check lua test` and the lua-language-server check from `DEVELOPMENT.md` (the `Closable` annotation must satisfy the checker).
- Manual, per the PM spec (tmux, `NVIM_APPNAME=BeastVim-finder-async-requests`, a fake `gh` that sleeps and one that fails): scenario 1 (type over a running search, check with `pgrep gh` that the first is gone), 2 (Esc while loading), 3 (a `gh` that prints garbage: the plain message, then `:Beast log finder level=E`), 4 (go back in a chain while it waits). Look at the picker and toast pixel by pixel as the standing instructions ask.

# Success Criteria

From the PM spec:
- [x] Behavior unchanged for the GitHub, GitLab and git pickers, their previews and their chains.
- [x] Typing over a running search shows only the answer of the last search.
- [x] Closing a picker or going back while a request runs leaves no answer arriving later.
- [x] A cancelled request leaves no `gh`, `glab` or `git` process running.
- [x] An unexpected failure shows a plain message in the picker, preview or toast, and `:Beast log finder level=E` has an entry with the whole error.
- [x] The finder tests pass, including the chain and preview specs, on repeated full runs.
- [x] No bench regression: matcher full scan under 80 ms and subset under 50 ms.

Technical gates:
- [x] No `kill`, `killed`, `handle_of` or `pcall(proc.kill, ...)` left in `lua/beast/libs/finder/` (grep), and no `vim.system(...)` with an `on_exit` callback outside the tests (grep).
- [x] `stylua --check lua test` and the type check are clean.
- [x] No em dash in any file touched.
- [x] The tracker row is `done` in the same PR.

---

## Completed

2026-12-23. All phases done. Differences from the spec above:

- Phases 4 and 5 shipped as one step: the pager and every GitLab function share `request`, so none of them could change alone without breaking the others (the first of those commits was checked to pass the whole finder suite by itself).
- `source/git/branch_preview.lua` also moved to a task (its composite `fetch` with a `stopped` flag); it was missed in the research of Phase 6. The `@me` lookup became a local in-task function and the public `gl/api.lua` `M.me` (unused anywhere) was removed.
- `forge.start` got three things the probes in the research pointed to: the answer is delayed one loop turn when the request finished without ever waiting (so a callback cannot run before the caller holds the handle), the logged error carries the traceback (`xpcall`), and the default failure is a message row plus a hint row (the one-line sentence was clipped by the list width in a real terminal).
- `source/colorscheme_swatches.lua` keeps its callback `vim.system`: it is not a GitHub, GitLab or git request.
- Early commits used `stylua` from inside a sub-directory, which re-wrapped lines in files the rework did not need to change; a review found it and the style commit restores them (the final diff has no whitespace-only hunks).
- The test fake of `vim.system` now implements `is_closing()` and `close(self, on_close)`, because `vim.async` closes an awaited handle once its callback fired and waits for `on_close`.

Commits:

- `a5b442f` docs(finder): add the PM and dev spec of the vim.async request rework
- `d811065` feat(finder): add forge.exec and forge.start to run a request as a vim.async task
- `e11ca8d` test(finder): cover the request helper and let the scripted process be closed by a task
- `a3de5c3` refactor(finder): a request handle is closed with close() instead of kill()
- `f4c5b6b` test(finder): the fake requests answer to close()
- `6313368` refactor(finder): run the GitHub search, commit and detail requests as tasks
- `5801490` test(finder): closing a GitHub request stops its process and its reset hint
- `7da61e4` refactor(finder): read the pages of a list in one request and run the GitLab requests as tasks
- `88d1cfb` refactor(finder): the GitLab search and its user check read in order inside one request
- `6a1011f` test(finder): closing a request between pages or during the @me lookup starts nothing more
- `a57c8a9` refactor(finder): run the local git requests and the branch preview as tasks
- `315d1d0` test(finder): a closed git request stops git and never answers
- `5c4418e` test(finder): let the scripted gh raise like a program that cannot start
- `c5d365f` test(finder): cancelling and unexpected failures of requests, end to end
- `68e8aa8` refactor(finder): type the request tasks for the checker and fix a stale comment
- `b6d76f4` docs(finder): update the codemap and the tracker for the vim.async request rework
- `8bdab55` style(finder): restore the line layout that the request rework had no reason to change
- `bbbb5a7` fix(finder): answer after the handle is returned, log the traceback, and split the failure message from its hint

Verification on the last code commit: `make test-parallel` (all of `test/`) 2318 tests in 113 spec files pass; the finder directory 1241 tests in 55 files; `scripts/bench-finder-matcher.lua` PASS (full scan 18.0 ms against 80, subset 16.9 ms against 50); `stylua --check lua test` and the lua-language-server check are clean. Manual, in tmux with `NVIM_APPNAME=BeastVim-finder-async-requests` and a fake `gh` that sleeps 6 s: typing over a running search leaves one `gh` process (two searches started) and the list shows the last answer once; closing the picker while it loads takes the process count from 1 to 0 and nothing shows up later; removing `gh` after the login check makes the next search show "GitHub could not run this search:", "Something went wrong asking GitHub.", "Details are in :Beast log finder", typing again recovers, and `:Beast log finder level=E` has the entry with its traceback. Two review passes (`code-reviewer`) found no blocking issues.
