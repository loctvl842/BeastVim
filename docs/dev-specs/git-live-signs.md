---
name: git-live-signs
description: The git lib subscribes to the shared git-dir watcher so gutter signs follow git add, commit and branch switches live
generated: 2026-12-23
---

> PM Spec: [docs/pm-specs/git-live-signs.md](../pm-specs/git-live-signs.md)

# Summary

Add one small module to the git lib, `git/watch.lua`, that keeps one subscription per git directory to the shared `Util.gitdir.watch` (built for the explorer and statusline in PR #22). When `index` or `HEAD` changes, it refreshes every attached buffer of that git directory through the existing single-flight `schedule_diff`, once per burst. `git/init.lua` registers a buffer on attach and removes it on detach. No new setting, no change to the diff or sign code.

---

# Context

## Problem

The git lib refetches the index and HEAD text only on `BufWritePost`, `FocusGained`, a text reload, and after its own stage or reset (the autocmds in `ensure_autocmds` in `lua/beast/libs/git/init.lua`, and `actions.lua`). `git add`, `git commit` and `git restore --staged` run in a terminal split inside Neovim change `index` or `HEAD` but not the buffer's file, so neither focus nor `autoread` fires, and the staged and unstaged tiers stay stale (PM spec scenarios 1, 2, 4).

### Solution

`git/watch.lua` owns a table `gitdir -> { unsub, bufs, debounce }`. `add(gitdir, buf)` creates the subscription on first use and records the buffer, `remove(gitdir, buf)` drops it and closes the subscription with the last buffer. The subscription filters to `index` and `HEAD`, coalesces a burst into one trailing debounced call, and refreshes each buffer of that git dir with `schedule_diff(buf, true, true)`.

---

# Research

### Repo Search
- Searched for: `Util.gitdir`, `gitdir`, `fs_event`, `watch` under `lua/`; `schedule_diff`, `M.attach`, `M.detach`, `FocusGained` in `lua/beast/libs/git/init.lua`; `Util.debounce`; tests under `test/libs/git` and `test/libs/explorer`.
- Found:
  - `lua/beast/util/gitdir.lua` (PR #22): `Util.gitdir.find(dir)` and `Util.gitdir.watch(git_dir, fn)`. The watch is one `fs_event` per git dir shared by all subscribers, watches the directory (git replaces `index` and `HEAD` by renaming a lock file over them), never reports `*.lock`, returns an unsubscribe function or `false` when it cannot start (logged once), and closes the handle with the last unsubscribe. Used by `explorer/watch.lua:138-145` (the pattern to copy: `if name == "index" or name == "HEAD" then ... end`) and `statusline/components/git_branch.lua`. Works for worktrees and submodules (`.git` file).
  - The git lib already has `ctx.gitdir` from `git rev-parse --absolute-git-dir` (`repo.lua`), the right git dir for worktrees and submodules, and `st.ctx` on every attached buffer.
  - `schedule_diff(buf, refresh_base, refresh_head)` is single-flight per buffer and merges pending flags (`schedule_diff` in `init.lua`), so overlapping refreshes of a buffer collapse by themselves. `Util.debounce(ms, fn)` is a trailing-edge debouncer with `:close()` (`lua/beast/util/debounce.lua`). `config.debounce_ms` is 200.
  - `signs.place_*` clears and re-places the extmarks in one tick, so a repeated identical refresh causes no visible flicker.
  - `FocusGained` and `BufWritePost` refetch already exist and stay as the fallback.
- Reuse opportunity: Yes. Reuse `Util.gitdir.watch`, `Util.debounce`, `schedule_diff`, `ctx.gitdir`, the explorer's subscription pattern, and the test setup of `test/libs/git/notice_spec.lua` (real temp repo, wait loops).

### Built-in / Existing Lib Check
- Checked: Neovim 0.13 `autoread` file watchers, `vim.uv.new_fs_event`, `Util.gitdir`, `Util.debounce`, `vim.fs` helpers.
- Found:
  - `autoread` watches buffer files only. Probed on 0.13.0 with an open buffer: `git add` and `git commit` produced zero events; a branch switch that changed the file produced one reload (`BufReadPost`, `on_reload`), which the lib already handles.
  - **Considered and rejected: `autoread` on hidden buffers of `.git/index` and `.git/HEAD`.** Probed on 0.13.0: it does fire on `git add` and `git commit`. Rejected because it loads the whole binary index into a text buffer on every git write (several MB in a large repo), adds loaded buffers that other code walks (this lib attaches to loaded buffers, sessions, `:ls!`), and needs a per-repo create and wipe lifecycle that `Util.gitdir.watch` already provides.
- Decision: **Reuse** `Util.gitdir.watch` (no new `fs_event` code). **Build** only the small per-gitdir buffer registry in `git/watch.lua`, because the shared watcher is ref-counted per subscriber but has no notion of which buffers to refresh.

Design points settled:
- One subscription per git dir for the whole git lib (not per buffer); the buffer set decides what to refresh.
- Key by `uv.fs_realpath(ctx.gitdir) or ctx.gitdir`, so the same repo reached through a symlink shares the explorer's and statusline's handle (`Util.gitdir` keys by realpath).
- Burst: one `Util.debounce(config.debounce_ms, ...)` per git dir; the fire calls `schedule_diff(buf, true, true)` for each buffer, and the single-flight scheduler merges anything still running.
- A stage done from Neovim: `git apply --cached` rewrites `index`, so the watcher fires once after the lib's own refresh. The second refresh refetches `index` and `HEAD`, finds the same text and re-places identical extmarks in one tick (no visible repaint, about two cheap `git show` calls). A skip-if-unchanged shortcut is deliberately not added: `on_reload` and the untracked retry need the recompute even when the base text is unchanged, so it would add flags for no visible gain.
- Unsubscribe when the last buffer of a git dir detaches (`M.detach`, which `BufFilePost`, `:edit` and `on_detach` already route through).
- Logging per `DEVELOPMENT.md`: DEBUG `watching git dir` and `unwatched git dir` once per subscription, DEBUG `refresh on git change` `{ path, n }` once per debounced burst, never per write; the failure to start is logged by `Util.gitdir`.

---

# Architecture Changes

- `lua/beast/libs/git/watch.lua` - new: per git dir registry of attached buffers over `Util.gitdir.watch`, filter to `index` and `HEAD`, debounced refresh.
- `lua/beast/libs/git/init.lua` - modified: `watch.add(ctx.gitdir, buf)` after a successful attach, `watch.remove` in `M.detach`; pass the refresh function.
- `test/libs/git/live_signs_spec.lua` - new: terminal-style git commands against open buffers.
- `docs/CODEMAP/libraries.md` - modified: git tree gets `watch.lua`.
- `nvim-0.13/TRACKER.md` - modified: git row.

## Implementation Phases

## Phase 1: The watch module - one subscription per git dir

1. **Create `git/watch.lua`** (File: `lua/beast/libs/git/watch.lua`, new)
   - Action: module-level `local log = Log.get("git")`; table `dirs` mapping realpath(gitdir) to `{ unsub, bufs = set, debounce }`; `M.add(gitdir, buf, refresh)` (create the entry on first use: `Util.gitdir.watch(key, fn)` where `fn(name)` ignores everything except `index` and `HEAD` and calls `entry.debounce()`; if the watch returns `false`, store nothing so the next attach retries; log DEBUG `watching git dir`), `M.remove(gitdir, buf)` (drop the buffer, and on the last one call `unsub()`, `debounce:close()`, delete the entry, log DEBUG `unwatched git dir`). The debounced function logs DEBUG `refresh on git change` `{ path, n }` once and calls `refresh(buf)` for each live buffer in the set (skipping invalid buffers). `refresh` is the function passed to `add`, stored on the entry.
   - Why: PM Behavior Rules 1 to 3 and 7 (works in every kind of checkout, one refresh per burst, nothing watching a repo with no open file).
   - Depends on: None
   - Risk: Low
2. **Tests for the module** (File: `test/libs/git/live_signs_spec.lua`, new)
   - Action: real temp repo in the child; call `watch.add` with a recording `refresh`; run `git add` and `git commit` with `vim.system(...):wait()`; assert `refresh` is called once per burst for each registered buffer (5 rapid `git add` calls in a row give one call), not for a `.lock` write, and that removing the last buffer unsubscribes (wrap `Util.gitdir.watch` in the child to count live subscriptions).
   - Why: scenarios 6 and 8 and the filter rule.
   - Depends on: Step 1
   - Risk: Low
3. **Commit** `feat(git): add a per git dir watcher registry`, `test(git): cover the git dir watcher registry`.
   - Verify: `make test TEST_FILE=test/libs/git` (67 baseline plus new pass).

## Phase 2: Wire it into attach and detach

1. **Subscribe on attach** (File: `lua/beast/libs/git/init.lua`, after the `attached` log in `M.attach`)
   - Action: `require("beast.libs.git.watch").add(st.ctx.gitdir, buf, function(b) schedule_diff(b, true, true) end)`; same `refresh` function for every add (define it once at module scope).
   - Why: PM scenarios 1 to 4.
   - Depends on: Phase 1
   - Risk: Low
2. **Unsubscribe on detach** (File: `lua/beast/libs/git/init.lua`, in `M.detach`, before `state[buf] = nil` clears `st.ctx`)
   - Action: `watch.remove(st.ctx.gitdir, buf)`.
   - Why: scenario 8 and no leaked handle after `:edit`, rename or wipe.
   - Depends on: Step 1
   - Risk: Low
3. **Integration tests** (File: `test/libs/git/live_signs_spec.lua`)
   - Action: with a real attached buffer: PM scenario 1 (edit a line, `git add` outside Neovim's focus, wait until `Git._get_state(buf).staged_line_signs` has the line and `line_signs` loses it), scenario 2 (`git commit`, staged signs empty), scenario 4 (same in a `git worktree add` directory and a submodule), scenario 5 (stage from Neovim: the final signs are right and the number of `git show` refetches stays small), scenario 8 (wipe the buffer: live subscription count returns to 0), and that `BufWritePost`/`FocusGained` fallbacks still refresh (existing tests).
   - Why: success criteria 1 to 5.
   - Depends on: Steps 1 and 2
   - Risk: Medium (async timing in tests; use wait loops with a 3 s timeout, no fixed sleeps)
4. **Commit** `feat(git): refresh signs when git changes the index or HEAD`, `test(git): cover live signs`.
   - Verify: tests; `nvim --clean --headless -l scripts/bench-git.lua` and `scripts/bench-git-blame.lua` unchanged (stub `Log` and `Toast` already there; the watcher is not on the diff or blame hot path). E2E in tmux with `NVIM_APPNAME=BeastVim-git-live-signs`: PM scenarios 1 to 8 (a `:terminal` split with `git add -p`, `git commit`, `git switch`; a worktree; `git add -A` on many files; close the file). Read the log at debug: one `refresh on git change` per command burst.

## Phase 3: Docs and tracker

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, git section)
   - Action: add `watch.lua` to the git file tree with one line (registry over `Util.gitdir.watch`; refreshes attached buffers on `index`/`HEAD` change).
   - Depends on: Phase 2
   - Risk: Low
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`, git row)
   - Action: Scopes `git-nvim-013 (#23) merged`, `git-live-signs (#PR)` (replacing `git-shared-watcher`); Notes: PR #22 delivered the shared resolver and watcher (`Util.gitdir`), so the old three-lib scope shrank to this lib; set the row to `done` in this PR since it is the last scope. Keep the existing deferred/dropped notes and add: `autoread` on hidden `.git` buffers rejected (probe, binary index in a text buffer).
   - Why: the tracker ships with the PR (protected main).
   - Depends on: PR number
   - Risk: Low
3. **Commit** `docs(nvim-0.13): close the git row`. Never edit CHANGELOG files.

---

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/git` after each phase (67 baseline plus the new `live_signs_spec.lua`).
- Bench: `scripts/bench-git.lua` and `scripts/bench-git-blame.lua` once after phase 2, to confirm no change (they do not exercise the watcher).
- Diagnostics: no new language-server diagnostics (`stylua --check` on the new and touched files; CI also runs lua-language-server).
- Manual: PM scenarios 1 to 8 in tmux with a worktree config, repo in a temp directory, log at debug.

# Success Criteria

- [x] Signs update about a second after `git add`, `git commit` and `git switch` run in a terminal split, with no save and no focus change, in a normal checkout, a worktree and a submodule (PM 1 to 4).
- [x] Staging from Neovim does not visibly repaint twice (PM 5).
- [x] `git add -A` on many files gives one refresh per buffer after the burst, and Neovim stays responsive (PM 6).
- [x] Closing the last file of a repo leaves no subscription (PM 8, test counts live subscriptions).
- [x] `BufWritePost` and `FocusGained` refresh unchanged.
- [x] Benches unchanged; at most one DEBUG line per burst and one per subscribe or unsubscribe.
- [x] Tracker row set to `done` in the same PR; no CHANGELOG edits.

---

# Completed

2026-12-23. Phases 1 to 3 done: the per git dir watcher registry (`git/watch.lua`), wiring into attach and detach, codemap and tracker row (git row now `done`). The code review found a key mismatch in `remove` (a git dir reached through a symlink and then deleted would leak its subscription); fixed by remembering the key per buffer, with a regression test.

- `aed26f4` feat(git): add a per git dir watcher registry
- `951b56b` test(git): cover the git dir watcher registry
- `1afd89a` feat(git): refresh signs when git changes the index or HEAD
- `7df14d5` test(git): cover live signs
- `8b8fe88` docs(git): list the watcher in the codemap and close the tracker row
- `1325fcc` fix(git): remove a git dir watch under the key it was added with
- `e4a7120` test(git): cover HEAD, reload, submodule and a vanished git dir, wait instead of sleeping

Verification: 81 git tests pass (67 before this change, 14 new in `live_signs_spec.lua` run 3 times in a row without a flake). The new tests fail without the wiring (scenarios 1, 2, 4, 8) and the vanished git dir test fails with the old `remove`. Diff and blame benches unchanged (the watcher is not on their path). E2E in tmux (`NVIM_APPNAME=BeastVim-git-live-signs`, log at debug): `git add f.txt` in a `:terminal` split inside Neovim moved both changed lines to the staged tier (`staged = {5, 20}, unstaged = {}`) with no save and no focus change; `git commit` in the same terminal emptied both; the log shows one `refresh on git change` per burst. Not exercised by hand: the submodule and `git switch` cases (covered by tests).
