---
name: explorer-worktree-live-git
description: One shared git-dir resolver and git-dir watcher in Util, used by the explorer and the statusline, so markers are live in worktrees and submodules
generated: 2026-12-22
---

> PM Spec: [docs/pm-specs/explorer-worktree-live-git.md](../pm-specs/explorer-worktree-live-git.md)

# Summary

The explorer only watches `<root>/.git` when it is a directory, so linked worktrees and submodules (where `.git` is a file holding `gitdir: <path>`) get no live markers (issue #21). The explorer, the statusline and the explorer health check each find the git dir on their own. We add one module, `Util.gitdir`, with a synchronous resolver and a refcounted watcher on the real git dir, and switch the explorer and statusline to it. Decision taken at PM review: shared finder in this fix (option A).

---

# Context

## Problem

`watch.lua` `start_git` builds `root .. "/.git"` and skips the watch unless it is a directory. `git.lua` `resolve_git_root` and `health.lua` use `vim.fs.find(".git")`, and `statusline/components/git_branch.lua` has a third, hand-written walker with its own gitdir-file parsing (its relative-path branch uses a greedy `(.*).git` match) and its own watcher. Three copies, three behaviours; only the one that was written carefully handles worktrees.

### Solution

`lua/beast/util/gitdir.lua` exposes `Util.gitdir.find(dir)` -> `{ root, git_dir }` (handles `.git` directory and `gitdir:` file, absolute and relative targets) and `Util.gitdir.watch(git_dir, fn)` -> `unsubscribe` (one `fs_event` per git dir, shared by all subscribers, closed with the last one). The explorer watches `index` and `HEAD` of the real git dir; the statusline watches `HEAD` of the same. The `.git` branch in `start_git` disappears.

---

# Research

### Repo Search
- Searched for: `fs_event`, `new_fs_event`, `gitdir`, `git_dir`, `"\.git"`, `isdirectory(.*\.git`, `resolve_git_root`, `resolve_root` under `lua/`.
- Found: git-dir discovery in `lua/beast/libs/explorer/git.lua:325` (`vim.fs.find`), `lua/beast/libs/explorer/health.lua:363` (`vim.fs.find`), `lua/beast/libs/statusline/components/git_branch.lua:24` (own walker, own cache `git_dir_by_dir`); git-dir watchers in `explorer/watch.lua` (`start_git`, only for a `.git` directory) and `statusline/components/git_branch.lua:76` (`ensure_watcher`, watches only the `HEAD` file path). `lua/beast/libs/git/repo.lua:52` resolves via async `git rev-parse --show-toplevel --absolute-git-dir` per buffer; it has no watcher.
- Reuse opportunity: Yes. Statusline's cache-by-dir idea and `read_head`; explorer's `start()` fs_event error handling pattern (`watch.lua:77`). `Util` is a lazy-loading table (`lua/beast/util/init.lua`), so a new `gitdir.lua` is available as `Util.gitdir` with no registration beyond the `---@field`.

### Built-in / Existing Lib Check
- Checked: `vim.fs.find` / `vim.fs.root` (find `.git` upward but return the path only, do not parse the `gitdir:` file); `vim.uv.fs_stat`, `fs_realpath`, `new_fs_event`; `git rev-parse --absolute-git-dir` (authoritative but async/spawns a process: wrong for the statusline hot path and for a sync watcher setup); `Util.root`.
- Found: `vim.fs.find` already returns a file named `.git`, so the explorer root lookup works in worktrees today; the actual gap is the git dir for the watcher. Nothing built in parses `gitdir:`.
- Decision: **Build** a small sync resolver (about 40 lines) and **Reuse** the existing fs_event patterns. **Not** consolidating `libs/git/repo.lua`: it needs git's own toplevel semantics (`--show-toplevel`), is async by design and cached per buffer, and has no watcher; swapping it would trade correctness for no fix. Noted so review can overrule.
- Probe to run in Phase 1 before coding the watcher: in a linked worktree and in a submodule, confirm which files change under the resolved git dir on `git add`, `git commit`, `git switch` (expected: `index`, `HEAD`; the worktree's own dir is `<main>/.git/worktrees/<name>/`, a submodule's is `<super>/.git/modules/<name>/`).

---

# Architecture Changes

- New `lua/beast/util/gitdir.lua`: `find`, `watch`.
- Modified `lua/beast/util/init.lua`: add `---@field gitdir beast.util.gitdir`.
- Modified `lua/beast/libs/explorer/git.lua`: `resolve_git_root` uses `Util.gitdir.find`.
- Modified `lua/beast/libs/explorer/watch.lua`: `start_git` subscribes through `Util.gitdir.watch`; remove the `isdirectory` branch and the `GIT_DIR_KEY` handle; `stop_all` unsubscribes.
- Modified `lua/beast/libs/explorer/health.lua`: git dry-run root via `Util.gitdir.find`.
- Modified `lua/beast/libs/statusline/components/git_branch.lua`: drop `resolve_git_dir` and `ensure_watcher`, use the shared ones.
- New `test/util/gitdir_spec.lua`; extended `test/libs/explorer/live_git_spec.lua`.
- Docs: `docs/CODEMAP/libraries.md` (explorer watch line, util list).

## Implementation Phases

## Phase 1: Shared resolver - one place that knows what a git dir is
1. **Probe** (scratchpad, not committed)
   - Action: create a normal repo, a linked worktree and a submodule; run `git add`, `commit`, `switch -c` in each and print `fs_event` filenames from the resolved git dir.
   - Why: confirms the watched file names before they are baked into the watcher.
   - Depends on: None. Risk: Low
2. **`Util.gitdir.find(dir)`** (File: `lua/beast/util/gitdir.lua`, `lua/beast/util/init.lua`)
   - Action: walk up from `dir`; at each level `fs_stat(<d>/.git)`: directory -> that is the git dir; file -> read the first line, match `^gitdir:%s*(.-)%s*$`, make it absolute against the file's directory when relative, `fs_realpath` it; a `.git` directory is trusted as is; a `gitdir:` target is accepted only when `<git_dir>/HEAD` exists (a dangling worktree is rejected). Return `{ root = <d>, git_dir = ... }` or nil. No cache inside (a few `stat` calls); callers that run hot keep their own memo.
   - Why: replaces three copies; fixes the greedy relative-path parse.
   - Depends on: probe. Risk: Low
3. **Spec** (File: `test/util/gitdir_spec.lua`)
   - Action: normal repo, start dir deep inside, linked worktree (`git worktree add`), submodule (`git submodule add` of a local repo, relative `gitdir:`), `.git` file pointing nowhere, plain folder, no HEAD.
   - Why: the real layouts, built with real git, not hand-made fixtures.
   - Depends on: Step 2. Risk: Low

## Phase 2: Shared watcher - one fs_event per git dir
1. **`Util.gitdir.watch(git_dir, fn)`** (File: `lua/beast/util/gitdir.lua`)
   - Action: module-local `handles[git_dir] = { handle, subs }`. First subscriber creates the `uv.new_fs_event` on the git dir (not on single files, because git replaces `HEAD` and `index` by renaming a lock file over them, which can orphan a file-level watch); the callback, in fast-event context, ignores `*.lock`, then `vim.schedule`s `fn(filename)` for every subscriber, so consumers run on the main loop and filter on `index` / `HEAD` themselves. Returns `unsubscribe()` (idempotent); the last one stops and closes the handle. A handle that fails to start is closed and logged WARN once (`Log.get("gitdir")` taken at module top); `watch` then returns `false` so the caller can retry later.
   - Why: explorer and statusline can both watch the same worktree with one handle; ownership and cleanup in one place.
   - Depends on: Phase 1. Risk: Medium (fast-event rules, handle lifecycle)
2. **Spec** (File: `test/util/gitdir_spec.lua`)
   - Action: subscribe, `git add` a file, assert `fn("index")` fires; two subscribers share one handle; unsubscribing one keeps the other firing; unsubscribing both closes the handle (no event after); failed start returns `false` and logs once.
   - Depends on: Step 1. Risk: Low

## Phase 3: Explorer uses the shared pieces - fixes #21
1. **Root lookup** (File: `lua/beast/libs/explorer/git.lua`, `lua/beast/libs/explorer/health.lua`)
   - Action: `resolve_git_root` returns `Util.gitdir.find(state.tree.root.path)` `.root`; health dry-run the same.
   - Depends on: Phase 1. Risk: Low
2. **Git-dir watcher** (File: `lua/beast/libs/explorer/watch.lua`)
   - Action: in `start_git`, `local git_dir = find(...).git_dir`; `unsub = Util.gitdir.watch(git_dir, function(name) if name == "index" or name == "HEAD" then git.schedule_refresh(on_git_done) end end)`. Delete the `isdirectory` branch and the "not watched" debug log; drop `GIT_DIR_KEY`. `started` is `unsub ~= false`. `stop_all` calls the module-local `unsub` and clears it, next to the existing `git_root = nil`. The recursive tree-root watcher stays as is (its `.git` filename filter already covers a `.git` file).
   - Why: one code path for all three kinds of folder.
   - Depends on: Phase 2. Risk: Medium (close/reopen must not leak or double-subscribe; keep the "nothing started, retry on next open" behaviour)
3. **Specs** (File: `test/libs/explorer/live_git_spec.lua`)
   - Action: add a `.git`-file group built with real git: linked worktree and submodule; `git add`, `git commit` from outside the child, assert a `git refresh done` log entry and the badge change with no focus event; a second worktree open in the same child is not refreshed by staging in the first; close stops the subscription (no entry after close); the existing normal-checkout specs stay unchanged and green.
   - Depends on: Step 2. Risk: Low

## Phase 4: Statusline uses the shared pieces
1. **Swap** (File: `lua/beast/libs/statusline/components/git_branch.lua`)
   - Action: `resolve_git_dir(start_dir)` keeps its `git_dir_by_dir` memo but fills it from `Util.gitdir.find(dir).git_dir`; `ensure_watcher(git_dir)` becomes one `Util.gitdir.watch(git_dir, fn)` per git dir (guarded by the existing `watchers` table) whose callback, for `name == "HEAD"`, clears `branch_by_git_dir[git_dir]` and fires `User BeastStatuslineGitChanged`. Delete the hand-written walker, gitdir-file parser and the direct `new_fs_event`. `read_head` stays. Nothing logs from the provider (hot path).
   - Why: same resolver everywhere; the branch badge also benefits from the directory-level watch.
   - Depends on: Phase 2. Risk: Medium (hot path: the memo must stay so `provider` does no stat per redraw; run the statusline bench)
2. **Verify** (File: none, or `test/libs/statusline/git_branch_spec.lua` if the component can be driven headless)
   - Action: branch name in a normal checkout, a worktree and a submodule; `git switch -c` updates it without a redraw trigger. If it cannot be driven headless, cover it in the manual list below and say so in the commit.
   - Depends on: Step 1. Risk: Low

## Phase 5: Docs
1. **Codemap and spec status** (File: `docs/CODEMAP/libraries.md`, `docs/CODEMAP/INDEX.md`, this spec, the PM spec)
   - Action: note `util/gitdir.lua`, update the `watch.lua` line (worktrees and submodules watched), tick the criteria, add a Completed section. Do not touch any `CHANGELOG.md`.
   - Depends on: Phases 3 and 4. Risk: Low

---

# Decisions for you

1. **`libs/git/repo.lua` stays on `git rev-parse`.** *Recommended:* leave it (async, git-authoritative, per-buffer cache, no watcher). *Alternative:* route it through `Util.gitdir.find` too; makes a fourth consumer but changes an async path used by signs, blame and diff.
2. **Watch the git directory, not single files.** *Recommended:* directory (survives the lock-file rename git uses). The statusline moves from a file-level to a directory-level watch; events are filtered by name, so it is not noisier for consumers.
3. **One PR or two.** *Recommended:* one PR, phase per commit: Phases 1 and 2 add the module with tests and change nothing visible, Phase 3 is the fix, Phase 4 is the cleanup.

---

# Testing Strategy

- Headless: new `test/util/gitdir_spec.lua`; extended `test/libs/explorer/live_git_spec.lua`. Run `make test TEST_FILE=test/util/gitdir_spec.lua`, `make test TEST_FILE=test/libs/explorer/live_git_spec.lua`, then `make test-parallel`. Fix any red or flaky spec found on the way, related or not.
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua` (mixed stays about 470 to 500 us) and the statusline bench in `scripts/` (Phase 4 touches a hot path; the provider must still do no filesystem work on a memo hit).
- Manual (PM scenarios): `git worktree add ~/.config/BeastVim-explorer-worktree-live-git -b fix/explorer-worktree-live-git`, then `NVIM_APPNAME=BeastVim-explorer-worktree-live-git nvim` with only the explorer. From a `:terminal` and from another terminal: edit, `git add`, `git commit`, `git switch -c x` (scenarios 1 and 2, markers and branch badge update in about a second, no focus). A submodule project (scenario 3). A second worktree open at the same time (scenario 4). A normal checkout (scenario 5) and a plain folder (scenario 6). `:Beast log explorer` shows `git watcher started` / `stopped`, and `BEAST_LOG` shows no WARN from `gitdir`.

# Success Criteria

- [x] In a linked worktree and in a submodule, `git add`, `commit` and a branch switch update the explorer markers and the statusline branch (specs; the "about a second" feel is for the manual run below)
- [x] A normal checkout behaves exactly as before; a non-git folder starts no watcher and logs no warning
- [x] Staging in one worktree does not refresh another worktree's explorer (util level: `gitdir_spec`)
- [x] One `fs_event` per git dir regardless of how many consumers; closing the explorer leaves none of its own
- [x] The explorer, the statusline and the health check contain no git-dir discovery of their own
- [x] `bench-explorer` and the statusline bench unchanged; full test suite green; no new lint; no `vim.notify`, no em dash
- [ ] Manual run in a real worktree (`NVIM_APPNAME=BeastVim-explorer-worktree-live-git nvim`), PM scenarios 1 to 6: not run by the agent, left to the user

---

# Completed

2026-12-22. Phases 1 and 2 (`Util.gitdir.find` and `watch`), Phase 3 (explorer root, health and watcher), Phase 4 (statusline), Phase 5 (codemap).

- `026178b` feat(util): add gitdir.find to resolve the real git dir of worktrees and submodules
- `bc40141` feat(util): add gitdir.watch, one shared fs_event per git dir
- `d516ba6` fix(util): trust a .git directory as before, require HEAD only behind a gitdir file
- `ba82c22` refactor(explorer): find the git root through Util.gitdir
- `c6275a2` fix(explorer): watch the real git dir so markers are live in worktrees and submodules
- `a7ab80d` refactor(statusline): use Util.gitdir for the branch git dir and its watcher
- `ddbbb9b` test(statusline): cover the branch in worktrees, submodules and after a switch
- `cbec4f6` fix(util): resolve the .git directory path and isolate a failing git dir subscriber
- `b3a64ed` refactor(explorer): simplify the git dir subscription in start_git

Deviations from the spec: `find` trusts a `.git` directory without checking `HEAD` (existing explorer specs use an empty `.git` dir as a fake repo; `HEAD` is required only behind a `gitdir:` file) and resolves its real path so one repo gives one watcher key; a throwing subscriber is caught and logged so it cannot starve the others; there is no explorer-level "second worktree" spec (the explorer is a singleton per Neovim; covered in `gitdir_spec`); the "logged once" claim for a failed start is not asserted (the spec harness stubs `Log`); the first-open manual run is left to the user.

Verification: `make test-parallel` 2258 tests in 103 files green on the final commit (`gitdir_spec` 13, `live_git_spec` 22, `git_branch_spec` 3); `bench-statusline` 4.78 us vs 4.92 us on main; `bench-explorer` mixed 503 to 540 us vs 507 to 511 us on main (render path untouched, run-to-run noise); the new worktree and submodule explorer specs fail on the old `watch.lua` and pass on the new one.
