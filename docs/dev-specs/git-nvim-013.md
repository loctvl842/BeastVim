---
name: git-nvim-013
description: Implementation plan for the git lib Neovim 0.13 upgrade - drop pre-0.13 shims, the buf autocmd key, and a shared notice helper (Toast plus Log)
generated: 2026-12-22
---

> PM Spec: [docs/pm-specs/git-nvim-013.md](../pm-specs/git-nvim-013.md)

# Summary

Four small phases and a docs phase for `lua/beast/libs/git/`, one worktree, one PR. Phase 1 removes feature-detection that cannot fail on 0.13, phase 2 renames the autocmd `buffer` key to `buf`, phase 3 replaces the 27 notice sites (14 direct `vim.notify` calls plus the `actions.lua` helper used by 13 sites) with one shared `notice` module that shows a Toast titled "Git" and, for failures, writes a `Log` entry. Phase 4 adds a diagnostic log to the lib (PM Change 4). Phase 5 updates the codemap and the 0.13 tracker row. P4 (shared git watcher) is a split-out and not part of this spec.

---

# Context

## Problem

The lib still branches on `vim.text` and `vim.uv` existing (always true on 0.13), registers three autocmds with the deprecated `buffer` key, and reports 27 user-visible messages through `vim.notify` with per-site prefixes. `vim.notify` is overridden by the notify lib (`lua/beast/libs/notify/init.lua:27`), so these are floating notices from a different stack than Toast, and failures are never logged. The project rule is Toast for notices and `Log` for diagnostics.

### Solution

After the change the lib calls `vim.text.diff` and `vim.uv` directly, its three autocmds use `buf`, and every message goes through one module, `git/notice.lua`, which owns the title, the wording rule and the logger. No behavior change except the notices' look.

---

# Research

### Repo Search
- Searched for: `vim.notify`, `Toast(`, `Log.get`, `buffer =`, `vim.uv or vim.loop`, `vim.diff`, `backend` across `lua/beast/libs/git`, `test/libs/git`, `scripts/bench-git*.lua`, `lua/beast/libs/view`, `lua/beast/libs/explorer`.
- Found:
  - `diff.backend` is read by `health.lua:37`, `scripts/bench-git.lua:68,108` (so it stays as a constant).
  - The identical shim exists in `lua/beast/libs/view/diff.lua:16-18` (shared renderer, other lib: out of scope, noted for the view review).
  - Toast takes `string|string[]` and `"\n"` in the message works (`explorer/ops.lua:134,137` already do `msg .. "\n" .. detail`), `opts.title`, and a `vim.log.levels` number as level (`toast/init.lua:56-67`, `toast/record.lua:48-55`). Identical toasts merge with an `xN` badge (`toast/record.lua:67`), which matches the PM spec.
  - `Log.get(name)` must be called on the main thread at module top (`lua/beast/log/init.lua:206-208`); entries are `log.<level>(short constant message, flat context table)` (`DEVELOPMENT.md` logging convention); never `return log.warn(...)`.
  - The test helper stubs `Log` globally (`test/helper.lua:30-52`) but not `Toast`; explorer tests record both (`test/libs/explorer/fixture.lua`). No git test references `vim.notify`.
  - No stylua, luacheck or selene config in the repo root; lint here means the language server (`.luarc.json`, commit `6302a3f`), so the verification gate is tests, benches and a diagnostics check of the touched files.
- Reuse opportunity: Yes - reuse the explorer fixture's recorder pattern for the new notice test; reuse `Toast` and `Log` as they are.

### Built-in / Existing Lib Check
- Checked: `vim.text.diff`, `vim.uv`, `nvim_create_autocmd` `buf` key (probe on 0.13.0: both keys work and neither warns, `proposals/git.md` P1), `Toast`, `Log`.
- Found: all present. The 3-line blame notice is supported by Toast's string with `"\n"` (verified in phase 3 end to end).
- Decision: **Use** the built-ins and **Reuse** Toast and Log. **Build** one small module, `git/notice.lua`, because 27 sites would otherwise each repeat the title and logging rule (refactor first, no duplication). `actions.lua` already has a local `notify` helper of that kind; it moves out and is shared.

---

# Architecture Changes

- `lua/beast/libs/git/diff.lua` - modified: use `vim.text.diff` directly; keep `M.backend` as a constant string.
- `lua/beast/libs/git/init.lua` - modified: `vim.uv`; notices via `notice`; remove nothing else.
- `lua/beast/libs/git/repo.lua` - modified: `vim.uv`.
- `lua/beast/libs/git/preview.lua` - modified: `buf` key; notices via `notice`.
- `lua/beast/libs/git/blame_view.lua` - modified: `buf` key; notices via `notice`.
- `lua/beast/libs/git/notice.lua` - new: the shared notice helper.
- `lua/beast/libs/git/actions.lua` - modified: its local `notify` helper replaced by `notice`.
- `lua/beast/libs/git/blame.lua` - modified: parse-error notice via `notice`.
- `test/libs/git/notice_spec.lua` - new: records Toast and Log calls and checks wording, level, title, log entry and merge-friendly identical text.
- `lua/beast/libs/git/repo.lua`, `init.lua`, `diff.lua`, `actions.lua`, `blame.lua`, `blame_view.lua` - modified (phase 4): diagnostic log entries; each module takes `local log = Log.get("git")` at the top.
- `docs/CODEMAP/libraries.md` - modified: git tree gets `notice.lua`.
- `nvim-0.13/TRACKER.md` - modified: git row.

## Implementation Phases

## Phase 1: Remove older-Neovim leftovers - PM Change 1 (P2)

1. **Use `vim.text.diff` directly** (File: `lua/beast/libs/git/diff.lua:18-22,28`)
   - Action: `local diff_fn = vim.text.diff`; set `M.backend = "vim.text.diff"` as a plain constant (read by `health.lua:37` and `scripts/bench-git.lua:68,108`); delete the `---@diagnostic disable-next-line: deprecated` line, the `(vim.text and ...) or vim.diff` expression and the `if not diff_fn then return {} end` guard (keep the `pcall` around the call).
   - Why: the fallback cannot trigger on 0.13.
   - Depends on: None
   - Risk: Low
2. **Use `vim.uv` directly** (Files: `lua/beast/libs/git/init.lua:25`, `lua/beast/libs/git/repo.lua:12`)
   - Action: `local uv = vim.uv`.
   - Why: `vim.uv` has existed since 0.10; the `vim.loop` branch is dead.
   - Depends on: None
   - Risk: Low
3. **Commit** `refactor(git): use vim.text.diff and vim.uv directly`.
   - Verify: `make test TEST_FILE=test/libs/git` (55 pass), `nvim --clean --headless -l scripts/bench-git.lua` (20k at or under 17.46 ms, status PASS), `:checkhealth beast.libs.git` shows `backend: vim.text.diff`.

## Phase 2: Autocmd `buf` key - PM Change 2 (P1)

1. **Rename the key at three autocmds** (Files: `lua/beast/libs/git/preview.lua:357,369`, `lua/beast/libs/git/blame_view.lua:278`)
   - Action: `buffer =` to `buf =` inside the `nvim_create_autocmd` option tables only. Leave every `vim.keymap.set(..., { buffer = ... })` (`preview.lua:351-352`, `blame_view.lua:214,219,243`) alone: that is a different API.
   - Why: `buffer` is deprecated in 0.13 (`deprecated.txt`); `buf` is the name going forward.
   - Depends on: Phase 1 (nothing technical, keeps commits ordered)
   - Risk: Low
2. **Commit** `refactor(git): use the buf key for autocmds`.
   - Verify: tests pass; E2E in a tmux Neovim on a repo with a changed file (`NVIM_APPNAME=BeastVim-git-nvim-013`): open the hunk preview and move the cursor, it closes; open it and `:enew`/switch buffer, it closes; open the blame side window and `:bwipeout` the source buffer, the side window closes.

## Phase 3: Toast and Log through one notice module - PM Change 3 (P3)

1. **Create the helper** (File: `lua/beast/libs/git/notice.lua`, new)
   - Action: module with `local log = Log.get("git")` at the top and four functions: `info(msg)`, `warn(msg)`, `error(msg)` calling `Toast(msg, vim.log.levels.X, { title = "Git" })`, and `fail(level, msg, ctx)` which does the same Toast and then `log.<level>(<short constant phrase>, ctx)` as a plain statement (no `return log...`). `msg` is already capitalized and prefix-free. Allow an optional `title` override for the blame result.
   - Why: one place for title, wording and logging (27 sites).
   - Depends on: None
   - Risk: Low
2. **Replace the sites** (Files: `actions.lua`, `blame.lua`, `blame_view.lua`, `init.lua`, `preview.lua`)
   - Action: drop `actions.lua`'s local `notify` (`:26-28`) and call `notice` instead. Mapping (level preserved, prefix removed, first letter capitalized):
     - info: no hunk under cursor, no staged hunk under cursor, no hunks in selection (`actions.lua:131,145,206,252,278`), untracked or unresolved file (`init.lua:515`), blame toggle on and off (`init.lua:550,553`), the three preview selection notices (`preview.lua:548,563,581`, title now "Git").
     - warn: buffer not attached (`actions.lua:118,141,202,248,274`, `init.lua:511`, `blame_view.lua:322`), not in a git repo (`blame_view.lua:146`), no blame for line N (`init.lua:528`).
     - failures via `fail` (Toast plus log): intent-to-add failed and path data missing (`actions.lua:60,65`, error), stage, unstage and stage range failed (`actions.lua:160,177,260`, error, ctx `{ err = err, file = <buffer name> }`), blame parse error (`blame.lua:248`, warn, ctx `{ err = tostring(blame) }`), blame failed (`blame_view.lua:157`, warn), `git show` failed (`blame_view.lua:190`, warn, ctx `{ err = result.stderr, sha = sha }`).
     - blame result (`init.lua:538`): stays on `vim.notify` with its title. Outcome of the Toast check: `toast/config.lua` `normalize_message` replaces newlines with a space, so a Toast cannot show the three lines. The PM spec allows this fallback. `notice.info` therefore has no title override.
   - Why: PM Change 3 and scenarios 1 to 7.
   - Depends on: Step 1
   - Risk: Medium (largest visible change; many sites, wording)
3. **Notice test** (File: `test/libs/git/notice_spec.lua`, new)
   - Action: stub `Toast` and the `Log` logger in the child with the explorer fixture's recorder pattern; assert for a few representative paths (unattached buffer stage, no hunk under cursor, a failing `git apply`) the Toast message, level, `opts.title == "Git"`, that failures also record a log entry with the reason in the context, and that info notices record no log entry.
   - Why: scenarios 1, 2 and the log rule are otherwise only manually checked.
   - Depends on: Step 2
   - Risk: Low
4. **Commit(s)** `refactor(git): add a shared notice helper`, `feat(git): show notices as toasts and log failures`, `test(git): cover the notices`.
   - Verify: tests (55 plus the new ones), blame bench at or under 9.3 ms. E2E in tmux for PM scenarios 1 to 7: stage with nothing under the cursor (twice, check the `x2` badge), force a stage failure (hold the index lock with `touch .git/index.lock`), blame a committed line and check three lines under "Git blame (line N)" render in Toast, blame an untracked file, toggle current-line blame, open the preview with a selection that has no hunk, break `git show` in the blame side window; check each failure left an entry in the log (see the logging section of `DEVELOPMENT.md`). If Toast cannot render the three-line blame notice, keep that one on its old path and say so in the PR (PM spec rule).

## Phase 4: Diagnostic log - PM Change 4

Convention (`DEVELOPMENT.md` logging section): short constant message, flat context with the shared key names (`err`, `code`, `path`, `buf`, `n`), whole errors, levels ERROR = swallowed failure, WARN = degraded, INFO = once per user action, DEBUG = inputs and decisions; never in hot paths (`on_lines`, debounced recompute, cursor-move blame, signs), never inside a loop, plain statement calls (no `return log...`), logger taken once at module top.

1. **Add the logger and entries** (Files below)
   - `repo.lua`: DEBUG `repo resolved` `{ buf, path = toplevel }`; DEBUG `not a repo` `{ buf, code }` (also for a file outside the work tree); DEBUG `git show failed` `{ code, path = relpath, err = stderr }` in `get_base` and `get_head` (normal for new files, so DEBUG); DEBUG `no index entry` `{ path }` when `get_path_data` returns nil. Log inside the `vim.schedule` part, not the fast `vim.system` callback.
   - `init.lua`: DEBUG `attach skipped` `{ buf, why = "ineligible" }`, DEBUG `attached` `{ buf, path }`, DEBUG `detached` `{ buf }`, ERROR `buffer subscribe failed` `{ buf }` where `nvim_buf_attach` returns false (`init.lua:317-340`), DEBUG `refetch on focus` `{ n = <attached buffers> }` once per `FocusGained`.
   - `diff.lua`: ERROR `diff failed` `{ err }` where the `pcall` fails (today it silently returns `{}`).
   - `actions.lua`: INFO `hunk staged`, `hunk unstaged`, `hunk reset` `{ buf, path, n }` on success (once per action, not per hunk in a loop; range actions log the count).
   - `blame.lua`: DEBUG `blame exited non-zero` `{ code, err, path }` (DEBUG, not WARN: untracked and new files make it normal and current-line blame runs on cursor moves; Log collapses repeats).
   - `blame_view.lua`: INFO `blame view opened` `{ buf }`.
   - Do not log in `current_line_blame.lua`, `signs.lua`, `hunks.lua`, `preview.lua` rendering or `on_lines`/recompute (hot paths).
   - Why: PM Change 4 and scenario 8; the log is for diagnosing wrong behavior.
   - Depends on: Phase 3 (the failure entries from `notice.fail` already exist)
   - Risk: Low (no behavior change); watch for logging inside fast event callbacks and in loops
2. **Extend the test** (File: `test/libs/git/notice_spec.lua`)
   - Action: with the recording logger, assert one INFO `hunk staged` entry with `n` after a stage, a DEBUG `not a repo` entry for a file outside a repo, an ERROR `diff failed` when the diff call is forced to throw, and no log entries after a burst of text edits (hot path stays silent).
   - Depends on: Step 1
   - Risk: Low
3. **Commit** `feat(git): log lifecycle, git failures and actions`, `test(git): cover the diagnostic log`.
   - Verify: tests; bench-git and bench-git-blame unchanged with `BEAST_LOG=*=debug` and with `BEAST_LOG=*=off` (no logging cost on hot paths); E2E: set the log to debug, open a tracked file, an untracked file and a file outside a repo, stage a hunk, read the log and confirm PM scenario 8.

## Phase 5: Docs and tracker - PM Change 5

1. **Codemap** (File: `docs/CODEMAP/libraries.md`, git section)
   - Action: add `notice.lua` to the file tree with one line; update the "Last updated" is done by `/update-codemap`, not by hand.
   - Depends on: Phase 3
   - Risk: Low
2. **Tracker row** (File: `nvim-0.13/TRACKER.md`, git row)
   - Action: Status `in progress`; Scopes `git-nvim-013 (#PR)`, `git-shared-watcher (planned, P4, issue #21)`; Notes: deferred or dropped with reasons (string-form `nvim_buf_set_lines`, blame process kill, interrupted `:wait()`, `winpinned` for blame, `autoread` needs nothing here, `getcwd()` follow-up closed for git, `repo.get_username` runs without `-C`) and two leads for other rows: the `review` lib relies on `autoread` (`review/session.lua:240-244`), and `view/diff.lua:16-18` has the same `vim.diff` shim.
   - Why: the tracker ships with the PR (protected main).
   - Depends on: PR number (fill after the PR opens)
   - Risk: Low
3. **Commit** `docs(nvim-0.13): record the git review in the tracker`. Never edit CHANGELOG files.

---

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/git` after every phase (55 baseline plus the new notice spec).
- Bench: `nvim --clean --headless -l scripts/bench-git.lua` after phase 1 (baseline 20k lines 17.46 ms, 1k 0.27 ms, 5k 2.37 ms) and `scripts/bench-git-blame.lua` after phase 3 (baseline 7.76 to 9.27 ms).
- Diagnostics: no new language-server diagnostics in the touched files (`.luarc.json` is the project's lint).
- Manual: the PM spec scenarios 1 to 8, in tmux with a git repo and `NVIM_APPNAME=BeastVim-git-nvim-013` (per the repo's tmux rule for nvim UI work). Check the notice layout pixel by pixel against other Toasts (title, level icon, `xN` badge).

# Success Criteria

- [ ] 55 existing git tests plus the new notice tests pass on 0.13.
- [ ] Diff and blame benches at or under baseline.
- [ ] `vim.text.diff` and `vim.uv` are used directly; `health.lua` and the bench still read `diff.backend`.
- [ ] The three autocmds use `buf`; preview and blame window still close when expected.
- [ ] Every notice in PM scenarios 1 to 7 is a Toast titled Git (blame: "Git blame (line N)") with the right level and wording; repeats merge.
- [ ] Each failure leaves a log entry with the reason; success notices are Toasts only.
- [ ] The diagnostic log entries of phase 4 exist, use the project's key names, and nothing logs per keystroke, cursor move or redraw (benches unchanged with logging on and off).
- [ ] No `vim.notify` left under `lua/beast/libs/git/` except the three-line blame result (Toast joins lines).
- [ ] The tracker row is updated in the same PR; no CHANGELOG edits.

---

# Completed

2026-12-22. Phases 1 to 5 done: shims removed, `buf` autocmd key, shared `notice` module (Toast and Log), diagnostic log, tracker row. Extra, outside the spec: `BlameView:close` called a nil `View.close` since commit a91dd1a (the blame side window never closed cleanly); fixed with a regression test.

- `ad5cd0b` docs(git): add the nvim 0.13 upgrade specs
- `04536b0` refactor(git): use vim.text.diff and vim.uv directly
- `9a9973d` refactor(git): use the buf key for autocmds
- `724713a` fix(git): close the blame view through the View instance method
- `82746c4` refactor(git): add a shared notice helper
- `5508444` feat(git): show notices as toasts and log failures
- `b546276` test(git): cover the notices
- `f0d0e71` test(git): stub Log and Toast in the git benches
- `9a8fa64` feat(git): log lifecycle, git failures and actions
- `9c4dcfe` test(git): cover the diagnostic log
- `def12ee` refactor(git): follow the log key names and share the not-a-repo entry
- `b4a0fbe` fix(git): keep the three-line blame result on the notify stack
- `6038e24` docs(git): record that Toast cannot show the three-line blame result
- `e9fc4e4` docs(nvim-0.13): record the git review in the tracker

Verification: 67 git tests pass (55 at baseline, 12 new). Diff bench 20k lines about 20 ms, same as baseline measured on the same machine at the same commit (the machine drifted from the 17.5 ms first reading). Blame bench is about 1.5 ms slower on the `init.lua` fixture only because the branch's own commits lengthen that file's history; on an untouched file (`hunks.lua`) the branch and the baseline commit are equal (8.3 vs 8.1 ms). The benches stub `Log` and `Toast`, so they do not measure logging; hot paths do not log (a test asserts 20 buffer edits write no entry). E2E in tmux (`NVIM_APPNAME=BeastVim-git-nvim-013`, log at debug): no-hunk notice, forced stage failure (index lock) shows a Toast and writes an ERROR entry, hunk staged INFO entry, repo resolved / attached DEBUG entries, untracked-file and blame-toggle notices, hunk preview and blame window close correctly. Not exercised by hand: the preview no-hunk selection notices and the `git show` failure in the blame window (covered by the code path only).
