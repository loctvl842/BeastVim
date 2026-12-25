---
name: mason-nvim-013
description: Mason package installs leave a trace in the log, report problems as Toasts, and get tests that pin their behavior
generated: 2026-12-25
---

# Summary

When a language plugin asks for a tool to be installed (a language server, formatter, ...), BeastVim now writes what happened to the shared log, shows problems as Toasts like the rest of the config, and has tests that guard this install flow. The install behavior itself does not change.

---

# Problem

**A language server that never starts leaves no trace.** If a package name is wrong, or an install fails (no network, a broken download), the only sign is one short pop-up that disappears. Later, when the language server is missing in a file, there is nothing to look at to find out why.

**The messages look different from everything else.** The two problems it reports (unknown package, failed install) use Neovim's plain notification, with a hand-typed "[beast.mason]" in front, while the rest of BeastVim uses Toast.

**Nothing guards this flow.** It has several tricky cases (two plugins asking for the same tool at once, a package that is already installed, a registry that is not loaded yet) and no tests. A change here could silently stop language servers from starting.

## Why now

The 0.13 review of the language-server area changes the code around it (Toast and log conventions, tests first). This step is the base: tests first, then the two cleanups on top of them.

---

# Changes

Ships in this order, one phase each. Covers proposals P3, P4 and P5 of the mason and lsp review.

## Change 1 - Tests for the install flow (P3)

**Today**: no tests.

**After**: tests, using a pretend registry, cover: everything already installed (the callback runs right away), a package that has to be installed first (the callback waits), two requests for the same package (one install, both callbacks run), an unknown package (warning, the rest still go ahead), and a failed install (warning, callbacks still run).

Behavior unchanged. It ships first so the next two changes are checked.

## Change 2 - Problems are shown as Toasts (P4)

**Today**: an unknown or failed package shows a plain notification with a typed prefix:

```
[beast.mason] Unknown package 'lua-langauge-server'
[beast.mason] Failed to install 'stylua': <reason>
```

**After**: the same words as a Toast titled "Mason", without the typed prefix:

```
┌─ Mason ─────────────────────────────────────┐
│ Unknown package 'lua-langauge-server'       │
└─────────────────────────────────────────────┘
┌─ Mason ─────────────────────────────────────┐
│ Failed to install 'stylua': <reason>        │
└─────────────────────────────────────────────┘
```

Same level (warning), same wording. Nothing else is shown or hidden.

## Change 3 - The install flow writes to the log (P5)

**Today**: nothing is logged.

**After**: `:Beast log mason` tells the story. Variable data (package name, time, reason) is in the entry, not in the sentence:

```
:Beast log mason

12:04:11 I mason  install started   name=stylua
12:04:19 I mason  install done      name=stylua ms=8120
12:05:02 W mason  package unknown   name=lua-langauge-server
12:05:40 E mason  install failed    name=prettierd err=<whole error text>
12:06:01 W mason  registry reload forced
```

Rules: a package that is already installed writes nothing (it happens on every start). The error text is kept whole. A failed install is logged and also shown as the Toast from Change 2.

---

# Scenarios

## 1 - First install of a language server

```
Step 1: open a Lua file on a fresh machine (the server is not installed)
  Editing works as before; no extra messages.

Step 2: the install finishes in the background
  The language server starts. `:Beast log mason` shows
  "install started" and "install done name=lua-language-server ms=...".
```

## 2 - Everything already installed (every later start)

```
Step 1: open a Lua file
  The language server starts immediately. The log has no mason lines.
```

## 3 - Install fails

```
Step 1: open a file whose server cannot be downloaded (offline)
  A Toast "Mason: Failed to install '<name>': <reason>" appears.

Step 2: `:Beast log mason`
  "install failed name=<name> err=<whole error>" is there, so the
  cause can be found later even though the Toast is gone.
```

## 4 - Wrong package name in a language plugin

```
Step 1: a language plugin asks for a package that does not exist
  A Toast "Mason: Unknown package '<name>'". The other packages in
  the same request still install and their servers still start.

Step 2: `:Beast log mason`
  "package unknown name=<name>".
```

---

# Behavior Rules

- The wording and the level (warning) of the two messages stay the same; only the look (Toast, title "Mason") and the missing typed prefix change.
- Two plugins asking for the same package at the same time cause one install; both are told when it is done.
- A language server is only started after its tool exists, exactly as today.
- Nothing is logged for a package that is already installed.
- No secrets in the log; error text is kept whole.

---

# Success Criteria

- [ ] `:Beast log mason` shows install started, done, unknown and failed entries as above
- [ ] Unknown and failed packages show a Toast titled "Mason" with the same words as before, no typed prefix
- [ ] An already installed package writes no log line and shows nothing
- [ ] Tests cover the five cases of Change 1 and pass
- [ ] Behavior unchanged: language servers start at the same moment as before
- [ ] No bench regression (the language-server bench stays at about 167 us)

---

# Out of Scope

- Changes to the language-server library (own spec: lsp-nvim-013) and to how roots are found (own spec: lsp-native-roots).
- Install progress, retries or a Mason status Toast: not asked for.
- Changing which packages are installed or when.
