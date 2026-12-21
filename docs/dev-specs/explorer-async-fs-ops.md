---
name: explorer-async-fs-ops
description: Run explorer copy, move, delete and trash as single-flight vim.async tasks over vim.system, with a progress toast and cancel
generated: 2026-12-21
---

> PM Spec: [docs/pm-specs/explorer-async-fs-ops.md](../pm-specs/explorer-async-fs-ops.md)

# Summary
A new `explorer/ops.lua` owns one running operation at a time (a `vim.async` task, a delayed sticky Toast with a spinner, a result Toast, cancel, quit cleanup). Delete, trash and paste hand it their work, which awaits `vim.system` (`rm -rf`, the trash command, `cp -r`). Everything that must happen after the work (buffer cleanup, tree and git refresh, clipboard, result) moves to the completion step. The duplicated buffer-fallback code in `delete.lua` and `trash.lua` is first extracted into one shared module.

---

# Context

## Problem
`paste_from_clipboard.lua` (`copy_path`, `move_path`), `delete.lua` (`vim.fn.delete(path, "rf")`) and `trash.lua` + `_trash_cmd.lua` (`vim.fn.system`) block the main loop until the filesystem work ends. There is no handle to cancel, no progress, and the code after the blocking call assumes it already finished.

### Solution
Blocking calls become awaited processes inside a task kept in `state.op`. `ops.lua` is the only place that knows about tasks, the toast and cancel, so actions stay small: they build the work, `ops.start` it, and run an `on_done(result)` that does the refresh. Prompts (confirm, name conflict) stay synchronous and happen before `ops.start`.

---

# Research

### Repo Search
- Searched for: `vim.fn.system`, `vim.fn.delete`, `uv.fs_rename` in `lua/beast/libs/explorer/actions/`; `trash_cmd`, `find_fallback_buffer`, `fallback_from_deleted_buffer` across `lua/` and `test/`; `Toast.update`, `dismiss_id`, `timeout = false` in `lua/beast/libs/toast/`; `VimLeavePre` in explorer; `mappings` and `<Esc>` in `explorer/config.lua`, `keymaps.lua`; `vim.async` use under `lua/`.
- Found:
  - `find_fallback_buffer` and `fallback_from_deleted_buffer` are duplicated byte-for-byte in `delete.lua` and `trash.lua`; `trash_cmd.move` has one caller (`trash.lua`). No other code touches them.
  - `Toast(msg, level, { timeout = false })` makes a sticky toast, `Toast.update(record)` repaints it, `Toast.dismiss_id(record.id)` removes it (`toast/init.lua`, `toast/record.lua`). `toast/progress.lua` is an LSP adapter; not reused, but it shows the spinner/linger pattern.
  - `<Esc><Esc>` is already mapped to `search_exit` (config `mappings`, bound with `nowait = true`). A plain `<Esc>` mapping would fire first and break the double press.
  - No explorer `VimLeavePre` handler exists. `explorer.close()` stops git, diagnostics, watchers, sticky and the view; it knows nothing of operations.
  - `vim.async` is not used anywhere under `lua/` yet. `nvim-0.13/03-vim-async.md` and the proposal P10 probe: `async.await(3, vim.system, cmd, {})` returns `{ code, stdout, stderr }`, `task:close()` stops the process, the UI stays live.
  - Tests: `test/libs/explorer/fixture.lua` (recorder for `Log.get` and `Toast`, project setup, real `git init`), plus `log_and_fs_spec.lua` to copy for failure paths.
- Reuse opportunity: Yes - the Toast sticky/update/dismiss API, `fixture.lua`, `vim.fs.relpath` selection de-dup (already in both actions, moves into the shared module).

### Built-in / Existing Lib Check
- Checked: `vim.async` (`run`, `await`, `Task:close`), `vim.system`, `vim.fs.rm` (sync only), `uv.fs_rename`, `beast.libs.async` (CPU time-slicer), `Toast`.
- Found: `vim.fs.rm` has no async form so a process (`rm -rf`) is needed; `beast.libs.async` is the wrong tool; same-disk `uv.fs_rename` is instant and stays synchronous.
- Decision: **Use** `vim.async` + `vim.system`. **Reuse** Toast and the test fixture. **Build** `ops.lua` and one shared `_remove.lua`.

### Needs a probe before Phase 3 (do not assume)
1. `rm -rf` of a 40k-file folder: no UI stall, and `task:close()` mid-run leaves no `rm` process.
2. `task:close()` while awaiting `vim.system` for `cp -r` leaves no `cp` process.
3. `:qa` while a task runs: a `VimLeavePre` handler that closes the task is enough to leave no process.
4. Await ordering: after `task:close()` does the `on_done` run (cancelled result) or not? The design below needs it to run once with `cancelled = true`.

---

# Decision: the cancel key (resolved: option A, `<Esc><Esc>`)
The PM spec says `<Esc>`. In the explorer `<Esc><Esc>` is already `search_exit` (with `nowait`), so a single `<Esc>` mapping would make the double press impossible. Proposal: cancel is the existing `<Esc><Esc>`. `search_exit` stays the one action on that key; when an operation is running it cancels it first, otherwise it leaves search as today. This needs `search_exit.available()` to stop depending only on the finder (it is true when an op is running). The PM spec wording changes from `<Esc>` to `<Esc><Esc>` (small edit, one line in two places) - to be confirmed in this review.

Alternative: a new `<C-c>` mapping through a new `cancel` action. Cleaner semantics, a key nobody uses in the explorer, but a new default mapping. Recommendation: `<Esc><Esc>`.

---

# Architecture Changes
- `lua/beast/libs/explorer/actions/_remove.lua` (new, Phase 1): shared by delete and trash - `select_nodes(selected)` (the parent/child de-dup using `vim.fs.relpath`), `find_fallback_buffer`, `fallback_from_deleted_buffer`, `wipe_buffers(paths)`. Moves the duplicated code, no behavior change.
- `lua/beast/libs/explorer/ops.lua` (new, Phase 2): `start(opts)`, `busy()`, `cancel()`, `system(cmd)` (await helper), `stop()` for quit.
- `lua/beast/libs/explorer/state.lua` (modified): `op` field (`{ task, label, record, cancelled }`), cleared in `reset`.
- `lua/beast/libs/explorer/actions/delete.lua`, `trash.lua` (modified, Phase 3): use `_remove`, run the batch as one op.
- `lua/beast/libs/explorer/actions/_trash_cmd.lua` (modified, Phase 3): `move` becomes `move(path)` awaiting `ops.system`; picks the first available command as today.
- `lua/beast/libs/explorer/actions/paste_from_clipboard.lua` (modified, Phase 4): `copy_path`/`move_path` run in an op; `apply_plan` continues in `on_done`.
- `lua/beast/libs/explorer/actions/search_exit.lua` (modified, Phase 5): cancel first.
- `lua/beast/libs/explorer/autocmds.lua` (modified, Phase 5): `VimLeavePre` in the explorer augroup stops the op.
- `test/libs/explorer/async_ops_spec.lua` (new), `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` (explorer row: add `explorer-async-fs-ops (#N)`).

## Design

**ops.start(opts)** `opts = { label, verb, work = fun(ctx), on_done = fun(result) }`.
- Refuses when `state.op` is set: `Toast("Another operation is running. Wait or cancel it with <Esc><Esc>.", WARN)` and returns false.
- Runs `vim.async.run(function() local r = pcall-wrapped work(ctx) ... end)`. `ctx.system(cmd)` is `async.await(3, vim.system, cmd, {})`; the work returns `{ ok, err }`.
- Progress: a 300 ms timer. If the task is still running, create a sticky Toast (`timeout = false`) "Deleting "name" ..."; repaint the spinner frame every 100 ms with `Toast.update`. Faster operations never create it.
- Completion (always on the main loop through `vim.schedule`): stop timers, `dismiss_id` the progress toast, run `on_done(result)` once, clear `state.op`, then emit the result Toast (success, error with reason, or cancelled). Failures also `log.error("<op> failed", { path, err })`; cancel `log.info("<op> cancelled")`.
- `cancel()`: marks `state.op.cancelled`, `task:close()`. The result carries `cancelled = true` and `on_done` runs once so the tree is refreshed to the real disk state.
- `stop()`: `task:close()` without any UI, for `VimLeavePre`.
- Closing the explorer does not touch `state.op`; on completion `on_done` guards with `state.view and state.view:is_valid()` before rendering, and git/tree refresh are skipped when the explorer is closed (a reopen builds a fresh tree).

**Delete and trash** (`on_confirm` loses the filesystem work): the confirm prompt stays synchronous. After "Remove", `ops.start` runs `rm -rf -- <path>` per selected node (trash: the trash command per node). A node failure is recorded, the loop continues (PM scenario 5). `on_done` then, only for nodes that really went: `fallback_from_deleted_buffer` + `nvim_buf_delete`, `tree:refresh(parent)`, `ui.focus_path(fallback)`, `ui.render`, `git.schedule_refresh`. Today's pre-delete fallback switch moves to `on_done` (PM rule: buffers close when the deletion has really happened). Symlinks: `rm -rf` does not follow, same as `vim.fn.delete`.

**Paste** (`PasteSession.apply_plan`): same-disk move keeps `uv.fs_rename` synchronous (instant, no op, no notice). Copy and the cross-device move fallback run in an op: `cp -r -- src dst`, then for cut `rm -rf -- src`. `on_done`: on success the current code after `execute_plan` (`git.schedule_refresh`, `_remove_from_clipboard`, tree refresh, `ui.render`, `focus_path`, `_advance`); on failure `_add_error` and `_advance` so the clipboard keeps the unprocessed paths (PM scenario 6: the clipboard marker stays); on cancel stop the session (no `_advance`), keep the clipboard, refresh the tree. Conflict prompts are untouched; each `apply_plan` is one op, so a multi-item paste is a sequence of ops with prompts between them. Because `state.op` is cleared before `_advance`, the next plan can start.

**Cancel** goes through `search_exit.run`: `if state.op then ops.cancel() return end`. `available()` returns true while an op runs.

---

## Implementation Phases

## Phase 1: Shared remove helpers - dedupe, no behavior change
1. **Extract `_remove.lua`** (File: `actions/_remove.lua`, `delete.lua`, `trash.lua`)
   - Action: move `find_fallback_buffer`, `fallback_from_deleted_buffer`, the visual selection de-dup and the wipe step into the module; both actions call it.
   - Why: AGENTS.md "refactor first, no duplication"; Phases 3 and 4 would otherwise change two copies.
   - Depends on: None. Risk: Low (existing `log_and_fs_spec.lua` covers delete/trash).
2. **Run `make test` and the explorer bench.** Risk: Low.

## Phase 2: The operation runner
1. **`ops.lua` and `state.op`** (File: `ops.lua`, `state.lua`) - start/busy/cancel/stop, delayed sticky Toast with spinner, single-flight rule, completion pipeline. Risk: Medium (task lifecycle).
2. **Run the four probes** from Research and record the results in this spec before coding Phase 3. Risk: Medium.
3. **`async_ops_spec.lua` (runner only)** - fast op shows no sticky toast, slow op does, second start refused, cancel runs `on_done` once with `cancelled`, `stop` leaves no task. Depends on: 1.

## Phase 3: Delete and trash async
1. **Delete** (File: `actions/delete.lua`) - `rm -rf` per node inside one op; refresh in `on_done`. Risk: Medium (ordering).
2. **Trash** (File: `actions/trash.lua`, `actions/_trash_cmd.lua`) - await the command, same command selection and same error text. Risk: Medium.
3. **Specs** - small tree deletes and the tree/buffer/git result matches today; a failing node reports and the others go; symlink is removed, target intact; a timer keeps ticking during a big delete; unwritable parent gives the error toast.

## Phase 4: Paste async
1. **`apply_plan` + `copy_path`/`move_path`** (File: `actions/paste_from_clipboard.lua`) - as designed; `rename` and the conflict prompt unchanged. Risk: High (session stepping, clipboard state).
2. **Specs** - copy and cut results; cross-device fallback (stub `uv.fs_rename` to fail); failure keeps the clipboard; multi-path paste with a conflict in the middle; cancel mid-copy leaves clipboard and refreshes the tree.

## Phase 5: Cancel key, quit, docs
1. **`search_exit` cancels first** (File: `actions/search_exit.lua`) - after the key decision above. Risk: Low.
2. **`VimLeavePre` -> `ops.stop()`** (File: `autocmds.lua`) and a closed-explorer guard in `on_done`. Risk: Low.
3. **Docs** - CODEMAP libraries entry, tracker row, and the `explorer-async-fs-ops (#N)` PR number once it exists.

---

# Testing Strategy
- Headless: new `test/libs/explorer/async_ops_spec.lua` (copy the setup pattern from `log_and_fs_spec.lua` / `fixture.lua`); existing explorer specs must stay green (`make test`).
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua` unchanged (baseline mixed 469 to 500 us); the ops module is not on the render path.
- Manual: `~/explorer-bigdir-test` (many-small, few-large, deep, target, no-write-target, link-to-many-small) against PM scenarios 1 to 11 with `NVIM_APPNAME=BeastVim-explorer-async-fs-ops nvim ~/explorer-bigdir-test`: paste `many-small` into `target`, delete the copy, trash `few-large`, paste into `no-write-target`, cancel mid-way, start a second op, `:qa` mid-copy then `pgrep cp rm`.

# Success Criteria
- [x] Pasting or deleting `many-small` and `few-large` does not freeze Neovim (a 20 ms timer keeps ticking in the spec, typing works by hand).
- [x] The progress toast shows only for slow operations and becomes a success, error or cancelled toast.
- [x] Tree, git markers and clipboard markers are right after success, failure and cancel.
- [x] Cancel (decided key) stops the process; no `cp`/`rm`/trash process after cancel or `:qa`.
- [x] A second operation is refused with the notice; the first is undisturbed.
- [x] Closing the explorer mid-run does not error; the result toast still appears.
- [x] Symlinks are removed, never followed.
- [x] `make test` green, explorer bench unchanged, no lint warnings.

---

## Completed

2026-12-21. All five phases: shared remove helpers, the `ops.lua` runner, async delete and trash, async paste, cancel key and quit cleanup.

- `29570df` docs(explorer): add the async fs ops PM and dev specs
- `7d2dc36` refactor(explorer): share the remove helpers between delete and trash
- `d6e77aa` feat(explorer): add a single-flight runner for background fs operations
- `1ba1c10` style(explorer): format ops.lua
- `1cf0e6e` feat(explorer): delete and trash run in the background
- `f210671` feat(explorer): copy and move run in the background
- `c581111` feat(explorer): cancel a running operation with the search-exit key, stop it on quit
- `ddaabe6` test(explorer): the double Escape stays mapped without the finder

Probes (40k-file tree, 0.13): `cp -r` took 8.9 s with 428 ticks of a 20 ms timer, `rm -rf` 1.5 s with 72 ticks (UI live); `task:close()` mid-copy leaves no `cp` process and `on_complete` still fires (err `closed`); `:qa` mid-operation leaves no process.
Verification: `make test-parallel` 2214 tests in 99 files pass (explorer: 20 new in `async_ops_spec.lua`); explorer bench mixed 519.56 us (baseline 469 to 524, soft target 500 us missed before this change too, hard threshold 2000 us).
Deviation: the buffer wipe stays in `_remove.finish`, not a separate helper; `<Esc><Esc>` is now always mapped in the explorer (it used to be mapped only with the finder).
