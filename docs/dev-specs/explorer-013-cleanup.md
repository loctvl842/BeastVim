---
name: explorer-013-cleanup
description: Explorer 0.13 cleanup, disable the builtin dir plugin, drop vim.loop and 0.12 fallbacks, rename the autocmd buffer key, use vim.fs.relpath
generated: 2026-12-18
---

> PM Spec: [docs/pm-specs/explorer-013-cleanup.md](../pm-specs/explorer-013-cleanup.md)

# Summary

Scope 1 of 6 of the explorer Neovim 0.13 upgrade (`nvim-0.13/proposals/explorer.md`, P1, P2, P3, P6). Behavior-preserving except that `nvim .` no longer opens the builtin directory listing next to the explorer. Four small phases: the `dir` plugin guard in `init.lua`, mechanical `vim.uv` and `buf =` edits, `vim.fs.relpath` at six inside-root checks (with tests), and the tracker row.

---

# Context

## Problem

0.13 added a builtin `dir` plugin (`runtime/plugin/dir.lua`) that turns any `:edit <folder>` into a `filetype=directory` listing. BeastVim only disables netrw (`init.lua:10-12`), so `nvim .` ends with the explorer plus a duplicate listing of the same folder in the main window (probe: `NVIM_APPNAME=BeastVim nvim --headless .` gives windows `beast-explorer` and `directory` with lines `cpdoc/ gitp/ linksub/`). Separately the explorer has 0.12-era leftovers: `local uv = vim.uv or vim.loop` in 7 files, one direct `vim.loop.hrtime()` (deprecated, `deprecated.txt:211`), `buffer =` in 3 `nvim_create_autocmd` calls (renamed `buf` in 0.13, `deprecated-0.13`), and six hand-written prefix checks for "is this path inside this root".

### Solution

`init.lua` sets `vim.g.loaded_nvim_dir_plugin = 1` beside the netrw guards. The explorer uses `vim.uv` directly, `buf =` in its autocmds, and `vim.fs.relpath` for the six inside-root checks. No other behavior, key, message or color changes.

---

# Research

### Repo Search
- Searched for: `vim.loop`, `uv or vim.loop`, `buffer =`, `:sub(1, #x + 1) ==`, `:sub(#x + 2)`, `loaded_nvim_dir`, `loaded_netrw`, `relpath`, `vim.fs.relpath` across `lua/` and `init.lua`; existing explorer tests in `test/libs/explorer/`; related specs in `docs/pm-specs/` and `docs/dev-specs/`.
- Found:
  - `vim.loop` is used only in `lua/beast/libs/explorer/` for this scope: `autocmds.lua:87` (direct) and the 7 `uv or vim.loop` fallbacks (`watch.lua:4`, `health.lua:3`, `tree.lua:89`, `search/tree.lua:6`, `actions/rename.lua:7`, `actions/create.lua:6`, `actions/paste_from_clipboard.lua:8`). Other libs also have the pattern (for example `git/init.lua:25`, `async.lua:1`), out of scope.
  - `buffer =` as an autocmd key at `autocmds.lua:219`, `prompt.lua:155`, `search/init.lua:140`. The other `buffer =` hits (`keymaps.lua:16`, `prompt.lua:148`, `actions/debug_node.lua:115-116`) are `vim.keymap.set` options and stay.
  - Inside-root checks, six sites: `autocmds.lua:109` (BufEnter, `path_norm == root or prefix`), `tree.lua:372` and `:380` (`Tree:find`, prefix check then `path:sub(#root_path + 2)`), `search/init.lua:149` (strictly inside, plus `filereadable`), `actions/_jump.lua:24` (`rel_segments`), `actions/delete.lua:159` and `actions/trash.lua:147` (the same "redundant selection" block, duplicated). Other `sub(1, #root + 1)` hits are in `health.lua:233` (a health test) and out of scope.
  - No existing helper for "is inside"; `lua/beast/util/` has none.
  - Tests: `test/libs/explorer/search_spec.lua` (46 tests, real explorer window pattern) and `clipboard_spec.lua`; no tree or path spec. Bench: `scripts/bench-explorer.lua` (mixed 518 to 524 us baseline).
- Reuse opportunity: Yes. The `search_spec.lua` setup (`open_explorer`, `h`, `n.exec_lua`) for the new path tests.

### Built-in / Existing Lib Check
- Checked: `vim.fs.relpath`, `vim.uv`, `nvim_create_autocmd` option keys, `g:loaded_nvim_dir_plugin` (`runtime/plugin/dir.lua:1-4`), `runtime/doc/news.txt`, `deprecated.txt`, `lua.txt:2976`.
- Found and probed on 0.13.0:
  - `vim.fs.relpath(base, target)` returns the relative path, `"."` when equal, and nil when `base` is not an ancestor. `relpath(root, root)` is `"."`, `relpath(root, root.."/")` is `"."`, a similarly named sibling (`proj-old`) gives nil, a symlink path outside the root gives nil (symlinks are not resolved, same as the manual prefix check), `root//a.lua` and `root/sub/../a.lua` normalize to `a.lua`, a relative target gives nil.
  - With `loaded_nvim_dir_plugin = 1`, `nvim .` leaves the explorer and a blank main buffer (`filetype=directory` from filetype detection of the path, one empty line, no mappings). Without it the main buffer holds the listing. `:edit <folder>` with the guard also gives a blank `filetype=directory` buffer.
- Decision: **Use** the builtins (`vim.fs.relpath`, `vim.uv`, `buf =`, the `dir` guard). **Build** nothing new except tests.

---

# Architecture Changes

- `init.lua` - modified: add `vim.g.loaded_nvim_dir_plugin = 1` with a comment, next to the netrw guards.
- `lua/beast/libs/explorer/watch.lua`, `health.lua`, `tree.lua`, `search/tree.lua`, `actions/rename.lua`, `actions/create.lua`, `actions/paste_from_clipboard.lua` - modified: `local uv = vim.uv`.
- `lua/beast/libs/explorer/autocmds.lua` - modified: `vim.uv.hrtime()` (line 87), `buf = state.view.buf` (line 219), `vim.fs.relpath` at the BufEnter check (line 109).
- `lua/beast/libs/explorer/prompt.lua`, `search/init.lua` - modified: `buf =` in the autocmd (`prompt.lua:155`, `search/init.lua:140`); `search/init.lua:149` uses `vim.fs.relpath`.
- `lua/beast/libs/explorer/tree.lua` - modified: `Tree:find` inside-root check and slicing via `vim.fs.relpath`.
- `lua/beast/libs/explorer/actions/_jump.lua`, `actions/delete.lua`, `actions/trash.lua` - modified: `vim.fs.relpath`.
- `test/libs/explorer/paths_spec.lua` - new: inside-root cases through `Tree:find` and the BufEnter re-root.
- `nvim-0.13/TRACKER.md` - modified: the explorer row.
- `docs/pm-specs/explorer-013-cleanup.md`, `.html` and this dev spec's `.md`, `.html` ship in the PR.

## Implementation Phases

## Phase 1: dir plugin guard - stop the duplicate listing
1. **Disable the builtin dir plugin** (File: `init.lua`)
   - Action: add `vim.g.loaded_nvim_dir_plugin = 1` after `vim.g.loaded_netrwPlugin = 1`, extend the comment above to say the builtin `dir` listing (0.13) is replaced by the explorer too. It must run before `$VIMRUNTIME/plugin/dir.lua`, same as the other guards.
   - Why: PM spec scenarios 1 and 3.
   - Depends on: None
   - Risk: Low
2. **Measure startup** (no file)
   - Action: run `scripts/bench-startup.sh` before and after, expect no change (the guard makes `plugin/dir.lua` return at line 1, 0.04 ms either way).
   - Depends on: Step 1
   - Risk: Low

## Phase 2: vim.uv and buf = - mechanical edits
1. **`vim.uv` everywhere** (Files: `watch.lua`, `health.lua`, `tree.lua`, `search/tree.lua`, `actions/rename.lua`, `actions/create.lua`, `actions/paste_from_clipboard.lua`, all under `lua/beast/libs/explorer/`)
   - Action: `local uv = vim.uv or vim.loop` becomes `local uv = vim.uv`. `autocmds.lua:87` uses `vim.uv.hrtime()`. Leave `health.lua:24-27` messages as they are unless they only exist for the fallback (check: it tests `uv and type(uv.new_fs_event) == "function"`, which stays valid).
   - Why: 0.13 is the floor, `vim.loop` is deprecated.
   - Depends on: None
   - Risk: Low
2. **`buf =` autocmd key** (Files: `autocmds.lua:219`, `prompt.lua:155`, `search/init.lua:140`)
   - Action: `buffer =` becomes `buf =` in the three `nvim_create_autocmd` option tables only. Do not touch `vim.keymap.set` options.
   - Why: `deprecated-0.13`.
   - Depends on: None
   - Risk: Low

## Phase 3: vim.fs.relpath - inside-root checks, with tests
1. **Write the path tests first** (File: `test/libs/explorer/paths_spec.lua`, new)
   - Action: follow `search_spec.lua`'s `open_explorer` setup with a real temp project. Cases, all asserting the OLD behavior first so they pass before the change: `Tree:find` on a file inside, on the root itself, on a trailing-slash root path, on a sibling `<root>-old/x` (error "Path must live inside the tree root"), on a path with `//`; the BufEnter re-root: entering a file in a sibling `<root>-old` re-roots the explorer, entering a file inside does not; delete/trash: selecting a parent folder and a child deletes once (the redundant filter), selecting two unrelated siblings keeps both.
   - Why: lock behavior before touching the six sites (PM spec scenario 5).
   - Depends on: None
   - Risk: Medium (BufEnter and delete tests need the real explorer and a stubbed `Toast`)
2. **Replace the checks** (Files: `autocmds.lua:109`, `tree.lua:372-380`, `search/init.lua:149`, `actions/_jump.lua:24`, `actions/delete.lua:159`, `actions/trash.lua:147`)
   - Action, per site (the `"."` result needs care because the manual checks distinguish "root itself"):
     - `autocmds.lua:109`: `next_active` is set when `vim.fs.relpath(root, path_norm) ~= nil` (root itself and descendants both count, same as today).
     - `tree.lua` `Tree:find`: `local rel = vim.fs.relpath(root_path, path)`; `nil` raises the same error text; `rel == "."` returns `self.root`; otherwise `vim.split(rel, "/", { plain = true })`. The `norm(path)` call stays.
     - `search/init.lua:149`: `inside` is `rel ~= nil and rel ~= "."` combined with the existing `filereadable == 1` (strictly inside, as today).
     - `actions/_jump.lua` `rel_segments`: `rel == "."` returns `{}`, otherwise split. Callers pass tree paths that are inside the root, check both call sites (`:70`, `:87`) keep that; a nil result returns `{}` instead of garbage segments.
     - `actions/delete.lua:159` and `actions/trash.lua:147`: `other ~= node and other.dir and rel ~= nil and rel ~= "."` where `rel = vim.fs.relpath(other.path, node.path)` (strict descendant, never equal).
   - Why: remove six hand-written prefix and slice checks. Behavior is identical for the tested edge cases; the only difference is that `..` and `//` inside a path are normalized by `relpath`, which can only make the answer more correct.
   - Depends on: Step 1
   - Risk: Medium (six call sites, `"."` handling at each)
3. **Note the duplicate block** (no code change)
   - Action: `delete.lua` and `trash.lua` carry the same "redundant selection" filter. Both are edited identically here. Extracting a shared helper is a pre-existing duplication outside this scope, mention it in the PR description.
   - Depends on: Step 2
   - Risk: Low

## Phase 4: tracker row
1. **Update the tracker** (File: `nvim-0.13/TRACKER.md`)
   - Action: set the explorer row: Status `in progress`; Scopes `explorer-013-cleanup, explorer-log-and-fs, explorer-window-pin, explorer-live-git, explorer-async-fs-ops, explorer-bcd-project-dir` (this PR's number is added by the next scope's PR); Notes: deferred or dropped with reasons: `set_lines` string form (about 1.5 us of a 358 us write, no `vim.split` to remove), `vim.fs.rm` (P10 replaces those delete calls), `DirReadPost` (dir plugin disabled) and `vim.pos` (no use), cursor-hiding / last-window-quit / sticky-header workarounds (no 0.13 replacement), `getcwd()` review in finder, review, git and statusline libs (follow-up of the `:bcd` scope), `.git` watcher in the git lib (follow-up). Do not touch `CHANGELOG.md` or any generated file.
   - Why: the tracker ships with the work, `main` is protected.
   - Depends on: Phase 3
   - Risk: Low

# Testing Strategy

- Headless tests: `make test TEST_FILE=test/libs/explorer` must stay 62 of 62 plus the new `paths_spec.lua`. Run it after each phase.
- Bench: `nvim --clean --headless -l scripts/bench-explorer.lua`, mixed scenario must stay within noise of 518 to 524 us (hard threshold 2000 us); run `scripts/bench-startup.sh` for Phase 1.
- Manual (PM spec scenarios), with `NVIM_APPNAME=BeastVim-explorer-013-cleanup nvim` from the implement-spec worktree:
  - Scenario 1: `nvim .` shows the explorer and a blank main area, no listing. Enter opens a file.
  - Scenario 2: `nvim src/main.lua` shows file plus explorer, toggle key closes and reopens.
  - Scenario 3: `:edit docs/` does not show a listing.
  - Scenario 4: expand, create, rename, copy, paste, delete, edit from another terminal, open a file from another project (re-root), `/` search.
  - Scenario 5: files at the project top, a sibling `project-old/`, a symlink into the project, a path with a trailing slash.
- Lint and deprecation: `nvim --headless -c 'checkhealth beast' -c q` explorer section and a grep for `vim.loop` in `lua/beast/libs/explorer` returning nothing.

# Success Criteria

- [x] `nvim .` shows the explorer and an empty main area, with no second listing (headless probe: explorer plus a blank buffer).
- [x] `:edit <folder>` does not open the builtin listing (probe: blank `filetype=directory` buffer).
- [ ] Every PM spec scenario behaves the same as before the cleanup (covered by tests; the manual UI walk-through is left to the PR tester).
- [ ] The inside-or-outside decision matches the old behavior for the top folder, a similar sibling, a symlink and a trailing slash (covered by `paths_spec.lua`).
- [ ] All existing explorer tests pass (62) plus the new path tests.
- [ ] `scripts/bench-explorer.lua` mixed stays at about 520 us, no regression; startup bench unchanged.
- [x] No `vim.loop` and no `uv or vim.loop` left in `lua/beast/libs/explorer`, no deprecation warning on 0.13.
- [ ] `nvim-0.13/TRACKER.md` explorer row is `in progress` with all six scopes and the Notes.

# Completed

2026-12-18. All four phases done in `~/.config/BeastVim-explorer-013-cleanup` on `feat/explorer-013-cleanup`.

- Phase 1: the builtin `dir` plugin is disabled. Phase 2: `vim.uv` everywhere and the `buf =` autocmd key. Phase 3: path tests first, then `vim.fs.relpath` at the six inside-root checks. Phase 4: tracker row.

Commits:
- `95e74ed` fix(explorer): disable the builtin dir plugin so nvim . shows only the explorer
- `cb533ef` refactor(explorer): use vim.uv directly now that 0.13 is the floor
- `3be7287` refactor(explorer): use the buf key in nvim_create_autocmd (renamed in 0.13)
- `b852ab1` test(explorer): pin the inside-root behavior before switching to vim.fs.relpath
- `c31bf1a` refactor(explorer): use vim.fs.relpath for the tree and BufEnter inside-root checks
- `aea630a` refactor(explorer): use vim.fs.relpath when search returns to the current file
- `a7222d0` refactor(explorer): use vim.fs.relpath for jump path segments
- `87a779a` refactor(explorer): use vim.fs.relpath for the redundant selection filter
- `f75b975` docs(nvim-0.13): mark explorer in progress with its six scopes

Verification: explorer tests 76 of 76 (62 existing plus 14 in `paths_spec.lua`, which passed on the old code before the switch); `stylua --check` clean; bench mixed 489 to 500 us (baseline 518 to 524 us, no regression); startup A/B in the same config 38.5 ms without the guard against 39.3 ms with it, within run-to-run noise (the guard only skips work); `grep vim.loop` in the explorer empty; code-reviewer: PASS. Notes: `paths_spec.lua` does not cover the `//` and symlink paths (relpath does not resolve symlinks, so behavior matches the old prefix check); `delete.lua` and `trash.lua` still carry the same redundant-selection block, extracting a helper is a follow-up. The `docs/CODEMAP/` regeneration was skipped: no module, API or file layout changed in the libs, only a test file was added.
