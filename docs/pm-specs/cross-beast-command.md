---
name: cross-beast-command
description: One global Beast command with the shape "Beast <lib> <action>", replacing the separate Beast* commands
generated: 2026-12-14
---

# Summary
BeastVim gets one command, `:Beast`, used as `:Beast <lib> <action>`. It replaces the separate `:BeastLog`, `:BeastLspInfo`, `:BeastStarter`, `:BeastWindow*` commands and `:Review`, and completes with Tab at every level.

---

# Problem

Every lib invents its own command name. To use one you must remember its exact spelling (`BeastWindowToggleAutowidth`), and typing `:Beast` and pressing Tab lists a flat jumble of unrelated names. Some commands take sub-words (`:Review start`, `:BeastLog set ...`) and some do not, so each one feels different. There is no single place to discover what BeastVim can do.

## Why now
More libs are adding commands (log, review, window, lsp, starter). A single entry point with a fixed shape makes every command discoverable by Tab, keeps names short, and gives new libs an obvious way to add theirs.

---

# Target Behavior

The shape is always `:Beast <lib> <action> [args]`. Names are lowercase; multi-word actions use a dash.

```
:Beast log                          open the log
:Beast log packer                   only lines of the packer lib
:Beast log packer level=warn        filters combine, as before
:Beast log archives                 pick an archive
:Beast log set finder debug         change a lib's log level
:Beast window maximize
:Beast window equalize
:Beast window toggle-autowidth
:Beast lsp info
:Beast starter
:Beast review start
:Beast review propose <file>
```

A lib with a single purpose has no action (`:Beast starter`). A lib with free-form arguments (`log`) takes them directly after the lib name.

```
STATE 1 - Tab after ":Beast ":
  :Beast ▏
  ┌──────────┐
  │ log      │
  │ lsp      │
  │ review   │
  │ starter  │
  │ window   │
  └──────────┘
  Only libs that are active in this session appear.

─────────────────────────────────────────
STATE 2 - Tab after ":Beast window ":
  :Beast window ▏
  ┌───────────────────┐
  │ equalize          │
  │ maximize          │
  │ toggle-autowidth  │
  └───────────────────┘

─────────────────────────────────────────
STATE 3 - Tab deeper, completion belongs to the action:
  :Beast review propose src/▏      -> file names
  :Beast log set ▏                 -> lib names, then levels

─────────────────────────────────────────
STATE 4 - Unknown or incomplete input:
  :Beast windw
  ┌──────────────────────────────────────────────┐
  │ Beast: unknown lib "windw"                   │
  │ Try: log, lsp, review, starter, window       │
  └──────────────────────────────────────────────┘

  :Beast window
  ┌──────────────────────────────────────────────┐
  │ Beast window: needs an action                │
  │ Try: equalize, maximize, toggle-autowidth    │
  └──────────────────────────────────────────────┘

  :Beast
  ┌──────────────────────────────────────────────┐
  │ Beast: needs a lib                           │
  │ Try: log, lsp, review, starter, window       │
  └──────────────────────────────────────────────┘
```

Messages appear as toasts, like every other BeastVim message.

---

# Scenarios

## 1 - Discover and run a command by Tab

```
Step 1: Type ":Beast " and press Tab
  The list of active libs appears (STATE 1).

Step 2: Type "w", Tab, then Tab again
  ":Beast window " then the three actions appear (STATE 2).

Step 3: Pick "maximize" and press Enter
  The current window is maximized, exactly as the old :BeastWindowMaximize did.
```

## 2 - A lib with no action

```
Step 1: Run ":Beast starter"
  The start screen opens, as :BeastStarter did.

Step 2: Run ":Beast starter" followed by a space and Tab
  Nothing is offered; there is nothing more to type.
```

## 3 - Log keeps its free-form arguments

```
Step 1: Run ":Beast log"
  beast.log opens in a vertical split on the right.

Step 2: Run ":Beast log packer level=warn"
  Only warnings and errors from packer are shown.

Step 3: Run ":Beast log set finder debug"
  Finder logs at debug for this session. Completion offers lib names, then levels.
```

## 4 - Typo (error path)

```
Step 1: Run ":Beast windw maximize"
  A toast says: unknown lib "windw", and lists the valid libs.
  Nothing else happens.

Step 2: Run ":Beast window maximise"
  A toast says: unknown action "maximise" for window, and lists the valid actions.
```

## 5 - A lib that is turned off

```
Step 1: A lib is disabled in the config
  Its name does not appear in Tab completion.

Step 2: Run ":Beast <that lib> ..."
  A toast says: unknown lib, listing only active libs.
```

## 6 - Old commands are gone

```
Step 1: Run ":BeastLog" or ":Review start"
  Vim's normal "Not an editor command" error. The new equivalents are
  ":Beast log" and ":Beast review start".
```

---

# Behavior Rules

- `:Beast` is the only BeastVim command a user types. The old `Beast*` names and `:Review` no longer exist (no aliases).
- Lib names and action names are lowercase. Multi-word actions are dash-separated (`toggle-autowidth`).
- Matching is exact; there is no fuzzy or prefix matching on Enter. Tab completes prefixes.
- Completion works at every level: lib, action, then whatever the action itself offers (files, levels, lib names).
- Only libs that are active appear in completion and in the "Try:" hint.
- Each lib decides its own actions. A lib may have named actions, a single action with no name, or a single action that takes free-form arguments.
- Every command behaves exactly as its old command did; this change only renames how it is invoked.
- Errors and usage hints are toasts, never raw Vim errors.
- Each action has a one-line description, shown in the hint when the action is missing.

---

# Success Criteria

- [ ] `:Beast` + Tab lists the active libs; `:Beast window ` + Tab lists its three actions.
- [ ] `:Beast window maximize|equalize|toggle-autowidth` behave like the old three commands.
- [ ] `:Beast lsp info` and `:Beast starter` behave like the old commands.
- [ ] `:Beast log ...` accepts every form `:BeastLog` accepted, with the same completion.
- [ ] `:Beast review start|stop|status|propose <file>` replace `:Review`, with file completion on propose.
- [ ] A typo in lib or action shows a toast with the valid choices and does nothing else.
- [ ] A disabled lib is absent from completion.
- [ ] No old `Beast*` command or `:Review` remains; docs and help mention only `:Beast`.
- [ ] Startup time is unchanged (registering commands loads no lib code).

---

# Out of Scope

- Aliases for the old command names: this is a personal config, two ways to do everything is worse.
- Fuzzy or abbreviated matching of lib and action names: predictable beats clever.
- A `:Beast help` browser or interactive menu: Tab completion is enough for now.
- Commands created for other plugins (lazy-load stubs) and LSP server commands: not BeastVim commands.
- Key mappings: they keep working, only the command they call is renamed.
- Anything beyond routing and completion (history, favorites, per-user shortcuts): the command stays minimal and leans on Neovim's built-in command and completion behavior, so it feels like any other `:` command.
