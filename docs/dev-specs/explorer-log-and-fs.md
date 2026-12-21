---
name: explorer-log-and-fs
description: Explorer logs through the shared Log, scans folders with vim.fs.dir and drops stale children of unreadable folders, and reports through Toast
generated: 2026-12-20
---

> PM Spec: [docs/pm-specs/explorer-log-and-fs.md](../pm-specs/explorer-log-and-fs.md)

# Summary

Scope 2 of 6 of the explorer Neovim 0.13 upgrade (P8, P9, P11 in `nvim-0.13/proposals/explorer.md`). Four phases, each mergeable alone: (1) logging with lifecycle and failure lines, (2) `Tree:expand` on `vim.fs.dir` with `err = true` plus the unreadable-folder fix, and `vim.fs.mkdir`, (3) the 15 `vim.notify` calls become `Toast` and action failures are logged, (4) tracker row. Written against the scope 1 branch (`feat/explorer-013-cleanup`, PR #15); implementation starts after #15 is merged, from the updated `main`.

---

# Context

## Problem

The explorer has no logger: `git status` failures (`git.lua` full refresh and single-file refresh), `fs_event` failures (`watch.lua`), directory scan failures (`tree.lua:Tree:expand`) and action failures are swallowed or shown through `vim.notify`. There is also a real bug: when an expanded directory becomes unreadable, `Tree:expand` returns early on a failed `fs_scandir` and never touches `node.children`, so the tree keeps showing the old files (reproduced on 0.13: after `refresh` and `expand` on a `chmod 000` directory the flat list still has `sub2,f.txt`). Finally the lib uses `vim.notify` where the project convention is Toast.

### Solution

Each module that logs gets `local log = Log.get("explorer")` at its top (the `packer` pattern). `Tree:expand` iterates `vim.fs.dir(path, { err = true, plain = true })`, and on a scan error clears the children, marks the node `unreadable`, and logs (WARN, or DEBUG for ENOENT). `create` uses `vim.fs.mkdir`. All `vim.notify` calls become `Toast(msg, level, { title = "Explorer" })`, with the same words and level. Lifecycle lines are INFO. Nothing logs on hot paths.

---

# Research

### Repo Search
- Searched for: `Log.get`, `Log.` use, `vim.notify`, `Toast(`, `fs_scandir`, `vim.fn.mkdir`, `fs_event`, `result.code`, `git_job`, `expanded`, `unwatch_subtree`, `remove_subtree`, `walk(`, in `lua/beast/libs/explorer/`, `lua/beast/log/`, `lua/beast/libs/packer/`, `test/helper.lua`, `test/libs/explorer/`, `DEVELOPMENT.md` "Logging message convention".
- Found:
  - The shared logger is the `Log` global (`lua/beast/log/init.lua`), used as `local log = Log.get("packer")` at the top of each packer module and `log.warn("failure record unreadable", { path = path(), err = data })`. Convention (DEVELOPMENT.md): constant lowercase message, context table with reused keys (`err`, `code`, `ms`, `n`, `path`, `buf`), the whole error, never on hot paths, ERROR for a caught and swallowed failure, WARN for a degraded path, INFO for lifecycle once per user action, DEBUG for decisions. `Log.get` cannot create a logger inside a fast event, so the logger is created at module top and calls from `vim.uv` callbacks go through `vim.schedule`. `:Beast log explorer level=W` reads it.
  - `test/helper.lua` publishes a stub `Log` whose `get()` returns one shared no-op logger. A spec can replace `_G.Log.get` with a recorder before requiring the lib modules to assert log calls.
  - Toast is the global `Toast(message, level, { title = ... })` (for example `packer/init.lua:436`). Specs set `_G.Toast` to a stub (`search_spec.lua`, `paths_spec.lua`).
  - `vim.notify` sites (15): `autocmds.lua:273`, `prompt.lua:127`, `actions/rename.lua:30,37`, `actions/_jump.lua:76`, `actions/create.lua:22,35`, `actions/delete.lua:98`, `actions/trash.lua:86`, `actions/system_open.lua:17`, `actions/paste_from_clipboard.lua:87,133,166,286`, `actions/debug_node.lua:122`.
  - Swallowed failures: full git refresh `result.code ~= 0` (`git.lua:471-476`), single-file refresh (`git.lua:365-368`), `watch.lua` `new_fs_event` returning nil, `pcall(handle.start ...)` (the result of `start` is ignored: a `nil, err` return is stored as a live watcher) and the dropped callback error, `tree.lua:217-219` scan failure.
  - Restructure risk: `watch.lua` `flush()` only re-scans nodes with `expanded == true` (`watch.lua:21-26`), and `Tree:walk` re-expands open nodes that are not `expanded` (`tree.lua:493-496`). So after a failed scan the node must not stay `expanded = false` (it would be rescanned, and logged, on every walk), and must not be dropped from watching in a way that prevents recovery.
  - Existing tests: 76 explorer tests after scope 1 (`search_spec.lua`, `clipboard_spec.lua`, `paths_spec.lua`). No existing spec covers scan errors, logging or Toast.
- Reuse opportunity: Yes. `Log` and `Toast` as they are; the `search_spec.lua` and `paths_spec.lua` child-side setup pattern; `remove_subtree` in `tree.lua` to drop stale children.

### Built-in / Existing Lib Check
- Checked and probed on 0.13.0:
  - `vim.fs.dir(path, { err = true, plain = true })`: for `EACCES` (`chmod 000`), `ENOENT` (missing) and `ENOTDIR` (a file) the iterator yields exactly one item `(path, nil, "<CODE>: <message>: <path>")`. The same iterator applies the same nil-type `lstat` fallback that the explorer copied (`fs.lua:293-297`). With `err = false` a failed scan is an empty listing, which is why `err = true` is mandatory here (otherwise `Tree:expand` would treat every old child as deleted).
  - `vim.fs.mkdir(path, { parents = true })` is a thin wrapper over `vim.fn.mkdir(path, "p", "493")` (`fs.lua:961`): same errors, default mode 0755.
  - `fs_event` on macOS fires for `chmod`: `chmod 000 sub2` gives `rename` on the parent watcher and `change` on the directory's own watcher, `chmod 755` gives the same events, `rm -rf` fires both. So the PM scenario (the explorer notices the change) holds with the existing watchers.
  - Cost: expanding 200 entries is 76 us with `uv.fs_scandir`, 81 us with `vim.fs.dir` (about +5 us).
  - `vim.system` kill: a killed `git status` calls its callback with a non-zero `signal`; the failure log must ignore `result.signal ~= 0`.
- Decision: **Use** `vim.fs.dir`, `vim.fs.mkdir`, `Log`, `Toast`. **Build** only the unreadable-node handling and the log call sites.

---

# Architecture Changes

All explorer paths are under `lua/beast/libs/explorer/`.

- `init.lua` - modified: `Log.get`; `opened` (only when the view was not already open) and `closed` INFO; `re-rooted` INFO when an outside file re-roots on open.
- `autocmds.lua` - modified: `Log.get`; `re-rooted` INFO (path, buf, why) at the BufEnter outside-root branch; the `vim.notify` at the modified-buffer guard becomes Toast.
- `git.lua` - modified: `Log.get`; `git refresh start` and `git refresh done` INFO (full refresh only, `ms`, `n`); `git status failed` WARN with `code` for a genuine non-zero exit in both the full and single-file refresh.
- `watch.lua` - modified: `Log.get`; check the result of `handle:start` (a `nil, err` return is a failure, today it is kept as a live watcher), WARN `watch failed` with `path`, `err`; the callback error is logged through `vim.schedule` (never from the fast context).
- `tree.lua` - modified: `Log.get`; `Tree:expand` on `vim.fs.dir` with `err = true`; on a scan error clear the children, set `node.unreadable`, set `expanded = true` (no watcher is started), `_touch`, log; a successful expand clears `unreadable`. `Beast.Explorer.Node` gets an `unreadable?` field.
- `actions/create.lua` - modified: `vim.fs.mkdir(parent, { parents = true })`; Toast; ERROR log on a failed create.
- `actions/rename.lua`, `delete.lua`, `trash.lua`, `system_open.lua`, `paste_from_clipboard.lua`, `_jump.lua`, `prompt.lua` - modified: `vim.notify` becomes `Toast`; failures also logged (`err`, `path`).
- `actions/debug_node.lua` - modified: the "no node under cursor" message goes to the log (DEBUG), not Toast.
- `test/libs/explorer/log_and_fs_spec.lua` - new: recorder for `Log` and `Toast`, logging, scan and Toast specs, and a static check that no `vim.notify` is left in the lib.
- `nvim-0.13/TRACKER.md` - modified: scope 1 PR number and `merged`, this scope listed.
- `docs/pm-specs/explorer-log-and-fs.md`, `.html`, and this dev spec's `.md`, `.html` ship in the PR.

## Implementation Phases

## Phase 1: Logging - lifecycle and failures (P8)
1. **Recorder in the new spec first** (File: `test/libs/explorer/log_and_fs_spec.lua`, new)
   - Action: child-side setup that replaces `_G.Log.get` with a recorder (`{ level, msg, ctx }` list per level) and `_G.Toast` with a recorder, before requiring any explorer module, then opens a real explorer like `paths_spec.lua`. Add the Phase 1 specs: `opened` once on open and not again for a re-open on the same root; `closed`; `re-rooted` for a file in a sibling project (path, buf in the context); `git status failed` WARN with `code` for a project whose `.git` is an empty directory (git exits 128); no WARN for a killed in-flight refresh; `watch failed` WARN for `watch.watch("/nonexistent/path")` and no handle stored; no log call during `j`/`k` moves, a `WinScrolled` and a resize. Write them failing first.
   - Why: lock the log contract before touching the code.
   - Depends on: None
   - Risk: Medium (the recorder must be installed before module load)
2. **Add the logger and lifecycle lines** (Files: `init.lua`, `autocmds.lua`)
   - Action: `local log = Log.get("explorer")` at the top. `M.open` records `was_open` (view valid) before `ensure_explorer`, logs `opened` with the root path only when it was not open; `M.close` logs `closed`; the BufEnter re-root branch logs `re-rooted` with `path`, `buf`, `why = "file outside root"`; the open-time re-root in `M.open` (the `ensure_explorer(file_dir)` branch) logs the same. Calls are statements (`log.info(...)`, never `return log.info(...)`).
   - Why: PM scenario 4.
   - Depends on: Step 1
   - Risk: Low
3. **Git refresh and failure lines** (File: `git.lua`)
   - Action: logger at the top. In the full refresh log `git refresh start` (`path = root`) when the job is created and `git refresh done` (`ms`, `n = vim.tbl_count(status)` after parsing, no `n` on the cached-output path) in the scheduled callback. Log `git status failed` (`code`, `path`) only when `result.code ~= 0 and result.signal == 0` in both the full and single-file refresh (the in-flight kill must not log). `ms` from `vim.uv.hrtime()`.
   - Why: PM scenario 5.
   - Depends on: Step 1
   - Risk: Medium (single-flight kill and the cached-output early return)
4. **Watcher failures** (File: `watch.lua`)
   - Action: logger at the top. `local ok, started, err = pcall(handle.start, ...)`: when `not ok` or `not started` close the handle, `log.warn("watch failed", { path = dir_path, err = ... })` and return without storing it (today `pcall` returning `true, nil, err` is stored). When `new_fs_event()` returns nil log the same. The callback error branch schedules a `log.warn("watch event failed", ...)` through `vim.schedule` (fast context, no logger calls directly).
   - Why: PM scenario 6, and the latent "dead watcher stored as live" bug.
   - Depends on: Step 1
   - Risk: Medium (watcher lifecycle, `state.watchers`)

## Phase 2: Scan with vim.fs.dir and the unreadable-folder fix (P9)
1. **Specs first** (File: `test/libs/explorer/log_and_fs_spec.lua`)
   - Action: add the scan specs (skipped when the process is root, `chmod 000` does not block root): an expanded folder, then `chmod 000` and `refresh` plus `expand` leaves no children in the flat list and one WARN `cannot read folder` (`path`, `err` containing `EACCES`); the same folder after `chmod 755` shows its files again; a deleted folder logs no WARN (a DEBUG `ENOENT` line) and the node can be removed by its parent refresh; first expansion of an already unreadable folder yields an empty folder and one WARN; `Tree:expand` on a normal folder still adds, keeps and removes children as before (existing behavior pinned: create, delete, rename a file and re-expand); creating `docs/guides/intro.md` through the create action (stub `prompt.inline` to capture the callback) creates both folders and the file.
   - Why: PM scenarios 1, 2, 3, 8.
   - Depends on: Phase 1 Step 1
   - Risk: Medium
2. **`Tree:expand` on `vim.fs.dir`** (File: `tree.lua`)
   - Action: replace `uv.fs_scandir` and `uv.fs_scandir_next` plus the nil-type `lstat` fallback with `for name, ftype, err in vim.fs.dir(node.path, { err = true, plain = true })`. The first yielded item with `err` ends the scan: clear the children (`remove_subtree` on each, `node.children = {}`), set `node.unreadable`, `node.expanded = true` (no watcher), `_touch()`, and log: `log.debug("folder gone", ...)` for `ENOENT`, `log.warn("cannot read folder", { path, err })` otherwise; return. On success set `node.unreadable = nil`. Keep the rest of the merge logic as is. Note: `walk` only re-expands nodes with `expanded == false`; recovery after `chmod 755` comes from the parent's watcher (`rename` event) which unwatches the subtree (`unwatch_subtree` clears `expanded` on the unreadable node) so the next walk rescans it.
   - Why: scan errors become visible, stale files disappear, the nil-type fallback is no longer local code.
   - Depends on: Step 1
   - Risk: Medium (watcher interplay: an unreadable node has no watcher of its own)
3. **`vim.fs.mkdir`** (File: `actions/create.lua`)
   - Action: `vim.fn.mkdir(parent, "p")` becomes `vim.fs.mkdir(parent, { parents = true })`.
   - Why: P9.
   - Depends on: None
   - Risk: Low
4. **Expand cost** (no file)
   - Action: A/B script (not committed) on a 200-entry folder, expect about +5 us; run `scripts/bench-explorer.lua` and compare with the scope 1 numbers.
   - Depends on: Step 2
   - Risk: Low

## Phase 3: Toast and failure logs (P11)
1. **Specs first** (File: `test/libs/explorer/log_and_fs_spec.lua`)
   - Action: Toast specs through easy triggers: pasting with an empty clipboard gives `Toast("Clipboard is empty", INFO, { title = "Explorer" })`; jumping to the next git file with nothing to jump to gives the empty message at INFO; a rename to an existing name gives the WARN with the same words; create over an existing file gives "Already exists: <name>" at WARN (stub `prompt.inline`). A static check reads every `.lua` file under `lua/beast/libs/explorer/` and fails if `vim.notify` appears. A failed create or delete logs ERROR with `err` and `path`.
   - Why: PM scenario 7.
   - Depends on: Phase 1 Step 1
   - Risk: Medium
2. **Replace the 15 `vim.notify` calls** (Files: `autocmds.lua`, `prompt.lua`, `actions/rename.lua`, `_jump.lua`, `create.lua`, `delete.lua`, `trash.lua`, `system_open.lua`, `paste_from_clipboard.lua`)
   - Action: `Toast(<same message>, <same level>, { title = "Explorer" })`. Where a failure already produced a message (`delete.lua:98`, `rename.lua:37`, `create.lua:35`, `trash.lua:86`, `system_open.lua:17`, paste errors) also `log.error(...)` with `err` and `path` (paste failures log at WARN, matching their Toast level) once per failure, before the Toast. Do not rewrite the message text.
   - Why: project convention, PM scenario 7.
   - Depends on: Step 1
   - Risk: Low
3. **Debug-only message to the log** (File: `actions/debug_node.lua`)
   - Action: `vim.notify("[explorer] no node under cursor", WARN)` becomes `log.debug("no node under cursor")`.
   - Why: diagnostics go to the log, Toast is for user messages (DEVELOPMENT.md).
   - Depends on: None
   - Risk: Low

## Phase 4: Tracker row
1. **Update the tracker** (File: `nvim-0.13/TRACKER.md`)
   - Action: in the explorer row's Scopes, `explorer-013-cleanup (#15) merged` and `explorer-log-and-fs (#<this PR>)` when known (the PR number is added by the next scope's PR, same as #15 was); Status stays `in progress`. Do not touch `CHANGELOG.md` or any generated file.
   - Why: the tracker ships with the work.
   - Depends on: Phase 3
   - Risk: Low

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/explorer` after each phase (76 existing plus the new `log_and_fs_spec.lua`). The recorder replaces `Log.get` and `Toast` in the child before the explorer modules load. `chmod` specs are skipped when running as root.
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua` (mixed stays about 490 to 520 us, no regression), plus the ad-hoc expand A/B (about +5 us for 200 entries). Run `BEAST_LOG=*=off` and without to confirm logging does not change the render bench.
- Manual (PM scenarios), in the implement-spec worktree with `NVIM_APPNAME=BeastVim-explorer-log-and-fs nvim`, with a second terminal as the external agent:
  - Scenario 1: `mkdir -p /tmp/repro/sub2; echo x > /tmp/repro/sub2/f.txt`, open `/tmp/repro`, expand `sub2`, run `chmod 000 /tmp/repro/sub2`: the files disappear, `:Beast log explorer level=W` shows one warning. `chmod 755`: the files come back.
  - Scenario 2: `rm -rf /tmp/repro/sub`: it disappears, no WARN; `:Beast log set explorer debug` shows the debug line.
  - Scenarios 3 to 8: as in the PM spec.
- Lint: `stylua --check`, `grep vim.notify lua/beast/libs/explorer` returns nothing.

# Success Criteria

- [x] After `chmod 000` on an expanded folder its old files are gone from the tree and a warning is in the log.
- [x] After `chmod 755` the files come back without a restart.
- [x] Deleting a folder from outside makes it disappear, with no warning at the default level.
- [x] `:Beast log explorer` shows opened, re-rooted, git refresh and closed lines for the matching actions.
- [x] A watcher that cannot start and a failing git each leave one warning, and the explorer keeps working; a killed in-flight git refresh logs nothing.
- [x] Every explorer message is a Toast with the same words and level as before, and no `vim.notify` is left in the lib.
- [x] Scrolling, cursor moves and resizing write nothing to the log.
- [x] Creating a file inside new folders still works.
- [x] All explorer tests pass, render bench has no regression, expand is within about +5 us for 200 entries.
- [x] Tracker row updated (scope 1 shows `(#15)`, `merged` is added once #15 merges).

# Completed

2026-12-20. All four phases done in `~/.config/BeastVim-explorer-log-and-fs` on `feat/explorer-log-and-fs`, stacked on `feat/explorer-013-cleanup` (PR #15 was not merged yet).

- Phase 1: shared Log in the explorer: opened, closed, re-rooted, git refresh start and done, git and watcher failures. Phase 2: `Tree:expand` on `vim.fs.dir` with `err = true`, unreadable folders shown empty and logged once, `vim.fs.mkdir`. Phase 3: the 15 `vim.notify` calls are Toasts with the same words and level, action failures logged. Phase 4: tracker row.

Commits:
- `0984554` feat(explorer): log open, close and re-root through the shared Log
- `3ee08ae` feat(explorer): log git refresh start and done, and git status failures
- `de7c0e1` fix(explorer): log watcher failures and stop storing a watcher whose start failed
- `046904d` test(explorer): specs for lifecycle and failure logging, Log stub for the bench
- `14a5f4c` fix(explorer): show an unreadable folder as empty and log why, scanning with vim.fs.dir
- `4c378de` refactor(explorer): create folders with vim.fs.mkdir
- `07d040c` refactor(explorer): send the no-node-under-cursor debug message to the log
- `6303c12` refactor(explorer): show messages as Toast and log action failures
- `b3e8f3e` test(explorer): specs for scans of unreadable folders and Toast messages
- `91e0793` docs(nvim-0.13): record the explorer-013-cleanup PR in the tracker
- `c0f52c1` fix(explorer): log an unreadable folder once when two watchers fire together
- `ed6d378` test(explorer): cover recovery through the parent watcher and no rescan per walk

Verification: explorer tests 98 of 98 (76 from scope 1 plus 22 new in `log_and_fs_spec.lua`; the Phase 3 message specs and the scan specs were each run red against the old code first); `stylua --check` clean; render bench mixed 469 to 474 us (scope 1: 489 to 500 us), no regression; `Tree:expand` of 200 entries 113 to 116 us before and 116 to 118 us after, about +3 us; real run on the worktree config with the real Log (headless, `chmod 000` then `755`, `rm -rf` of an expanded folder, git repo): the files disappear and come back, one `cannot read folder` warning, a deleted folder logs nothing at the default level, `opened`, `git refresh start/done` (ms, n) and `closed` lines appear; code-reviewer: PASS WITH WARNINGS, the warnings (recovery spec went through the child, git.lua indentation) were fixed. Notes: an unreadable root folder cannot recover by itself (no parent watcher); paste failures log at WARN to match their Toast level; `scripts/bench-explorer.lua` gained a no-op `Log` stub because the modules now take a logger at load; the "git_job = nil" in the full refresh callback can clear a newer job handle after a kill (pre-existing, not changed). The `docs/CODEMAP/` regeneration was skipped: no module, API or layout changed.
