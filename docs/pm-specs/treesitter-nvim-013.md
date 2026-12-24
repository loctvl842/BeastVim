---
name: treesitter-nvim-013
description: Neovim 0.13 upgrade of the treesitter lib - cleanup of old-version code, builtin downloads and options, and a public API for the sticky context highlights
generated: 2026-12-24
---

# Summary

The treesitter lib (syntax colors, folds, smart indent, sticky context header, parser downloads) moves to Neovim 0.13 as its minimum version and uses what 0.13 gives it: a bundled `diff` parser, Lua functions as indent and fold rules, a builtin downloader and a public way to read highlight captures. Almost nothing changes on screen. The one visible change is the wording of the parser install messages.

---

# Problem

Nothing is broken today: 9 of 9 lib tests pass on 0.13.0 and there are no deprecation warnings. The cost is in the code the user cannot see but pays for:

- Code written for Neovim versions older than the one in use, which can never run, and a health check that still says "0.12".
- A parser download that is pinned and can never be reached, because 0.13 ships that parser.
- Parser install messages that bypass the toast system, and an install failure that leaves no trace to diagnose later.
- Hand-written download and file cleanup code where Neovim now has builtin equivalents.
- The sticky context header copies colors by reaching into private parts of Neovim's highlighter.

## Why now

0.13 is the minimum version for the other upgraded libs (explorer, finder, git, messages). Each of these changes needed 0.13 to become safe or possible. Measured on 0.13.0: indent and fold rules as Lua functions cost 0.1 ms and 0.2 ms where the string form costs 0.4 to 0.8 ms and 0.5 to 1.4 ms.

---

# Changes

Order is the order they ship, one phase each. Covers proposals P1 to P5 and P7 to P9 of the review. P6 is deferred.

## Change 1 - Remove code for older Neovim versions (P1)

**Today**: the sticky header and its color copy carry fallback branches for Neovim 0.9 and 0.10 and a reference to a renamed API. The health check says "Neovim 0.12+ required".

**After**: one path in each place. The health check says 0.13.

```
:checkhealth beast.libs.treesitter

beast.libs.treesitter
- OK Neovim >= 0.13
- OK Treesitter library enabled
```

Behavior unchanged otherwise.

## Change 2 - Stop pinning the diff parser (P2)

**Today**: the lib lists a specific `diff` parser revision that it would download if no `diff` parser existed. On 0.13 one always exists.

**After**: the list entry is gone. Diff previews in the finder and git views use the parser that ships with Neovim. Behavior unchanged.

## Change 3 - Builtin folder creation and removal in the installer (P4, P5)

**Today**: the installer creates and removes folders through Vimscript helpers and hides failures. A language with no upstream query files leaves an empty folder behind in the install directory.

**After**: builtin Lua calls are used, and a folder that received no files is removed.

```
Before:  site/queries/definitely_not_a_lang_xyz/   (empty)
After:   (no such folder)
```

Behavior unchanged for languages that have queries.

## Change 4 - Builtin downloads (P8)

**Today**: query files and parser archives are downloaded by starting the `curl` tool by hand, with extra code to delete the empty file that a failed download leaves.

**After**: the builtin downloader is used. It retries 3 times as before, and a failed download leaves no file. Speed is the same (measured 338 ms against 307 ms, within noise). Behavior unchanged.

## Change 5 - Install messages through toasts, errors into the log (P3)

**Today**: the three install messages are plain Neovim notices. A failed install shows the whole raw error on screen and nowhere else.

**After**: the same three moments show as toasts, and the full error is written to the BeastVim log.

```
STATE 1 - install starts (toast, info):
  ┌──────────────────────────────┐
  │ Installing lua parser...     │
  └──────────────────────────────┘

STATE 2 - install done (toast, info):
  ┌──────────────────────────────┐
  │ Parser installed: lua        │
  └──────────────────────────────┘

STATE 3 - install fails (toast, warning; full error is in the log):
  ┌──────────────────────────────────────┐
  │ Failed to install parser for 'lua'   │
  └──────────────────────────────────────┘
```

Exact wording is decided in the dev spec; the three moments and their levels stay.

### Scenarios

#### 1 - A parser installs

```
Step 1: Open a file whose parser is configured but missing.
  A toast says the parser is installing. Editing is not blocked.

Step 2: The download and build finish.
  A toast says the parser is installed. Colors appear in the open file.
```

#### 2 - A parser fails to install

```
Step 1: Open a file whose parser cannot be built (no network, no compiler).
  A toast says the install started.

Step 2: The install fails.
  A short warning toast names the language. No raw error text on screen.

Step 3: Open the BeastVim log.
  One error entry names the language and holds the whole error.

Step 4: Open another file of the same language later.
  The install is tried again.
```

## Change 6 - Indent and fold rules as Lua functions (P7)

**Today**: each buffer's indent and fold rule is a Vimscript string that calls into Lua for every line.

**After**: the rule is the Lua function itself. Same indent and fold results, lower cost per line (0.1 ms against 0.4 to 0.8 ms to re-indent 930 lines).

```
:set indentexpr?
Before:   indentexpr=v:lua.require'beast.libs.treesitter.indent'.indentexpr()
After:    indentexpr=<Lua ...>
```

Behavior unchanged. The rule must still be in place after `:e` re-opens the buffer.

## Change 7 - Sticky context colors through the public capture API (P9)

**Today**: the sticky header copies the code's colors by reading private parts of Neovim's highlighter.

**After**: it asks `get_captures` for the colors of the visible header lines. The header looks identical: same colors, same layering, same behavior with injected code such as a code block inside Markdown.

```
STATE - sticky header over a Lua function (identical before and after):
  ┌────────────────────────────────────────┐
  │ function M.handler(input, opts)        │  <- keyword, name, params colored
  │   if input ~= nil then                 │
  ├────────────────────────────────────────┤
  │  ...scrolled code...                   │
```

This change has a small measured cost on a micro probe (29.3 us against 24.7 us for 3 lines, about 5 us per header range, whole header render is 106 us). It was chosen on purpose for the public API. The dev spec must prove the header is unchanged with a side-by-side comparison on Lua, a Markdown code block and TSX, and must record the benchmark before and after.

### Scenarios

#### 3 - Header colors are unchanged

```
Step 1: Open a long Lua file and scroll inside a function.
  The header shows the function line, colored as the code is.

Step 2: Open a Markdown file and scroll inside a fenced Lua block.
  The header line inside the block uses the Lua colors.

Step 3: Open a TSX file and scroll inside a component.
  Tag and keyword colors match the code below.
```

#### 4 - A buffer without highlighting

```
Step 1: Open a file with no parser and a syntax-only filetype.
  The header, where one exists, keeps using syntax colors as today.
```

## Change 8 - Tracker update

Row for the lib in the upgrade tracker is set to done, with the deferred and rejected items and their reasons. Not visible to users of the editor.

---

# Behavior Rules

- Neovim 0.13 is the minimum version.
- Syntax colors, folds, smart indent, the sticky header and parser downloads behave as before. Only install message wording and the log entry change.
- A failed install never shows raw error text on screen; the whole error is in the log.
- The three install messages keep their moments and levels (info, info, warning).

---

# Success Criteria

- [ ] The lib tests still pass (9 of 9 today), plus the new tests: failure path of the install, the indent and fold rule holds after `:e`, and header highlight parity.
- [ ] `:checkhealth beast.libs.treesitter` reports Neovim >= 0.13 and no warnings that were not there before.
- [ ] No deprecation warnings (`:checkhealth vim.deprecated` stays empty).
- [ ] Opening Lua, Markdown with a Lua block and TSX files looks the same as before (colors, folds, indent, sticky header).
- [ ] An install of a missing parser shows the info toasts; a forced failure shows one warning toast and one log entry.
- [ ] No folder is left empty in the parser query directory after a language with no upstream queries is opened.
- [ ] Context bench within the agreed margin: ContextGet near 24.9 us, RenderFull near 106 us (a small rise from Change 7 is expected and recorded), MultiWinTick near 440 us, and below the 2000 us threshold.

---

# Out of Scope

- Remembering which query files upstream does not have, so they are not requested at every start (P6): no visible gain, adds state on disk. Deferred.
- Removing the `c` and `lua` parser pins: dead the same way but not a 0.13 change.
- The `an`, `in`, `]n` selection keys that 0.13 adds by default: nothing to change in this lib (the `key` lib may want to list them).
- A cleaner way to refresh the query cache after a download: 0.13 has none; the existing refresh stays.
- Changing the colors, the header look or the install flow itself.
