---
name: lsp-native-roots
description: The lsp lib finds a server's root with vim.fs.root instead of the hand-written scored_root_dir
generated: 2026-12-25
---

> PM Spec: [docs/pm-specs/lsp-native-roots.md](../pm-specs/lsp-native-roots.md)

# Summary

Replace `scored_root_dir` (`lua/beast/libs/lsp/init.lua:44-72`, a 30-line marker-counting lookup) with `vim.fs.root(bufnr, markers)` inside the big-buffer wrapper. Three phases: pin the roots that must not change with tests, swap the lookup (and add tests for the roots that change), then tracker and codemap. One worktree, one PR, branched from `origin/main` (PR #34 is merged).

---

# Context

## Problem

`register` turns `root_markers` into a `root_dir` function that scores every ancestor directory by how many markers it holds (`init.lua:188-190`), unlike Neovim's documented lookup (`:help lsp-root_markers`, `:help vim.fs.root()`): ordered markers, nested lists as equal groups. There are no tests for root selection in the lsp spec.

### Solution

`register` keeps `root_dir` a function (so `skip_big_buffers` still decides when `on_dir` is called) and fills it with `on_dir(vim.fs.root(bufnr, markers))`. `scored_root_dir` and its `vim.iter` flatten disappear. Roots for single-marker and outer-first configurations are unchanged; a nested package whose marker is listed first now gets its own root (the visible change in the PM spec).

---

# Research

## Repo Search
- Searched for: `scored_root_dir`, `root_markers`, `vim.fs.root`, `skip_big_buffers`, `root_dir` in `lua/`, `test/`, `docs/CODEMAP/`.
- Found:
  - Only `lsp/init.lua` uses `scored_root_dir` (`:51`, `:189`); the register doc comment (`:162-164`) describes scoring. `util/lsp.lua` has its own `root_markers_with_field` for the TypeScript server, unrelated to `register`.
  - `test/libs/bigfile/guards_spec.lua:137-141` registers with `root_markers = { ".git" }` and checks that `root_dir` calls `on_dir` for a small buffer and not for a big one. It relies on `on_dir` being called even when no marker is found (`on_dir(nil)`), so the swap must still call it.
  - No test in `test/libs/lsp/init_spec.lua` covers root selection. `docs/CODEMAP/libraries.md` does not mention scoring.
  - Probes on 0.13.0 (throwaway monorepo, in the PM spec): for `{ "pyproject.toml", ".git" }` the nested package file gets `pkg/` (was repo root); `{ ".git", "pyproject.toml" }` and `{ ".git" }` keep the repo root; `{ {"pyproject.toml", ".git"} }` gives `pkg/`; a file outside the package gets the repo root in every case; no marker gives `nil`. **Unnamed buffer**: `vim.fs.root` falls back to the current directory (returned the project root), while `scored_root_dir` returned `nil` (`init.lua:55-57`). A missing directory gives `nil`.
- Reuse opportunity: Yes. `vim.fs.root` replaces the whole function; `test/libs/bigfile/guards_spec.lua` shows how to read `vim.lsp.config.<name>.root_dir` and call it with a fake `on_dir`.

## Built-in / Existing Lib Check
- Checked: `vim.fs.root`, `vim.fs.parents`, `vim.lsp.Config.root_markers`.
- Found: `vim.fs.root` covers ordered markers and nested groups. Native `root_markers` alone cannot be used because `root_dir` has to stay a function for `skip_big_buffers`.
- Decision: **Use** `vim.fs.root`. **Build** nothing except the unnamed-buffer guard (keep `nil` for a buffer without a name, as today).

---

# Architecture Changes

- `lua/beast/libs/lsp/init.lua` - modified: delete `scored_root_dir`; `register` builds `root_dir` from `vim.fs.root`; doc comment on `root_markers` rewritten.
- `test/libs/lsp/roots_spec.lua` - new: a throwaway monorepo on disk, `root_dir` of a registered server called with a fake `on_dir`.
- `nvim-0.13/TRACKER.md` - modified: `lsp` row `done`.
- `docs/CODEMAP/libraries.md` - modified only if root text appears (currently none).

---

## Implementation Phases

## Phase 1: Tests pinning the roots that must not change (PM Change 1, safety net)
1. **Spec** (File: `test/libs/lsp/roots_spec.lua`)
   - Action: build a temp monorepo in the child (`monorepo/.git`, `monorepo/pyproject.toml`, `monorepo/pkg/pyproject.toml`, `monorepo/pkg/src/a.py`, `monorepo/other/b.py`); register fake servers with different `root_markers`, open the file as a named buffer, call `vim.lsp.config.<name>.root_dir(buf, on_dir)` and read what `on_dir` received. Cases that are the same before and after: `{".git"}` for both files, `{".git", "pyproject.toml"}` for both files, `{"pyproject.toml", ".git"}` for `other/b.py`, no marker found (`nil` and `on_dir` still called), unnamed buffer (`nil`).
   - Why: green on the current code and after the swap, so any difference in these is a regression.
   - Depends on: None. Risk: Low (tests only).

## Phase 2: Swap to `vim.fs.root` (PM Change 1)
1. **Lookup** (File: `lua/beast/libs/lsp/init.lua:44-72, 188-190`)
   - Action: delete `scored_root_dir`. In `register`, when `root_markers` is set and `root_dir` is nil, set `lsp_cfg.root_dir` to a function: `if vim.api.nvim_buf_get_name(bufnr) == "" then return on_dir(nil) end; on_dir(vim.fs.root(bufnr, markers))`. `skip_big_buffers` still wraps it.
   - Why: builtin, documented, shorter; the unnamed-buffer guard keeps today's `nil` (native falls back to the cwd).
   - Depends on: Phase 1. Risk: Medium (visible behavior change for nested packages whose marker is listed first).
2. **Docs** (File: `lsp/init.lua:162-164`): describe the new rule: markers in priority order, nested lists equal, nearest folder wins; point at `:help lsp-root_markers`.
3. **Tests** (File: `test/libs/lsp/roots_spec.lua`): add the changed cases: `{"pyproject.toml", ".git"}` and `{{"pyproject.toml", ".git"}}` for `pkg/src/a.py` give `monorepo/pkg`. Run each new case once against the old code to see it fail (red first), then the swap.
4. **Other specs**: `make test TEST_FILE=test/libs/bigfile` (it uses `root_markers`).

## Phase 3: Tracker and codemap
1. **Tracker** (File: `nvim-0.13/TRACKER.md`): `lsp` row `done`, scopes `mason-lsp-nvim-013 (#34)` merged and `lsp-native-roots (#PR)`; drop "in progress" wording and the "(open)" marker; keep the deferred notes and leads. Add the PR number once known.
2. **Codemap** (File: `docs/CODEMAP/libraries.md`): add one sentence to the lsp section that `root_markers` use `vim.fs.root` (ordered, nested list = equal), `nil` for unnamed buffers.
   - Depends on: Phase 2. Risk: Low.

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/lsp` and `test/libs/bigfile` after each phase; `make test-parallel` before the PR; `stylua --check lua test scripts`.
- Bench: `nvim --clean --headless -l scripts/bench-lsp.lua` once (the measured capabilities path is untouched; baseline 151 to 250 us, threshold 1000 us).
- Lint: lua-language-server runs in CI; a spec that requires a lib name differently from the lib's own requires needs `---@diagnostic disable-next-line: different-requires` (see `test/libs/mason/init_spec.lua`).
- Manual (PM scenarios): in the worktree config with the real `Log`, headless: register servers with the marker orders of the PM table on the monorepo built in the spec and check the root of `pkg/src/a.py` and `other/b.py`; unnamed buffer and big file via the spec.

# Success Criteria

- [x] Scenarios 1, 3, 4, 5 of the PM spec give the same root as before (pinned in Phase 1)
- [x] Scenario 2 gives the nested package as the root, in both the ordered list and the equal-group form
- [x] Unnamed buffer still gives no root
- [x] The register docs describe the new rule
- [x] lsp and bigfile tests pass, full suite and `stylua --check` clean, CI lint passes
- [x] No bench regression
- [x] Tracker row `lsp` is `done`

# Completed

2026-12-25. All three phases done in `~/.config/BeastVim-lsp-native-roots` on `feat/lsp-native-roots`, branched from `origin/main` after PR #34 merged.

- Phase 1: `test/libs/lsp/roots_spec.lua` pins the roots that must not change on a monorepo built on disk. Phase 2: `scored_root_dir` replaced by `vim.fs.root` (unnamed-buffer guard kept), docs comment rewritten, tests for the two changed roots. Phase 3: tracker row `lsp` done, one codemap sentence.

Commits:
- `f5dcfa8` docs(lsp): add the native roots specs
- `3f9904c` test(lsp): pin the roots chosen for a nested package and a monorepo
- `8efd596` refactor(lsp): find a server root with vim.fs.root instead of the marker count
- `db8d139` docs(nvim-0.13): mark the lsp lib done and note the root lookup in the codemap

Verification: lsp 35 of 35 (5 pinned + 2 changed in `roots_spec.lua`), bigfile 49 of 49, full `make test-parallel` 2381 tests pass, `stylua --check lua test scripts` clean; the two changed-root cases were run against the old lookup before the swap and failed (both returned the repository root), then passed; lsp bench 249 us in one run (earlier runs of the same checkout 151 to 250 us, the capabilities path is untouched, threshold 1000 us); code-reviewer: PASS WITH WARNINGS, no blocking issues.
