---
name: cross-beast-command
description: One :Beast user command backed by a small lib-to-actions registry; window, lsp, starter, log and review move onto it
generated: 2026-12-14
---

> PM Spec: [docs/pm-specs/cross-beast-command.md](../pm-specs/cross-beast-command.md)

# Summary
Add a tiny core module, `lua/beast/command.lua`, that owns the only `Beast` user command and a registry `lib -> actions`. Each lib registers its own actions in its own `setup()`, so a lib has commands only once it is loaded. If the user types the name of a lazy lib that is not loaded yet, the dispatcher loads it through the packer's own state and retries. Five existing command definitions are deleted.

---

# Context

## Problem
Each lib calls `nvim_create_user_command` itself (`BeastLog`, `BeastLspInfo`, `BeastStarter`, `BeastWindow*`, `Review`), with three different argument-parsing styles. Nothing lists them together and there is no shared completion.

### Solution
`require("beast.command")` exposes `register(lib, spec)`. `:Beast` splits its arguments into lib, action and rest, runs the action, and completes level by level using Neovim's own `complete = function(arglead, cmdline, cursorpos)` hook. Libs keep their handler functions; only the registration moves.

Two shapes cover every current command:
- **Named actions**: `window` (maximize, equalize, toggle-autowidth), `lsp` (info), `review` (start, stop, status, propose).
- **`default` handler** that receives all remaining args and can supply its own `complete`: `log` (free-form filters) and `starter` (no args).

---

# Research

## Repo Search
- Searched for: `nvim_create_user_command`, `Beast(Log|LspInfo|Starter|Window)`, `:Review`, `subcommands`, `cmd =` in lazy specs, `module =` triggers.
- Found:
  - Definitions at `log/init.lua:152`, `libs/window/init.lua:144`, `libs/lsp/init.lua:120`, `libs/starter/init.lua:495`, `libs/review/init.lua:308`. `packer/triggers/cmd.lua` and `util/lsp.lua` also create commands but are not Beast commands (out of scope).
  - `log/cmd.lua` already has `run(args)` and a completer that takes the whole command line and drops word 1.
  - `review/init.lua` has a `subcommands` table that maps 1:1 to named actions, plus file completion for `propose`.
  - `docs/CODEMAP/{architecture,libraries}.md` mention the old names (the codemap is stale on window: only 3 commands exist, not the 7 listed). `beast/init.lua` has the `cmd = "Review"` lazy trigger and a comment about `:Review`.
  - **Lazy libs**: window and review load lazily (`WinNew` deferred; keys; `cmd = "Review"`); starter and lsp are eager. A lib that registers in its own `setup()` is therefore only known once loaded.
  - **Independent "is it loaded" check exists**: `lua/beast/libs/packer/state.lua` keeps `state.libs[<module>]` (every `packer.lazy` lib, with a `load` closure) and `state.loaded_libs[<module>]`; `state.load_lib(<module>)` loads one on demand. Keyed by module name, e.g. `beast.libs.window`.
- Reuse opportunity: Yes - `log/cmd.lua` run and completion logic, the review action functions, `Toast` for messages, and the packer's `state.libs` / `state.load_lib` for load-on-demand.

## Built-in / Existing Lib Check
- Checked: `nvim_create_user_command` (`nargs`, `complete` function with `arglead, cmdline, cursorpos`), `vim.startswith`, `vim.split`, `vim.fn.getcompletion` for file completion, `packer.lazy` triggers and `packer/state.lua`.
- Found: the built-in command and completion API covers everything. No parser library is needed. Packer state already answers "is this lib loaded / loadable".
- Decision: **Use** built-in command API, **Reuse** log and review logic and packer state, **Build** only the ~80-line registry/dispatcher. Matches the PM spec's "minimal, use Neovim built-ins" note.

---

# Architecture Changes
- New `lua/beast/command.lua`: registry, `register`, the `Beast` command, completion, error toasts. Requires nothing at load (no `Log`, no `Toast` global until an error is shown).
- New `test/command/command_spec.lua`: dispatcher and completion tests.
- Mod `lua/beast/init.lua`: create `Beast` before `Log.setup`; drop `cmd = "Review"` and update its comment. No per-lib registration here.
- Mod `lua/beast/log/init.lua`: replace `BeastLog` command with `register("log", { default = ... })`.
- Mod `lua/beast/log/cmd.lua`: completion takes `(args, lead)` instead of the whole line; header comment uses `:Beast log`.
- Mod `lua/beast/libs/window/init.lua`, `lsp/init.lua`, `starter/init.lua`, `review/init.lua`: replace their `nvim_create_user_command` with `Command.register(...)` inside their own `setup()`; expose `M.info` on lsp; review's action functions move to a table the registration uses.
- Mod `test/log/cmd_spec.lua`, `test/libs/review/*` if they invoke the old commands.
- Mod docs: `docs/CODEMAP/architecture.md`, `docs/CODEMAP/libraries.md`, `docs/development/lib-conventions.md` (new "commands" rule: register through `Command`, never `nvim_create_user_command`).

## Contract

```
Beast.Command.Action
  run:      fun(args: string[])
  desc?:    string
  complete? fun(args: string[], lead: string): string[]   -- args = finished words after the action

Beast.Command.Spec
  [action_name] = Action ...          -- named actions
  default?      = Action              -- used when the first word is not a named action; gets ALL words
```

- `register(lib, spec)` is called from the lib's own `setup()`. A lib that is not loaded has no entry, so it is absent from completion and from "Try:" hints (this is the PM spec's "active lib").
- Dispatch: `lib = args[1]`, `rest = args[2..]`. If `lib` is not registered but `state.libs["beast.libs." .. lib]` exists and is not in `state.loaded_libs`, call `state.load_lib(...)` once (its `setup()` registers the commands) and look again; if still unknown, toast the usage. Then: if `spec[rest[1]]` exists run it with `rest[2..]`; elseif `spec.default` run it with `rest`; else toast the usage (PM spec STATE 4). The dispatcher never knows any lib's actions.
- Completion only lists registered (loaded) libs. A not-yet-loaded lazy lib completes only after it loads; typing its full name still works through the load-on-demand step.
- Completion: level 1 libs; level 2 action names (plus `default.complete` results when a default exists); deeper the matched action's (or default's) `complete`. All results filtered with `vim.startswith(c, lead)`.
- Parsing the typed line: take `cmdline:sub(1, cursorpos)`, strip through the `Beast` word, split on whitespace; `lead` is empty when the line ends in a space. Covered by tests (also with a modifier prefix such as `:silent Beast`).
- Handlers close over the lib's own `M` (the lib is already set up when it registers), so no `require` is needed in handlers.

## Implementation Phases

## Phase 1: Core and log - smallest slice with a real consumer
1. **Registry and dispatcher** (File: `lua/beast/command.lua`)
   - Action: implement `register`, `setup` (creates `Beast` with `nargs = "*"`, `complete`, `desc`), dispatch, completion, error toasts via `Toast`.
   - Why: the one new piece of code.
   - Depends on: None
   - Risk: Low
2. **Tests first** (File: `test/command/command_spec.lua`)
   - Action: lib/action/default dispatch, unknown lib, unknown action, missing action, completion at each level, trailing-space and mid-word cases, `:silent Beast` prefix, handler receives the right args.
   - Why: completion parsing is the fiddly part.
   - Depends on: Step 1
   - Risk: Low
3. **Wire in `beast.setup`** (File: `lua/beast/init.lua`)
   - Action: `require("beast.command").setup()` immediately before `Log.setup`.
   - Why: Log registers during its own setup, so the registry must exist.
   - Depends on: Step 1
   - Risk: Low
4. **Move log** (Files: `lua/beast/log/init.lua`, `lua/beast/log/cmd.lua`, `test/log/cmd_spec.lua`)
   - Action: remove `BeastLog`; `register("log", { default = { run = cmd.run, complete = cmd.complete, desc = ... } })` before the writable check (same position as today). Change `cmd.complete(line)` to `(args, lead)` and update its spec.
   - Why: log already owns free-form parsing; it keeps it.
   - Depends on: Steps 1-3
   - Risk: Medium (completion contract change)

## Phase 2: window, lsp, starter
1. **window** (File: `lua/beast/libs/window/init.lua`)
   - Action: delete the three `BeastWindow*` commands; in `setup()` register `maximize`, `equalize`, `toggle-autowidth`.
   - Why: commands exist only while the lib is loaded; load-on-demand covers the first call.
   - Depends on: Phase 1
   - Risk: Medium
2. **lsp** (File: `lua/beast/libs/lsp/init.lua`)
   - Action: delete `install_commands`; expose `M.info()` (the current notify of `build_info()`); register `info`.
   - Depends on: Phase 1
   - Risk: Low
3. **starter** (File: `lua/beast/libs/starter/init.lua`)
   - Action: delete `BeastStarter`; register `{ default = { run = M.open } }`.
   - Depends on: Phase 1
   - Risk: Low

## Phase 3: review
1. **review** (Files: `lua/beast/libs/review/init.lua`, `lua/beast/init.lua`)
   - Action: delete `:Review`; in `setup()` register `start`, `stop`, `status`, `propose` (with file completion via `vim.fn.getcompletion(lead, "file")`); drop `cmd = "Review"` from the lazy spec; update the usage string to `Beast review ...`.
   - Why: with the `cmd` stub gone, the dispatcher's load-on-demand is what loads review for `:Beast review start`.
   - Depends on: Phase 1
   - Risk: Medium (review also auto-starts when `review.enabled`; unchanged)

## Phase 4: docs
1. **Docs** (Files: `docs/CODEMAP/architecture.md`, `docs/CODEMAP/libraries.md`, `docs/development/lib-conventions.md`)
   - Action: replace old command names; add the `Command` module to the core list; add the commands rule to the lib conventions. CHANGELOG is not touched.
   - Depends on: Phases 1-3
   - Risk: Low

---

# Testing Strategy
- Headless: `make test TEST_FILE=test/command` (new); `make test TEST_FILE=test/log` and `test/libs/review` stay green.
- Bench: no hot-path lib is touched. Check startup does not regress: `Command.setup` plus five `register` calls only build tables; run the existing startup bench once before and after (see `docs/development/benchmarking.md`).
- Manual (PM spec scenarios, in a real nvim via `NVIM_APPNAME=BeastVim`):
  - Scenario 1: `:Beast <Tab>`, `:Beast window <Tab>`, run `maximize` on a fresh start (window not yet loaded: proves load-on-demand).
  - Scenario 2: `:Beast starter`.
  - Scenario 3: `:Beast log`, `log packer level=warn`, `log set finder debug` with completion.
  - Scenario 4: typos in lib and action.
  - Scenario 5: lib not wired is absent from completion.
  - Scenario 6: `:BeastLog`, `:Review` give Vim's not-a-command error.
  - Also `:Beast review start` on a fresh start (review not yet loaded) and `propose` file completion.

# Success Criteria
- [x] All PM spec success criteria.
- [x] `grep -rn nvim_create_user_command lua/beast` shows only `command.lua`, `packer/triggers/cmd.lua` and `util/lsp.lua`.
- [x] `:Beast window maximize` and `:Beast review start` work as the very first action in a fresh session.
- [x] `make test` passes, including new `test/command`.
- [x] No old command name remains in code, comments, or docs (except historical specs and the changelog).
- [ ] Startup bench shows no regression.

# Open Questions
None. "Active lib" in the PM spec means loaded; completion lists loaded libs by design. One PM spec wording conflict is flagged to the user (scenario 1 assumes window is already loaded on a fresh start).

## Completed

2026-12-14. Phase 1 core module and log, Phase 2 window/lsp/starter, Phase 3 review, Phase 4 docs.

- `a88dbf8` feat(command): add :Beast <lib> <action> and move :BeastLog to :Beast log
- `69285d0` feat(window): move window commands to :Beast window
- `065280e` feat(lsp): move :BeastLspInfo to :Beast lsp info
- `ffc1a58` feat(starter): move :BeastStarter to :Beast starter
- `f8547cd` feat(review): move :Review to :Beast review and drop the cmd lazy trigger
- `b4803be` docs(command): document :Beast and the lib command convention

Verified: `make test` 2094 passed (new: 12 command, 3 window, 1 starter, 3 review, 1 lsp), `stylua --check` clean. Real session (full config, `NVIM_APPNAME=BeastVim`): `:Beast` completes loaded libs, `:Beast window equalize` loads window on demand and then completes its three actions, `:Beast review status` works, no old command exists. NOT done: the startup bench comparison (criterion left unchecked); the codemap was hand-patched for the touched lines, not regenerated with `update-codemap`.
