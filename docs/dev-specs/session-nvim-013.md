---
name: session-nvim-013
description: Skip trivial saves that would clobber a richer session, restore the explorer after :restart from a restart-only sidecar, and fix the stale identity wording in session-init
generated: 2026-12-16
---

> PM Spec: [docs/pm-specs/session-nvim-013.md](../pm-specs/session-nvim-013.md)

# Summary

Three small changes to `lua/beast/libs/session/init.lua`. A save is skipped when no session was loaded in this run, the layout is trivial, and a saved session already exists. On `:restart` the lib writes a separate restart-only sidecar (explorer + visibility) and the new process restores it on `SessionLoadPost`, so the project's persistent session is never used for a restart. The stale `getcwd()` wording in `session-init.md` is corrected.

PM decisions D1 and D2 were not answered explicitly in the review, so the recommended options are used: D1 = one tab, one window, at most one file; D2 = reopen the explorer from saved state.

---

# Context

## Problem

Nvim 0.13 `:restart` restores tabs, splits and buffers itself, but the explorer is a synthetic buffer that `mksession` cannot rebuild, so it vanishes. Our `VimLeavePre` save also runs on restart and (a) closes the explorer window, (b) overwrites the project's persistent session with whatever the layout is, even a one-file layout. The existing sidecar cannot serve restart: it belongs to the persistent session, which may be an older, richer layout with different explorer state.

### Solution

`save()` gains a skip guard. A new restart sidecar (`<state>/sessions/<encoded project>.restart.json`, one file holding explorer snapshot and visibility flags) is written when `v:exitreason == "restart"` and consumed (read, then deleted) by the new process when `v:startreason == "restart"` after nvim has re-sourced its own session. The persistent save and sidecars are unchanged otherwise.

### Measured facts (nvim 0.13, tmux, `--clean` with logging autocmds)

- Old process: `ExitPre` then `VimLeavePre`, both with `v:exitreason == "restart"`; window layout still intact.
- New process: `init`, then `VimEnter`, then `SessionLoadPost` (fires twice), then `UIEnter`. `v:startreason == "restart"` from init on. So the layout is restored AFTER `VimEnter`.
- Our lib registers at a deferred `VimEnter`, so it may set up before or after `SessionLoadPost`. Handle both orders (Phase 2 step 3).

---

# Research

### Repo Search
- Searched for: `startreason`, `exitreason`, `restart`, `mksession`, `SessionLoadPost`, `restore = true`, existing session tests.
- Found: no use of `startreason`/`exitreason` anywhere. `explorer.open(dir, { restore = true })` already exists for exact-root restore. `restore_explorer_state` and `restore_visibility_state` already do the restoring from a sidecar path. No `test/libs/session/` exists. `test/libs/finder/session_spec.lua` is an unrelated finder session.
- Reuse opportunity: Yes. Reuse `capture_explorer_state`, `restore_explorer_state`, `restore_visibility_state`, `Util.root()` identity and `explorer.open({restore=true})`.

### Built-in / Existing Lib Check
- Checked: `v:startreason`, `v:exitreason`, `SessionLoadPost`, `:restart` docs (`gui.txt`), `vim.v.*`.
- Found: all needed signals exist natively. The ordering was measured, not assumed.
- Decision: **Use** native signals, **Reuse** existing restore functions, **Build** only the skip guard and the restart sidecar path helper.

---

# Architecture Changes

- `lua/beast/libs/session/init.lua` (modify): skip guard, `loaded` flag, restart sidecar write and restore.
- `test/libs/session/session_spec.lua` (new): skip-guard behavior in a child Nvim.
- `lua/beast/init.lua` (modify): single `packer.lazy` registration, key registered in `setup`, no eager restart handler (see Phase 3).
- `docs/dev-specs/session-init.md` (modify): replace the `getcwd()` identity claim with `Util.root()`.
- `docs/CODEMAP/libraries.md` (modify, only if it describes session save rules): one line. Regenerate via `/update-codemap`, not by hand.

## Implementation Phases

## Phase 1: Skip guard - never clobber a richer session
1. **Track loaded state** (File: `lua/beast/libs/session/init.lua`)
   - Action: module-local `loaded = false`; `M.load()` sets it to true when it actually sources a file.
   - Why: PM rule "loading a session counts as having a session".
   - Depends on: None. Risk: Low.
2. **Add `is_trivial()`** (File: `lua/beast/libs/session/init.lua`)
   - Action: true when `#vim.api.nvim_list_tabpages() == 1`, and the number of non-floating windows whose buffer is a real file (`buftype == ""`, named; explorer window excluded) is at most 1, and listed real buffers are at most 1.
   - Why: D1. Evaluated BEFORE `capture_explorer_state()` closes the explorer.
   - Depends on: None. Risk: Low.
3. **Guard `save()`** (File: `lua/beast/libs/session/init.lua`)
   - Action: after `has_real_buffer()` and target resolution, `if not loaded and is_trivial() and vim.uv.fs_stat(target) then return end`.
   - Why: scenarios 3-6. First visit (no file yet) still saves.
   - Depends on: steps 1-2. Risk: Medium (a wrong guard means silently never saving; covered by tests).
4. **Test** (File: `test/libs/session/session_spec.lua`)
   - Action: child Nvim with `dir` set to a temp dir. Cases: first visit saves; trivial after existing session does not change the file; trivial after `load()` saves; rich layout saves; explorer open + one file counts as trivial.
   - Depends on: step 3. Risk: Low.

## Phase 2: Restart restores the explorer
1. **Restart sidecar path** (File: `lua/beast/libs/session/init.lua`)
   - Action: `restart_sidecar_path()` = `Config.dir .. encode(project_dir()) .. ".restart.json"`. One file with `{ explorer = <snapshot|nil>, visibility = {hidden, gitignored} }`.
   - Why: restart state must not mix with the persistent session's sidecars.
   - Depends on: None. Risk: Low.
2. **Write on restart** (File: `lua/beast/libs/session/init.lua`)
   - Action: in the `VimLeavePre` callback, if `vim.v.exitreason == "restart"`, capture the explorer snapshot (closing it as today) and write the restart sidecar BEFORE the normal save rules run. The persistent save then follows its own rules (guard from Phase 1) but must not capture the explorer a second time (reuse the snapshot; refactor `save()` to take an optional precomputed snapshot).
   - Why: capture closes the explorer, so it can only be captured once.
   - Depends on: Phase 1, step 1 here. Risk: Medium.
3. **Restore after layout** (File: `lua/beast/libs/session/init.lua`)
   - Action: `M.setup()` (now idempotent: first call wins) registers, when `v:startreason == "restart"`, a one-shot **nested** `SessionLoadPost` autocmd that calls `M.restore_restart()` (reads the restart sidecar, restores visibility and the explorer, deletes the sidecar). The caller must not defer setup on a restart: measured order is `VimEnter` then `SessionLoadPost`, so setup has to run at (non-deferred) `VimEnter`.
   - Why `nested`: the restore moves focus, and the explorer hides or shows the cursor from `WinEnter`/`WinLeave`. An autocmd that is not nested does not trigger other autocmds, so the cursor stayed hidden after a restart with focus in the file window (found in e2e: tmux `cursor_flag` stayed 0).
   - Depends on: step 2. Risk: Medium (startup ordering; covered by tmux e2e, not headless specs).
4. **Stale sidecar cleanup** (File: `lua/beast/libs/session/init.lua`)
   - Action: on a normal start (`startreason ~= "restart"`), delete a leftover restart sidecar for the project.
   - Why: a crash during restart would otherwise leak old state into a later restart.
   - Depends on: step 1. Risk: Low.

## Phase 3: Wiring and startup cost
1. **One registration** (File: `lua/beast/init.lua`)
   - Action: a single `packer.lazy("beast.libs.session", ...)` with `event = { name = "VimEnter", defer = vim.v.startreason ~= "restart" }`; the `<leader>s` key (`Key.set`, `once`) is registered inside `setup` when a session exists. The starter hint "press <leader>s to load last session" is dropped, because it forced `exists()` (and a `require` of the lib) onto the startup path; `beast/init.lua` no longer requires the lib eagerly. Removes the three separate registrations (VimEnter, keys, restart handler), each of which had its own `loaded` guard and could run `setup` again.
   - Why: setup runs once; `beast/init.lua` no longer knows about `:restart`.
   - Depends on: Phase 2. Risk: Medium.
2. **Branch from `.git/HEAD`** (File: `lua/beast/libs/session/init.lua`)
   - Action: replace `git branch --show-current` with reading `.git/HEAD` (follows the `gitdir:` pointer when `.git` is a file, so linked worktrees work; detached HEAD gives no branch).
   - Why: `exists()` decides whether to register `<leader>s`; the spawn cost about 8 ms. Now a small file read.
   - Depends on: None. Risk: Low (specs: linked worktree, detached HEAD).

## Phase 4: Docs
1. **Fix identity wording** (File: `docs/dev-specs/session-init.md`)
   - Action: replace the Research claim that identity must be `getcwd()` with: identity is the project root from `Util.root()` (falls back to `getcwd()`), and add the date.
   - Why: PM spec success criterion.
   - Depends on: None. Risk: Low.

---

# Risks

- **Setup order vs `SessionLoadPost`** (Phase 2 step 3). Measured: a deferred setup runs after `SessionLoadPost`, so on a restart setup is not deferred.
- **Cursor stays hidden** if the restore handler is not `nested` (see step 3). Verify with `tmux display -p '#{cursor_flag}'` after `:restart`, once with focus in the file window and once in the explorer.
- **Explorer needs a source window.** Restoring before the main windows exist could root it wrongly; `restore_explorer_state` is only called after `SessionLoadPost`.

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/session/session_spec.lua` (Phase 1 cases above). `make test-parallel` before merge.
- Bench: none (not a hot path; `VimLeavePre` and one `SessionLoadPost` only).
- Manual in tmux (`NVIM_APPNAME=BeastVim nvim`, scratch git repo):
  - PM scenario 1: explorer open, expand `sub`, `:restart`, explorer back with `sub` expanded and same focus.
  - Scenario 2: `:restart` with no explorer, none appears.
  - Scenario 3: save a rich session, quit; reopen with one file, quit; `<leader>s` restores the rich layout.
  - Scenarios 4, 5, 6 as written in the PM spec.
  - Also check `ZR` and a failed restart (kill during restart) leaves no stale `.restart.json`.

# Success Criteria

- [ ] After `:restart` with the explorer open and a folder expanded, the explorer is open with that folder expanded and the same focus.
- [ ] After `:restart` with no explorer, none appears.
- [ ] Quitting after a one-file visit (no load) leaves the previous saved session intact.
- [ ] Quitting after loading a session saves the new layout.
- [ ] A first visit to a project still saves.
- [ ] `docs/dev-specs/session-init.md` names the project root as identity.
- [ ] `make test-parallel` is green and no `.restart.json` remains after a restart completes.
