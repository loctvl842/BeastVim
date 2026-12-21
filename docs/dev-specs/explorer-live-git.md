---
name: explorer-live-git
description: Keep explorer git badges live without focus - a recursive watcher on the tree root, a watcher on the git directory, and a status call that cannot rewrite the index
generated: 2026-12-21
---

> PM Spec: [docs/pm-specs/explorer-live-git.md](../pm-specs/explorer-live-git.md)

# Summary

The explorer already watches directories, but only to re-scan the tree; it never refreshes git, and nothing watches `.git`, so badges are stale until `FocusGained`. We add two owned watchers (a recursive one on the tree root for worktree edits, a non-recursive one on the git directory for `git add`, `commit`, `checkout`, `restore`), both feeding the existing debounced `git.schedule_refresh`. To make that loop-proof, the explorer's own `git status` runs with `--no-optional-locks` so it can never rewrite `.git/index`.

Stacking: this scope needs scope 2 (`Log`, failure handling), which ships inside PR #15. Branch from `feat/explorer-013-cleanup` until #15 merges, then retarget to `main`.

---

# Context

## Problem

Refresh triggers today are `BufWritePost`, `FocusGained` and `User BeastGitIndexChanged` (`autocmds.lua`). `watch.lua` `flush()` re-scans expanded directories and renders but never calls `git.schedule_refresh`. Nothing watches `.git`. With only the explorer open (no buffers, so no `autoread` and no `BufWritePost`) an external edit, `git add` or `git commit` leaves badges stale until focus. Also, the explorer's `git status` is a normal one: it may take the optional index lock and rewrite `.git/index`, which would make any `.git` watcher refresh itself forever.

### Solution

`watch.lua` gains `watch.start_git(git_root)` / teardown inside the existing `watch.stop_all()`, so every current teardown site (close, re-root, `WinClosed`) already stops them. Handle A is a recursive `fs_event` on the tree root: any event outside `.git/` and outside git-ignored directories calls `git.schedule_refresh`. Handle B is a non-recursive `fs_event` on the git directory: only `index` and `HEAD` events call it (lock files are ignored). The existing `flush()` also calls `git.schedule_refresh`, so platforms without recursive watching still cover expanded folders. `git.lua` adds `--no-optional-locks` to both status invocations.

---

# Research

## Probes (this machine: macOS, Neovim 0.13.0, `vim.uv.new_fs_event`)

Probe scripts: scratchpad `gitprobe.lua`, `gitprobe2.lua` (not committed; the same facts become the specs below).

| Action | Non-recursive watch on project root | Non-recursive watch on `.git` | Recursive watch on root |
|---|---|---|---|
| edit tracked file, new file | event (`a.txt`) | none | event (`lua/deep/er/f.lua`) |
| edit file in an ignored dir | event only if that dir is the root | none | event (`node_modules/x/y.js`) |
| `git add`, `restore --staged` | none | `index.lock`, `index` | `.git/index` (and objects noise) |
| `git commit` | none | `index`, `HEAD.lock`, `packed-refs.lock`, `COMMIT_EDITMSG` | `.git/index`, `.git/refs/heads/<b>`, `.git/logs/HEAD`, many `.git/objects/..` |
| `git checkout -b` / switch | none | `index`, `HEAD` | `.git/index`, `.git/HEAD` |
| plain `git status` after a `touch` | stat-dirty | `index.lock`, then `index` TWICE | `.git/index` (loop!) |
| `git status` again right after | none | `index.lock`, `index` twice (racy timestamps get re-stamped) | `.git/index` |
| `git --no-optional-locks status` after a `touch` | stat-dirty (the touch only) | NOTHING | nothing from `.git` |

Conclusions:
- `index` is the one filename that covers add, commit, checkout and restore. `HEAD` is redundant for checkout (index changes too) but cheap and covers `git symbolic-ref` style switches.
- The loop risk is real: plain `git status` rewrote the index on a clean repo. `--no-optional-locks` removes it completely (zero `.git` events). Filtering `*.lock` names is not enough on its own.
- A recursive handle on macOS sees nested edits (needed for badges of collapsed folders) but is noisy: `.git/objects/*` on every commit and every write inside ignored dirs (build output, `node_modules`).
- `libuv` honours `recursive = true` on macOS and Windows only; on Linux it is silently a non-recursive watch of the root. No platform branch is needed in our code: the start call succeeds either way and Linux simply gets root-level coverage plus the existing expanded-folder watchers.

### Repo Search
- Searched for: `fs_event`, `schedule_refresh`, `FocusGained`, `BeastGitIndexChanged`, `watchers`, `debounce`, `--ignored`, `optional-locks`, `resolve_git_root` under `lua/beast/libs/explorer` and `lua/beast/libs/git`.
- Found: `watch.lua` (debounced `flush`, `watch/unwatch/stop_all`, `state.watchers` keyed by path, log lines from scope 2); `git.lua` (`refresh` single-flight and killing, `schedule_refresh` 200 ms trailing debounce, `git_output_cache` that makes an unchanged status cost only the process, `resolve(path, parent)` which already treats a descendant of an ignored directory as ignored, `resolve_git_root`); `Util.debounce` (trailing only); `autocmds.lua` focus/save/`BeastGitIndexChanged` hooks.
- Reuse opportunity: Yes - `git.schedule_refresh` as the single entry point, `state.watchers` + `stop_all` for lifecycle, `git.resolve` for the ignored-ancestor filter, `Log` lines from scope 2, `setup({ git = true })` from `test/libs/explorer/log_and_fs_spec.lua`.

### Built-in / Existing Lib Check
- Checked: `vim.uv.new_fs_event` (recursive flag, probed), `vim.fs.watch` (not used: it wraps the same `fs_event`, but adds per-event filename plumbing we do not need and hides `start` errors we log), Neovim 0.13 `autoread` (`lua/nvim/autoread.lua`: per open buffer only, no help with an explorer-only session; keeps working for open files), `libs/git` (index/HEAD refetch only on `FocusGained`, explicitly out of scope).
- Decision: **Reuse** the explorer watch/refresh infrastructure, **Build** the two small watcher handles and the event filter. No new module: the code lives in `watch.lua` next to the handles it manages.

---

# Architecture Changes

- `lua/beast/libs/explorer/git.lua` - modified: add `--no-optional-locks` to the full and the single-file status commands (`git -C root --no-optional-locks status ...`); export nothing new.
- `lua/beast/libs/explorer/watch.lua` - modified: `M.start_git(git_root)` creates handle A (recursive, tree root) and handle B (non-recursive, `<git_root>/.git`); both stored in `state.watchers` under reserved keys; `flush()` calls `git.schedule_refresh`; `stop_all()` stops both (it already clears `state.watchers`).
- `lua/beast/libs/explorer/init.lua` - modified: call `watch.start_git` after the tree exists and the git root resolves, in the open path and after a re-root; no new teardown (it relies on `watch.stop_all`).
- `lua/beast/libs/explorer/autocmds.lua` - modified (only if needed): the BufEnter re-root branch must restart the git watchers on the new root; check in Phase 2.
- `test/libs/explorer/live_git_spec.lua` - new: specs below.
- `docs` / tracker: `nvim-0.13/TRACKER.md` explorer row updated in the PR (same convention as earlier scopes).
- No change to `lua/beast/libs/git/` (follow-up in the plan).

## Implementation Phases

## Phase 1: Status that cannot rewrite the index - remove the loop risk first

1. **Add `--no-optional-locks`** (File: `lua/beast/libs/explorer/git.lua`)
   - Action: put `--no-optional-locks` before `status` in `refresh_file` and in `M.refresh`.
   - Why: the explorer's own look-up must never touch `.git`, otherwise any `.git` watcher self-triggers (probed). Valuable on its own (a background `git status` no longer races with the user's `git add`).
   - Depends on: None
   - Risk: Low
2. **Spec: status does not rewrite the index** (File: `test/libs/explorer/live_git_spec.lua`)
   - Action: real `git init` repo, commit a file, `touch` it (stat-dirty), record the `.git/index` mtime and inode, run `git.refresh` and wait for `git refresh done`, assert both unchanged. Also assert the command line contains `--no-optional-locks` by recording `vim.system` calls.
   - Depends on: Step 1
   - Risk: Low (mtime granularity: use inode plus `stat.mtime` in ns, and sleep 1.1 s after the commit so the racy-timestamp case is real)

## Phase 2: Watchers - the live behavior

1. **Refresh from `flush()`** (File: `lua/beast/libs/explorer/watch.lua`)
   - Action: after `ui.render()`, call `git.schedule_refresh(on_done)` where `on_done` is `ui.flush()` + `sticky.refresh()` (same as `FocusGained`). Check for a require cycle (`sticky`/`git` requiring `watch`); use a lazy require if needed.
   - Why: covers edited, added, removed files in expanded folders on every platform, with or without buffers.
   - Depends on: Phase 1
   - Risk: Low
2. **Git-directory watcher (handle B)** (File: `lua/beast/libs/explorer/watch.lua`)
   - Action: `fs_event` on `<git_root>/.git` when it is a directory (a `.git` file, i.e. worktree or submodule, is out of scope: log DEBUG `git dir not watched` and skip). Callback runs in the fast-event context: only inspect `filename`, accept exactly `index` and `HEAD`, then `vim.schedule` the `git.schedule_refresh` call. Same `start` result handling as `M.watch` (`log.warn("watch failed", ...)`, no stored handle on failure).
   - Why: `git add`, `commit`, `checkout`, `restore --staged` (probed: only `.git` sees them).
   - Depends on: Phase 1 (no-loop guarantee)
   - Risk: Medium (watcher lifecycle; fast-event rules)
3. **Recursive tree watcher (handle A)** (File: `lua/beast/libs/explorer/watch.lua`)
   - Action: `fs_event` with `{ recursive = true }` on the tree root. Filter in the callback, cheapest first: drop names under `.git/` (handle B owns them); drop events whose path lies inside a directory that `git.resolve` reports as ignored (uses `state.git.status`, so it needs no extra process); everything else calls `git.schedule_refresh`. Do NOT re-scan the tree from this handle (the per-directory watchers already do that for expanded folders).
   - Why: badges of collapsed folders and files in them (PM scenario 1), where no per-directory watcher exists.
   - Depends on: Step 2
   - Risk: Medium (noise from ignored dirs; the first status, before `state.git.status` is known, lets the first events through, which is acceptable)
4. **Lifecycle** (Files: `watch.lua`, `init.lua`, `autocmds.lua`)
   - Action: `watch.start_git(git_root)` called from `ensure_explorer` after the tree and git root exist and again after a re-root; keys `"<git>"` and `"<tree>"` in `state.watchers`; `stop_all()` already stops everything. Add `log.info("git watcher started", { path = ... })` / `stopped` per the logging convention; no logging inside the event callbacks.
   - Why: scenario 10 (close stops everything, reopen restarts).
   - Depends on: Steps 2 and 3
   - Risk: Medium (re-root path)
5. **Specs** (File: `test/libs/explorer/live_git_spec.lua`)
   - Action (each uses a real repo, writes with `vim.fn.writefile` / `vim.fn.system`, waits with `vim.wait` for a new `git refresh done` log entry, no focus event, no buffers):
     - edit a tracked file, create a file, delete a file: badge map changes (scenarios 1, 2)
     - `git add`, `git restore --staged`, `git commit`, `git checkout -b`: badge map changes (3, 4, 5)
     - file inside a COLLAPSED folder changes: the folder badge changes (needs handle A; skipped with a clear message on a platform where recursive watching is unavailable)
     - burst: write 40 files within 300 ms, assert exactly one `git refresh start` after the burst (6)
     - quiet: after settling, 1 s of nothing, `git refresh start` count unchanged (7)
     - no loop: one change gives exactly one refresh start, then silence for 1.5 s, with a dirty-stat repo (the racy case)
     - write inside an ignored directory: no refresh start
     - not a git folder: no watchers created, no errors (9)
     - close stops watchers (`next(state.watchers) == nil`), reopen restarts them (10)
     - start failure (fake: stub `uv.new_fs_event` returning nil) logs WARN and the explorer still opens
   - Depends on: Steps 1-4
   - Risk: Medium (timing; use generous `vim.wait` timeouts and count log entries, never sleeps)

## Phase 3: Verification and docs

1. **Bench and cost**: run `nvim --clean --headless -l scripts/bench-explorer.lua` (unchanged expected: render untouched); measure `git status --ignored` wall time on the finder bench repo (`scripts/make-finder-bench-repo.sh`) to document the per-refresh cost under a burst.
2. **Tracker**: update `nvim-0.13/TRACKER.md` explorer row (add `explorer-live-git (#N)`; also apply the pending `explorer-013-cleanup (#15) merged, explorer-log-and-fs (#16) merged` edit if still unapplied).
3. **Codemap**: one line in `docs/CODEMAP/libraries.md` explorer section about the two watchers (generated file: use `/update-codemap`, do not hand-edit).
   - Depends on: Phase 2
   - Risk: Low

---

# Decisions for you

1. **Burst policy.** The refresh is a 200 ms trailing debounce (existing). A burst that never pauses 200 ms (a long agent run writing continuously) defers the update until it pauses; a build writing outside ignored dirs behaves the same. *Recommended:* keep the trailing debounce (PM rule: "settles once, shortly after the burst"). *Alternative:* add a 1 s max-wait so badges also update mid-burst (needs a small change in `git.schedule_refresh`, more refreshes under churn).
2. **Linux coverage.** `recursive = true` is a macOS/Windows feature in libuv. On Linux collapsed folders update only when expanded or on focus. *Recommended:* accept (you are on macOS; no platform code). *Alternative:* none cheap; per-directory watchers for the whole tree would add thousands of handles on big repos.
3. **Worktrees and submodules (`.git` is a file).** *Recommended:* not watched in this scope (matches the PM out-of-scope), logged at DEBUG.

---

# Testing Strategy

- Headless: new `test/libs/explorer/live_git_spec.lua`; run `make test TEST_FILE=test/libs/explorer/live_git_spec.lua`, then `make test-parallel` for the whole suite (currently 98 explorer tests plus the rest; all must stay green, fix any flake).
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua` (mixed stays about 470 to 500 us, hard threshold 2000 us); refresh cost on the finder bench repo as above.
- Manual (PM scenarios 1 to 10): `NVIM_APPNAME=BeastVim-explorer-live-git nvim <project>` with only the explorer; from a second terminal run `echo >> a.txt`, `touch c.txt`, `git add`, `git commit`, `git checkout -b x`, and a 40-file loop; watch badges update without focus; `:Beast log explorer` shows `git watcher started`, one `git refresh start/done` per burst, no repeating refreshes when idle (scenario 7), and `git watcher stopped` on close.
- Regression: focus, save and `BeastGitIndexChanged` refreshes still work (existing triggers untouched); open buffers plus external write still reload via `autoread`.

# Success Criteria

- [x] Explorer-only session, Neovim unfocused: edit, create, delete, `git add`, `git restore --staged`, `git commit`, `git checkout` each update badges within about a second
- [x] A file change inside a collapsed folder updates that folder's badge (macOS)
- [x] A 40-file burst gives one refresh; idle gives none; one change never causes a second refresh (the dirty-stat repo spec)
- [x] The explorer's `git status` leaves `.git/index` byte-for-byte and mtime unchanged
- [x] Writes inside git-ignored directories cause no refresh
- [x] Close stops all watchers, reopen restarts them; non-git folder creates none
- [x] Watch start failure logs WARN and the explorer works as before (focus/save refresh)
- [x] `bench-explorer` unchanged; full test suite green; no new lint

---

# Completed

2026-12-21. Phase 1 (read-only status), Phase 2 (directory-watcher refresh, `.git` watcher, recursive tree watcher, lifecycle, specs), Phase 3 (bench, tracker, codemap).

- `80f152d` refactor(test): extract the explorer recorder fixture for reuse (shared by `log_and_fs_spec` and `live_git_spec`)
- `206e781` fix(explorer): run git status read-only so it cannot rewrite the index
- `581ddb2` refactor(explorer): share the fs_event start between watchers
- `191df30` feat(explorer): refresh git markers when the directory watcher fires
- `96b3f45` feat(explorer): watch .git so add, commit and checkout refresh the markers
- `ef80f6a` feat(explorer): watch the tree root so edits in collapsed folders update the markers
- `f0a7109` fix(explorer): retry the git watcher after a failed start and guard a closed view (from code review; also adds the re-root, window-close, edit and delete specs)

Deviations from the spec: watcher keys are `<git-dir>` and `<tree>`; `start_git()` takes no argument; `git.lua` exports `is_ignored` and `resolve_root` (the node-based `git.resolve` cannot answer for paths in unscanned directories); the burst spec allows at most two refreshes (the filesystem may split a burst over two debounce windows); the "ignored directory" spec runs on macOS and Windows only.

Verification: `live_git_spec.lua` 16 tests, stable over 3 runs, and red without the feature (flag removed, `start_git` removed, ignore filter removed, `flush` hook removed); `make test-parallel` 2164 tests in 97 files green; `bench-explorer` mixed 501 us (baseline 469 to 500, render untouched); `git status --ignored` on a 30000-file repo with a stat-dirty file about 50 ms per refresh.
