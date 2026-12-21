---
name: explorer-bcd-project-dir
description: Give every file buffer its project root as a buffer-local directory (:bcd) from the shared root util, make loose outside files resolve to their own folder so the explorer re-roots, and key the restart sidecar on the global directory
generated: 2026-12-21
---

> PM Spec: [docs/pm-specs/explorer-bcd-project-dir.md](../pm-specs/explorer-bcd-project-dir.md)

# Summary

Three changes, in the shared root util rather than the explorer (the PM spec requires it to work with the explorer closed). (1) `Util.root` gets a `file` detector so a file outside the starting directory with no project markers resolves to its own folder, and its cache invalidation is finally wired (`Util.root.setup()` is defined but never called). That alone fixes the reported bug: the explorer's existing `BufEnter` re-root then fires for loose files. (2) A `BufReadPost` / `BufNewFile` hook sets `:bcd <root>` on file buffers and re-sets it on `LspAttach` when the root differs. (3) `session/init.lua` keys the restart sidecar on the global directory, so a buffer-local directory cannot change which sidecar `:restart` reads.

Work in a worktree: `git worktree add ~/.config/BeastVim-explorer-bcd-project-dir -b feat/explorer-bcd-project-dir origin/main`, test with `NVIM_APPNAME=BeastVim-explorer-bcd-project-dir nvim`.

---

# Context

## Problem
Reproduced end to end (tmux, two scratch projects, explorer open on project A, then `:e` outside):
- File in another git project: the explorer re-roots (its `BufEnter` handler in `explorer/autocmds.lua` sees `Util.root()` differ) but `:pwd` stays on A, so finder, `:grep` and `:!` search A.
- Loose file with no markers: `Util.root()` falls through to the `cwd` detector, which returns the starting directory, equal to the tree root, so nothing re-roots. This is the reported bug.

Also found while reading: `lua/beast/util/root.lua` `M.setup()` registers the cache-clearing autocmds, but nothing calls it (the `BeastVim-root_cache` augroup does not exist in a running config). `M.cache[buf]` is therefore never cleared until the buffer is wiped. Any root decision made once (before an LSP attaches, or after a file is created) is frozen.

### Solution
`root.lua` owns the whole behavior: a `file` detector in the default spec, a `bufpath` that also resolves not-yet-existing files by their parent folder, `setup()` called from `beast.setup`, and a `bcd` helper plus its autocmds registered by `setup()`. The explorer needs no change in `autocmds.lua` or `init.lua`: its re-root already keys on `Util.root()`. Session changes one line.

---

# Research

### Repo Search
- Searched for: `getcwd`, `bcd`, `haslocaldir`, `DirChanged`, `Util.root`, `root.setup`, `bufpath`, `curdir` across `lua/`, `test/`, `scripts/`.
- Found:
  - `lua/beast/util/root.lua`: spec `{ "lang", "lsp", { ".git", "lua" }, "cwd" }`, per-buffer cache, `M.setup()` never called (verified: `nvim_get_autocmds({group="BeastVim-root_cache"})` errors, group missing).
  - `explorer/autocmds.lua:98-130` re-roots on `BufEnter` for a readable out-of-root file via `Util.root()`; `explorer/init.lua:61-70` does the same on open.
  - `session/init.lua:10-17` `project_dir()` uses `Util.root()` first; `:182` `restart_sidecar_path()` uses plain `vim.fn.getcwd()`.
  - `statusline/components/git_branch.lua` derives the branch from the file's own directory (falls back to `getcwd(winid)` only for nameless buffers) and updates on `DirChanged`. `option.lua:131` already has `curdir` in `sessionoptions`.
  - Callers of `Util.root()`: finder filter and live source, breadcrumb filepath, git remote, lsp, `beast/init.lua` (provider checks), session, explorer.
  - Specs: `test/libs/explorer/paths_spec.lua` and `fixture.lua` (two sibling git projects in a tempdir), `test/libs/session/session_spec.lua`. No `test/util/root_spec.lua`.
- Reuse opportunity: Yes. `Util.root()` detection and cache, the explorer's existing re-root, the explorer spec fixture pattern.

### Built-in / Existing Lib Check
- Checked: `:bcd`, `getcwd(winid, tabnr, bufnr)`, `haslocaldir(-1, -1, bufnr)` (0.13), `DirChanged` pattern `buffer`, `vim.fs.dirname`, `vim.fs.relpath`, `:mksession` `curdir`.
- Found: all needed pieces are built in. Probed earlier on 0.13: a new buffer does not inherit `:bcd`; `:bcd` costs 22-26 us; setting the same directory fires no `DirChanged`; session files restore `:bcd` per buffer.
- Decision: **Reuse** the root util and explorer re-root, **Use** `:bcd`. **Build** only the `file` detector and the hook. No new lib and no helper in the explorer.

### Deliberate deviations from the plan (`explorer-plan.md` scope 6)
- The plan says the hook is "called from the explorer". The PM spec (scenario 8) needs it with the explorer closed, so it lives in `util/root.lua`.
- Nothing is done for the statusline `git_branch` double update: it already resolves from the file path, so a `DirChanged` re-run is the same cheap cached lookup. Still measured with `bench-statusline` (phase 3).

---

# Architecture Changes
- `lua/beast/util/root.lua` (modified): `file` detector, default spec `{ "lang", "lsp", { ".git", "lua" }, "file", "cwd" }`, `bufpath` handles nonexistent files, new `M.bcd(buf)` helper, `M.setup()` registers cache clearing plus the bcd autocmds.
- `lua/beast/init.lua` (modified): call `Util.root.setup()` once, right after `_G.Util` is set.
- `lua/beast/libs/session/init.lua` (modified): `restart_sidecar_path()` uses `vim.fn.getcwd(-1, -1)`.
- `test/util/root_spec.lua` (new): detector, cache, bcd hook.
- `test/libs/explorer/bcd_project_dir_spec.lua` (new): explorer re-root for loose and git outside files, two windows, non-file buffers.
- `test/libs/session/session_spec.lua` (modified): restart sidecar path ignores `:bcd`.

## Implementation Phases

## Phase 1: Loose outside files resolve to their own folder (fixes the reported bug)
Mergeable alone. Only `Util.root` results change, no `:bcd` yet.

1. **Wire the cache invalidation** (File: `lua/beast/init.lua`)
   - Action: call `Util.root.setup()` after `_G.Util` is assigned. **Own commit** (`fix(util): call Util.root.setup so the root cache is invalidated`), separate from the feature commits, with its own spec asserting the `BeastVim-root_cache` group exists and the cache clears on `BufEnter`.
   - Why: the cache is never cleared today, so every later step would decide once and never update.
   - Depends on: None
   - Risk: Medium. Roots now change when an LSP attaches or a file is written, which is the documented intent. Check `BufEnter` ordering: `root_cache` is registered at startup, before the explorer's augroup, so the cache is cleared before the explorer reads it.

2. **`bufpath` for nonexistent files** (File: `lua/beast/util/root.lua`)
   - Action: when `realpath(name)` is nil and the name is non-empty, return `realpath(dirname) .. "/" .. basename` (nil if the parent does not exist either).
   - Why: `:e new.txt` (`BufNewFile`) currently has no path, so detection falls to `cwd` (PM scenario 5).
   - Depends on: None
   - Risk: Low. The only difference is for buffers whose file does not exist yet.

3. **`file` detector** (File: `lua/beast/util/root.lua`)
   - Action: `M.detectors.file(buf)` returns `{ dirname(bufpath) }` when the buffer is a normal file buffer (`buftype == ""`, has a path) and the path is not inside the global directory (`vim.fn.getcwd(-1, -1)`) nor the directory argument the `cwd` detector honours. Otherwise `{}`. Insert `"file"` before `"cwd"` in `M.spec`.
   - Why: a loose file inside the starting directory keeps today's root (the starting directory, so `nvim ~/proj` plus a marker-less `~/proj/x/y.txt` is unchanged); only files outside it need their own folder. `vim.g.root_spec` overrides stay valid.
   - Depends on: Step 2
   - Risk: Medium. Every `Util.root()` caller sees a changed root for loose outside files (the finder lists that folder instead of the starting one). That is the intended PM behavior; call it out in the PR.

4. **Specs** (File: `test/util/root_spec.lua`, `test/libs/explorer/bcd_project_dir_spec.lua`)
   - Action: detector cases (loose outside, loose inside, git project outside, nonexistent file, non-file buffer); cache cleared on `BufEnter`/`LspAttach`; explorer re-roots on `:e` of a loose outside file and a git outside file, and back on switching to the first file.
   - Depends on: Steps 1-3
   - Risk: Low

## Phase 2: Per-buffer `:bcd` and the session fix
Depends on Phase 1.

1. **Session restart sidecar** (File: `lua/beast/libs/session/init.lua`)
   - Action: `restart_sidecar_path()` uses `vim.fn.getcwd(-1, -1)`. Line 17 (the `project_dir()` error fallback) is left alone: it only runs when `Util.root()` throws.
   - Why: `:restart` writes the sidecar from a process that may have a `:bcd` current, and the new process starts in the global directory. A plain `getcwd()` would pick different keys.
   - Depends on: None (land it first, it is harmless without `:bcd`)
   - Risk: Low

2. **`Util.root.bcd(buf)`** (File: `lua/beast/util/root.lua`)
   - Action: skip when the buffer is invalid, `buftype ~= ""`, nameless, or its filetype is the explorer's; compute `root = M.get({ buf })`; if `vim.fn.getcwd(0, 0, buf)` already equals root do nothing, else `vim.api.nvim_buf_call(buf, function() vim.cmd.bcd(vim.fn.fnameescape(root)) end)`.
   - Why: single place for the rule; no-op when equal keeps `DirChanged` quiet and costs about a lookup.
   - Depends on: Phase 1
   - Risk: Medium. Needs a probe to confirm `getcwd(0, 0, buf)` is the right "same directory" check (it must return the buffer-local dir when set).

3. **Autocmds** (File: `lua/beast/util/root.lua`, in `M.setup()`)
   - Action: add `BufReadPost` and `BufNewFile` (the hook `:help project-dir` uses) calling `M.bcd(event.buf)`, and `LspAttach` calling it after the cache clear (only changes the directory when the root differs, by the check in step 2). Same augroup as the cache clearing, registered before the explorer's so a re-root sees the final root.
   - Why: PM scenarios 1, 3, 4, 8. No hook on `BufEnter`: a buffer keeps its directory, and Neovim applies it on switch.
   - Depends on: Step 2
   - Risk: Medium. Session restore sources `badd` and `:bcd` per buffer; the hook then finds the directory equal and does nothing.

4. **Specs** (File: `test/util/root_spec.lua`, `test/libs/explorer/bcd_project_dir_spec.lua`, `test/libs/session/session_spec.lua`)
   - Action: two projects, open a file in each, assert `getcwd(0, 0, buf)` and `haslocaldir(-1, -1, buf)`; switching back changes the effective directory back; terminal, help and quickfix buffers have no `:bcd`; explorer buffer has none; two windows each follow their own file; `:bcd` set with the explorer closed; session sidecar path equal with and without a current `:bcd`.
   - Depends on: Steps 1-3
   - Risk: Low

## Phase 3: Verify
1. `make test TEST_FILE=test/util`, `test/libs/explorer`, `test/libs/session`; then `make test-parallel`.
2. Bench: `scripts/bench-statusline.lua` before and after (git_branch updates on `DirChanged`), `scripts/bench-explorer.lua` unchanged, and a quick probe: `Util.root()` cold per buffer plus `:bcd` should stay near the 130 us + 25 us measured.
3. Manual E2E in tmux, two scratch projects plus one loose folder, following the PM scenarios (below).
- Risk: Low

---

# Testing Strategy
- Headless tests: `make test TEST_FILE=test/util/root_spec.lua` and the two explorer and session specs above, then `make test-parallel`.
- Bench: `scripts/bench-statusline.lua` (before and after), `scripts/bench-explorer.lua` (unchanged expected, mixed render about 520 us).
- Manual (tmux, `NVIM_APPNAME=BeastVim-explorer-bcd-project-dir`), against the PM spec scenarios:
  - 1: `:e` a file in a second git project, check explorer root, `:pwd`, finder listing.
  - 2: `:e` a loose file outside the start directory, explorer re-roots (the reported bug).
  - 3-4: switch back with `:b#` and a split with two projects, `:pwd` follows each window.
  - 5: open a terminal, `:help`, quickfix, `:e new.txt` in a folder.
  - 6-7: save and restore a session with two projects; `:restart` with a beta file in front.
  - 8: explorer closed, `:e` a beta file, `:pwd` and finder follow.
  - Pixel check of the explorer header and highlight after each re-root.

# Open Questions (flagged, not blocking)
- Session keys on `Util.root()` of the current buffer. With `:bcd` per file, a session saved while a loose outside file is current is keyed on that file's folder (this was already true via the `cwd` fallback only for files inside the start directory). Unchanged by this spec, noted for the follow-up that reviews other `getcwd()` callers.
- Follow-up, not in this scope (list in the PR): plain `getcwd()` callers in finder `format.lua` and `match_hl.lua`, `review/init.lua`, `review/server/tools.lua`.

# Success Criteria
- [x] `:e` on a loose outside file moves the explorer to that file's folder and highlights the file.
- [x] `:e` on a file in another git project moves the explorer, `:pwd`, finder and `:grep` to that project.
- [x] Switching back to a file of the first project brings explorer and `:pwd` back.
- [x] Two windows, two projects: each uses its own.
- [x] Terminal, help, quickfix and the explorer buffer get no `:bcd` and do not move the explorer.
- [x] Session restore and `:restart` keep each file's project and pick the right session and sidecar.
- [x] Same-project switching unchanged; `bench-statusline` and `bench-explorer` within noise.
- [x] `Util.root.setup()` is called at startup and the cache is invalidated on `BufEnter`, `LspAttach`, `BufWritePost`, `FileType`.
- [x] All specs pass, stylua and lua-language-server clean.

## Completed

2026-12-21. Phase 1: loose outside files resolve to their own folder, cache invalidation wired. Phase 2: per-buffer `:bcd`, session sidecar fix. Phase 3: verified.

- `7309df0` docs(explorer): add pm and dev spec for bcd project dir
- `1a21393` fix(util): call Util.root.setup so the root cache is invalidated
- `59bf2a3` feat(util): resolve a marker-less file outside the start directory to its own folder
- `50e851f` style(util): format root spec
- `4771c53` test(explorer): cover re-root on files outside the project
- `6acf02c` fix(session): key the restart sidecar on the global directory
- `dc6f050` feat(util): give file buffers their project as a buffer-local directory
- `751f50d` test(explorer): cover the working directory following the explorer
- `0d9ce5a` fix(session): write the restart sidecar under the directory the restarted process starts in
- `7fe2aff` docs(codemap): note the per-buffer directory in util/root.lua
- `2a2886a` fix(util): keep the file detector independent of the buffer-local directory
- `6c3badd` test(util): cover the directory re-set on LspAttach

Deviation from the spec: the restart sidecar is keyed by the directory the restarted process starts in. `:restart` starts the new process in the effective directory (a buffer's `:bcd` when it has one), so the writer uses `getcwd()` and the readers use `getcwd(-1, -1)`. A global-directory key on both sides left the explorer unrestored after `:restart` with a file from another project in front (found in tmux E2E). Also fixed after review: the `file` detector no longer reads the process directory, which follows `:bcd`.

Verification: `make test-parallel` 2213 tests in 100 spec files pass, stylua clean. E2E in tmux (`NVIM_APPNAME=BeastVim-explorer-bcd-project-dir`): `:e` on a loose file re-roots the explorer to its folder, on a git project re-roots and moves `:pwd`, switching back restores both, `:restart` with a second-project file in front restores the explorer. Bench: `bench-statusline` 6.9 us (main 11.0 us, noise, the bench does not exercise roots), `bench-explorer` mixed render 547 us (main 520 us, noise, no explorer render code changed). The hook adds about 165 us per `:e` of a new file (1365 to 1531 us measured over 200 files).
