---
name: messages-nvim-013
description: Drop the 0.12 path of the messages lib and log a failed ui2 enable
generated: 2026-12-23
---

> PM Spec: [docs/pm-specs/messages-nvim-013.md](../pm-specs/messages-nvim-013.md)

# Summary

Two small changes to `lua/beast/libs/messages/`: remove the 0.12 translation in `enable_ui2` (0.13 is the floor), and record a failed `ui2.enable` through `Log.get("messages")`. One PR, one phase per PM change, plus a docs phase. User-visible behavior on 0.13 is unchanged. Proposals P1 and P2 of `nvim-0.13/proposals/messages.md`; P3 is deferred.

---

# Context

## Problem

`init.lua:62-79` rewrites the 0.13-shaped `config.ui2` into the 0.12 shape and no test covers that branch; `available()` (`init.lua:18-20`) and `health.lua:9-14` still gate on `has("nvim-0.12")`. When `pcall(enable_ui2)` fails (`init.lua:70-72`) the error is discarded, so the only trace is the health line "Message router not installed".

### Solution

`enable_ui2` is two statements (append `timeout:` to 'messagesopt', call `ui2.enable`). `available()` only checks that `vim._core.ui2` loads. Health requires 0.13 and reports the effective timeout. A failed enable logs one WARN with the whole error. Tests cover the timeout and the failure log.

---

# Research

### Repo Search
- Searched for: `has("nvim-0.1[23]")` in `lua/` and `init.lua`; `Log.get(` users and their test pattern; `messagesopt` and `ui2` across `lua/` and `test/`; `beast.libs.messages` callers.
- Found: the only 0.12 gates in this lib are `init.lua:19`, `init.lua:68` (the branch to remove) and `health.lua:9`. Other gates (`treesitter/health.lua:9`, `lsp/health.lua:13`) belong to other libs and stay. The only caller of the lib is `lua/beast/init.lua:98` (`setup`) plus `hl_reload.lua:46` (highlights). `Log` is a no-op stub in specs; `test/libs/finder/log_spec.lua` shows the recording-stub pattern to reuse. The logging convention is in `DEVELOPMENT.md` (short constant message, flat context, whole error as `err`).
- Reuse opportunity: Yes. Reuse the recording `Log` stub pattern from `finder/log_spec.lua`, and the existing `ui2 integration` describe block in `test/libs/messages/router_spec.lua`.

### Built-in / Existing Lib Check
- Checked: `vim.opt.messagesopt:append` (probe on 0.13.0 shows `...,timeout:4000`; `vim.opt` append skips a value already present, recorded in the review); `vim._core.ui2.enable` source (`ui2.lua:204-216`: `tbl_deep_extend('keep', opts, M.cfg)`, errors on removed keys); `Log.get` and its logging convention.
- Found: all needed pieces exist. `ui2.enable` does not mutate `opts` in a visible way but merges with `keep`, so `config.ui2` could be aliased into `M.cfg`; keeping `vim.deepcopy` costs nothing and protects the read-only config proxy.
- Decision: **Use** built-ins, **Reuse** the Log stub test pattern, **Build** nothing new.

---

# Architecture Changes

- Modified: `lua/beast/libs/messages/init.lua` - simplify `available()` and `enable_ui2` (Phase 1), log the failure (Phase 2).
- Modified: `lua/beast/libs/messages/health.lua` - require 0.13, report the timeout in effect (Phase 1).
- Modified: `lua/beast/libs/messages/config.lua` - drop the "translates them for 0.12" comment (Phase 1).
- Modified: `test/libs/messages/router_spec.lua` - timeout test (Phase 1), failure-log test (Phase 2).
- Modified: `docs/CODEMAP/libraries.md` - messages section gate wording (Phase 1).
- Modified: `nvim-0.13/TRACKER.md` - the `messages` row (Phase 3).

## Implementation Phases

## Phase 1: Drop the 0.12 path - PM Change 1 (P1)

1. **Simplify `enable_ui2` and `available()`** (File: `lua/beast/libs/messages/init.lua`)
   - Action: `enable_ui2` becomes `vim.opt.messagesopt:append("timeout:" .. config.timeout)` then `require("vim._core.ui2").enable(vim.deepcopy(config.ui2))`; delete the 0.12 branch and its comment. `available()` returns `pcall(require, "vim._core.ui2")` only (keep the return type boolean). Update the file's header comment if it mentions 0.12.
   - Why: 0.13 is the floor; ui2 is still private so the require guard stays.
   - Depends on: None
   - Risk: Low
2. **Health: require 0.13, show the timeout** (File: `lua/beast/libs/messages/health.lua`)
   - Action: replace the `has("nvim-0.12")` check with `has("nvim-0.13")` ("Neovim >= 0.13" ok, otherwise the existing warn wording with 0.13). After the router check, add `health.ok("Message timeout N ms (messagesopt)")` read from `vim.o.messagesopt:match("timeout:(%d+)")`, `health.warn` when absent.
   - Why: PM spec change 1 and scenario 3.
   - Depends on: Step 1
   - Risk: Low
3. **Config comment** (File: `lua/beast/libs/messages/config.lua`)
   - Action: drop "(`init.lua` translates them for 0.12)" from the comment above `ui2` (lines 13-14).
   - Why: the comment becomes false.
   - Depends on: Step 1
   - Risk: Low
4. **Test the timeout** (File: `test/libs/messages/router_spec.lua`)
   - Action: in `ui2 integration`, add "sets the message timeout in messagesopt": after `setup()`, assert `vim.o.messagesopt` contains `timeout:4000`.
   - Why: first test of the 0.13 path; fails if the append is lost.
   - Depends on: Step 1
   - Risk: Low
5. **CODEMAP** (File: `docs/CODEMAP/libraries.md`, messages section, near line 748)
   - Action: change "gate (nvim 0.12 + vim._core.ui2)" to "gate (vim._core.ui2 loads; 0.13 floor)" and the "version-gated" note in the same section to match.
   - Why: keep the map true.
   - Depends on: Step 1
   - Risk: Low

Commit: `refactor(messages): drop the nvim 0.12 path, show the timeout in health`.

## Phase 2: Log why the message UI failed to start - PM Change 2 (P2)

1. **Take a logger and log the failure** (File: `lua/beast/libs/messages/init.lua`)
   - Action: `local log = Log.get(M.meta.name)` at the top (main thread, per `DEVELOPMENT.md`). Replace `if not pcall(enable_ui2) then return end` with `local ok, err = pcall(enable_ui2); if not ok then log.warn("ui2 enable failed", { err = err }); return end`. Plain statement call, no `return log.warn(...)`. The message follows the logging convention (short constant, error in `err`); the PM spec's "using the default message UI: <error>" is rendered as that message plus the `err` field.
   - Why: a silent fallback becomes diagnosable; WARN = fallback or degraded path.
   - Depends on: Phase 1
   - Risk: Low
2. **Test it** (File: `test/libs/messages/router_spec.lua`)
   - Action: new describe "ui2 enable failure" using the recording `Log` stub from `finder/log_spec.lua` installed in the child before requiring the lib, `_G.Toast` stubbed. Make `require("vim._core.ui2").enable` throw (replace the function on the loaded module), call `setup()`, assert one entry `{ level = "warn", msg = "ui2 enable failed" }` with `ctx.err` containing the thrown text, `is_routing()` is false, and no error escapes `setup`.
   - Why: PM scenario 2.
   - Depends on: Step 1
   - Risk: Low (the existing `ui2 integration` block builds its own screen; this block must not share its `before_each`)

Commit: `feat(messages): log why the ui2 message UI failed to start`.

## Phase 3: Docs and tracker - closes the lib

1. **Tracker row** (File: `nvim-0.13/TRACKER.md`)
   - Action: `messages` row: Status `done`, Scopes `messages-nvim-013 (#PR)`, Notes: keep "Already applied before the review: ui2 option shape", plus deferred P3 (`progress` kind to Toast: needs a shared renderer with toast and a screen test of the payload) and the rejected items in one line each (`pager:<CR>`, idempotent timeout append because `vim.opt` append skips a present value, winhighlight append, `[+x]` MoreMsg, `Iter` use, `v:echospace`/hit-enter, cmdline overlay), and the lead that `treesitter/health.lua` and `lsp/health.lua` still check 0.12. Add the PR number once known (a follow-up amend of the same branch).
   - Why: the tracker ships with the work; `main` is protected.
   - Depends on: Phases 1 and 2
   - Risk: Low

Commit: `docs(nvim-0.13): mark the messages lib done`.

---

# Testing Strategy

- Headless: `make test TEST_FILE=test/libs/messages` after every phase (baseline 15/15 on 0.13.0; ends at 17). Then `make test-parallel` once before the PR, since `beast.setup` loads this lib and other specs call it.
- Bench: none (no bench exists, no hot path touched; the router and the wrapper are unchanged).
- Lint: `stylua --check` on the touched Lua files, as the repo does.
- Manual (PM spec scenarios), in the worktree with `NVIM_APPNAME=BeastVim-messages-nvim-013 nvim`: scenario 1 (40-line `:echo`, `g<`, `/zzzz` toast); scenario 3 (`:checkhealth beast.libs.messages` shows OK 0.13 and the 4000 ms timeout); scenario 2 by temporarily making `enable` throw (or the test) and reading the log. A `termcast` recording of scenarios 1 and 3 can be added to the PR description.

# Success Criteria

- [x] Every message behaves as before on 0.13 (collapse marker, pager, search and error toasts).
- [x] `:checkhealth beast.libs.messages` shows the timeout in effect.
- [x] A forced `ui2.enable` failure writes one WARN `ui2 enable failed` with the whole error, and setup does not throw.
- [x] `make test TEST_FILE=test/libs/messages` passes (17) and `make test-parallel` is green; stylua clean.
- [x] No 0.12 branch left in `lua/beast/libs/messages/`; the 0.12 gates in other libs are untouched.
- [x] `nvim-0.13/TRACKER.md` row for `messages` is `done` with P3 and the rejected items in Notes.

---

# Completed

2026-12-23. Phase 1 dropped the 0.12 path, Phase 2 logs a failed ui2 enable, Phase 3 closed the tracker row.

- `aabca57` docs(messages): add the nvim 0.13 upgrade specs
- `b1415c4` refactor(messages): drop the nvim 0.12 translation of the ui2 options
- `27be616` feat(messages): require 0.13 in health and show the message timeout
- `642cbd3` docs(codemap): messages gate wording for the 0.13 floor
- `5b208ef` feat(messages): log why the ui2 message UI failed to enable
- `1299290` test(messages): cover the logged ui2 enable failure
- `5dd8111` docs(nvim-0.13): mark the messages lib done
- (The CODEMAP section of the messages lib was edited by hand; a full regeneration was not needed, only its gate wording changed.)

Verification: `make test TEST_FILE=test/libs/messages` 15 -> 17 passing (the new timeout test and the failure-log test; the failure test was checked to fail without the `log.warn`). `make test-parallel`: 2313 tests in 111 files pass. `stylua --check` clean. Health output checked headless on 0.13.0. No bench exists for the lib. Code review: PASS.
