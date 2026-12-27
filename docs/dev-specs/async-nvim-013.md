---
name: async-nvim-013
description: Load finder items in the source callback, score on vim.async, delete beast.libs.async
generated: 2026-12-27
---

> PM Spec: [docs/pm-specs/async-nvim-013.md](../pm-specs/async-nvim-013.md)

# Summary

`beast.libs.async` steps coroutines from a `uv_check` handle, which does not keep the loop awake, so finder work stalls. Phase 1 removes the loader coroutine. Phase 2 moves scoring to `vim.async`, deletes the lib and guards the behaviour with a spec.

---

# Context

## Problem

Measured on 0.13.0: 50 slices of 1 ms finish 3 (headless) to 37 (full config, dashboard) times in 3 s. On 100k files, typing to final count takes 304-326 ms; with a trial wake-up fix, 114-127 ms. The lib also double-queues a task (`suspend` then quick `resume`), ignores self-abort and can starve tasks. Details: `nvim-0.13/proposals/async.md`.

### Solution

The source callback scores each item into the top list and groups redraws into one scheduled call. The scorer is one `vim.async` task that sleeps 0 ms after each 1 ms of work. The finder handles a failed scorer. `lua/beast/libs/async.lua` no longer exists.

---

# Research

### Repo Search
- Searched for: `beast.libs.async`, `loader_task`, `matcher_task`, `vim.async`, `finder.pipeline`, `finder.matcher`, `Log.get` in finder, finder and explorer specs.
- Found: the lib is required by `finder/matcher.lua:3`, `finder/pipeline/match.lua:8` and `scripts/bench-finder-matcher.lua:34` (unused there). `finder/search.lua` runs the same pipeline headless for the **explorer's `/` search**, so it is affected too. `vim.async` is already used in `finder/source/forge.lua`, `explorer/ops.lua` and `packer/probe.lua`. Finder modules log with `Log.get("finder")`; the test harness stubs `Log`.
- Reuse opportunity: yes - `Log.get("finder")`, the finder spec helpers, the existing `generation` and `load_id` staleness checks.

### Built-in / Existing Lib Check
- Checked: `vim.async` (`run`, `sleep`, `Task:close`, `detach`, `on_complete`, `traceback`), `vim.schedule`, `vim.uv` idle handle.
- Probed on 0.13.0:
  - `close()` calls `on_complete` with the error `"closed"`, **in a fast context** (no API, no Toast there).
  - A task started inside another task is its child and is closed with it unless `detach()` is called.
  - `run()` executes the first slice immediately. After `sleep(0)` the task resumes on the main loop.
  - An error reaches `on_complete`, and `task:traceback(msg)` gives the stack.
- Decision: **Use** `vim.async`. Build nothing: no replacement helper lib.

---

# Architecture Changes

- Modified: `lua/beast/libs/finder/pipeline/match.lua` - loader without a coroutine; `close()` for the scorer; failure handling.
- Modified: `lua/beast/libs/finder/matcher.lua` - scoring in a `vim.async` task.
- Deleted: `lua/beast/libs/async.lua`
- New: `test/libs/finder/background_work_spec.lua` - no-wake-up, streaming, cancel and failure specs.
- Modified: `scripts/bench-finder-matcher.lua` - wait without 1 ms polling; drop the unused require.
- Modified: `docs/CODEMAP/architecture.md`, `docs/CODEMAP/INDEX.md`, `docs/CODEMAP/libraries.md`
- Modified: `nvim-0.13/TRACKER.md` - new `async` row.

Branch and worktree: `git worktree add ~/.config/BeastVim-async -b fix/finder-background-work`. Move the untracked `docs/pm-specs/async-nvim-013.*` and `docs/dev-specs/async-nvim-013.*` into it.

## Implementation Phases

## Phase 1: Loader in the source callback - PM Change 1 (P4)

1. **Characterize loading** (File: `test/libs/finder/background_work_spec.lua`)
   - Action: specs over a fake async source that delivers in batches: count and list grow while loading with an empty prompt; a pattern typed mid-load ends with matches from every item; `reload` drops items of the older load; a second `cb(nil)` changes nothing. Add one spec where a preloaded or synchronous list of 200k items must finish loading with the child left alone (fails today).
   - Why: the behaviour must not change while the loader is rewritten.
   - Depends on: None
   - Risk: Low

2. **Rewrite the loader** (File: `lua/beast/libs/finder/pipeline/match.lua`)
   - Action:
     - `on_item(item)`: drop if aborted, `load_id` is old or loading already ended; append, set `score = 1`, `positions = nil`, push into `TopK` while the index is within `query.limit`.
     - With an empty pattern, schedule one flush if none is pending: check staleness, set `query.matched` and `query.total`, `host.render()`.
     - `finish()` (on `nil`): same final state as today (`match.lua:201-229`), including `matching = true` plus the `generation` bump when a pattern is typed, then the same scheduled block.
     - Preloaded items: run `on_item` over them, then `finish()`.
     - Remove `loader_task`, `wake()` and their comments. `abort` and `reload` rely on `aborted` and `load_id`.
   - Why: removes the sleep and wake step and the double-queue defect.
   - Depends on: 1
   - Risk: Medium. State now changes inside `start` for synchronous sources (before: next tick). The callback can run in a fast context, so it must stay free of API calls.

Gate: finder specs, `test/libs/explorer/search_spec.lua`, lint.

## Phase 2: Scorer on `vim.async`, delete the lib - PM Change 2 (P1, P2, P3)

1. **Write the failing specs** (File: `test/libs/finder/background_work_spec.lua`)
   - Action:
     - No wake-up: in the child, start scoring 200k items and record when the final answer lands. The spec then sleeps on the runner side, sends nothing to the child, and asserts afterwards that it finished. This is a deliberate exception to "never sleep in the spec": `vim.wait` in the child would hide the bug. Comment it.
     - Cancel: `abort` mid-scoring leaves no later render, no log entry, no Toast.
     - Failure: an item that makes scoring raise gives one `log.error` with a traceback and one Toast; `query.matching` is false; the next pattern scores again.
     - Ownership: scoring started from inside another `vim.async` task survives that task being closed.
   - Why: 1241 passing specs and a passing bench missed the bug.
   - Depends on: Phase 1
   - Risk: Low. Confirm the first spec fails on the old scorer; use generous time limits so CI does not flake.

2. **Move the scorer** (File: `lua/beast/libs/finder/matcher.lua`)
   - Action: `vim.async.run` the body, `:detach()` it and return the task. In the loop, every 100 items, if more than 1 ms passed, `vim.async.sleep(0)`. Progressive partials and the empty-pattern fast path stay.
   - Why: fixes the stall with no scheduler of our own.
   - Depends on: 1
   - Risk: Medium. The first slice now runs inside the keystroke (about 1 ms).

3. **Cancel and failure handling** (File: `lua/beast/libs/finder/pipeline/match.lua`)
   - Action: `close()` replaces `abort()`. After `matcher.run`, `on_complete`: ignore no error and `"closed"`; otherwise take the traceback, then in `vim.schedule` log `scoring failed` with `{ err }` through `Log.get("finder")`, set `query.matching = false` if this is still the current generation, render, and Toast `Search failed, see the log` (title `Finder`).
   - Why: a failed top-level task is silent. It sits here, not in the matcher, because this module owns the query state. This also keeps `Log` out of the bench.
   - Depends on: 2
   - Risk: Low

4. **Delete the lib** (File: `lua/beast/libs/async.lua`)
   - Action: delete; grep that no `beast.libs.async` or `Beast.Async` is left outside historical docs.
   - Depends on: 2, 3
   - Risk: Low

5. **Honest bench** (File: `scripts/bench-finder-matcher.lua`)
   - Action: wait with a long `vim.wait` interval so only the work itself wakes the loop; remove the unused require. Run it once on `main` with the new wait to record the baseline (expected to fail or be far slower).
   - Depends on: 2
   - Risk: Low

6. **Check on screen** (no file)
   - Action: in tmux with `NVIM_APPNAME=BeastVim-async` on 100k files: time `file_04` to final count (5 runs, compare 304-326 ms), time open to full list (compare 112-130 ms), capture frames to see the count rise while scoring, walk PM scenarios 1-4, and try the explorer `/` search.
   - Why: the earlier timing used a different fix, and redraw between slices is unverified.
   - Depends on: 2, 3
   - Risk: Medium. If the screen does not update between slices, stop and report before going on.

7. **Docs and tracker** (Files: `docs/CODEMAP/architecture.md`, `INDEX.md`, `libraries.md`, `nvim-0.13/TRACKER.md`)
   - Action: remove the lib from the codemap and library count, describe the new loader and scorer, add `| async | done | async-nvim-013 (#PR) | ... |` with the rejected options. Delete `nvim-0.13/proposals/async.*` after merge.
   - Depends on: 1-6
   - Risk: Low

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/finder`, `make test TEST_FILE=test/libs/explorer/search_spec.lua`, then `make test-parallel`.
- Bench: `nvim --clean --headless -l scripts/bench-finder-matcher.lua` before and after.
- Lint: `lua-language-server --check . --checklevel=Warning` (command in `DEVELOPMENT.md`).
- Manual: PM spec scenarios 1-5, step 6 of Phase 2.

# Success Criteria

- [x] On 100,000 files, typing to final count takes under 160 ms (today about 320 ms)
- [x] A long filter finishes with no input and nothing else running in the editor
- [x] Typing stays smooth and the screen updates while filtering runs
- [x] Opening a picker is no slower than today
- [x] Apart from speed and the failure notice, pickers and the explorer search behave as before
- [x] All specs, lint and `bench-finder-matcher` pass
- [x] `lua/beast/libs/async.lua` is gone and nothing requires it

---

## Completed

2026-12-27. Phase 1 (loader in the source callback) and Phase 2 (scorer on `vim.async`, lib deleted) are done.

- `d39afe7` test(finder): pin down how the match pipeline takes items from a source
- `81819e4` fix(finder): take items in the source callback so loading cannot stall
- `f803042` fix(finder): score on vim.async so matching cannot stall
- `d183727` fix(finder): log a failed scorer and tell the user
- `d327338` test(finder): make the matcher bench able to see a stall
- `3bb8954` refactor(finder): remove beast.libs.async, which nothing uses now
- `35c2457` perf(finder): redraw at most once per frame while items arrive
- docs: codemap, tracker row and these specs

Differences from the plan:

- Added after the on-screen check: the new loader redrew more often than the old one (37 against 28 times per load), which made opening 123 ms against 111. Redraws during a load are now at most one per 16 ms (122 ms for both).
- The codemap was edited where the change touches it instead of being regenerated.

Verification:

- 1255 finder specs and the explorer search spec pass; `stylua` and `lua-language-server` are clean.
- `bench-finder-matcher`: full scan 18.2 ms, subset 17.5 ms (on `main`, without 1 ms polling: 10003 ms and 5006 ms, FAIL).
- 100k files, BeastVim config: typing `file_04` to final count 318 ms to 133 ms (median); opening 122 ms before and after (21 runs each).
- In tmux: partial results drawn before the final count; Esc mid-filter closes; typing while loading ends with every item; failure shows the Toast and logs a traceback; explorer `/` search works.
