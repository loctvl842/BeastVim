---
name: lsp-nvim-013
description: The language-server library requires Neovim 0.13, leaves a trace in the log, shows its warning as a Toast, replaces a server's settings when it is registered again, and passes shared capabilities the native way
generated: 2026-12-25
---

# Summary

The language-server library (the part that registers servers and decides what they are told about the editor) is brought up to Neovim 0.13: its health check expects 0.13, it writes its lifecycle to the shared log, its one warning is a Toast, registering a server twice now replaces the first settings instead of mixing them, and the editor features every server is told about are handed over in the native way.

---

# Problem

**The health check is out of date.** It still accepts Neovim 0.11 and 0.12 and calls them fine or "recommended", while the rest of the config already needs 0.13.

**The library leaves no trace.** When a server does not start, or a big file is let go by the language server, nothing says so. The only message is one warning, shown as a plain notification.

**Registering a server twice mixes the settings.** A second registration with the same name keeps leftover settings from the first one, and the library's own comments say Neovim cannot do better. On 0.13 it can.

**Hand-made plumbing for shared capabilities.** Every server gets a private copy of the editor's capabilities plus a hook to refresh them. A server that brings its own capabilities does not receive what other plugins contributed (for example completion).

## Why now

0.13 documents the native way for each of these, and the earlier steps of the upgrade (mason tests, Toast, log) are in place.

---

# Changes

Ships in this order, one phase each. Covers proposals P1, P4, P5, P2 and P6. The native root lookup (P7) is a separate spec: lsp-native-roots.

## Change 1 - Health check expects 0.13 (P1)

**Today**: `:checkhealth` says "ok" on 0.12, "warning" on 0.11.

**After**:

```
beast.libs.lsp
- OK Neovim >= 0.13
- ERROR Neovim 0.13+ required        (on older versions, checks stop)
```

Behavior otherwise unchanged. Comments that mention 0.12 are corrected.

## Change 2 - The warning is a Toast (P4)

**Today**: adding a capabilities contributor after a server has already connected shows a plain notification.

**After**: the same words as a Toast titled "LSP".

```
┌─ LSP ───────────────────────────────────────┐
│ capabilities contributor added after a      │
│ client connected; already-attached clients  │
│ won't see it ...                            │
└─────────────────────────────────────────────┘
```

Same warning level and wording. `:Beast lsp info` is unchanged (it stays a multi-line notification).

## Change 3 - The library writes to the log (P5)

**Today**: nothing is logged.

**After**: `:Beast log lsp` shows the lifecycle:

```
12:04:11 I lsp  server registered      name=lua_ls
12:04:11 D lsp  server skipped         name=ruff
12:09:30 I lsp  client detached, big buffer  name=lua_ls buf=12
12:10:02 W lsp  late capabilities contributor
12:12:40 I lsp  server unregistered    name=lua_ls
```

A server whose "should I start" check says no is a debug line (off by default). Nothing is logged while a file is being opened or while capabilities are being worked out: only once per registration or detach.

## Change 4 - Registering a server again replaces its settings (P2)

**Today**: the second registration is mixed into the first. Settings removed from the second call stay.

**After**: the second registration replaces the first. Settings only in the first call are gone.

**This is a behavior change.** A plugin that registers the same server twice and relies on the second call adding to the first will lose the first call's settings. Servers registered once are unaffected.

## Change 5 - Shared capabilities the native way (P6)

**Today**: each server registered without its own capabilities gets a private copy plus a refresh hook. Late contributors reach servers that start afterwards through that hook. A server that brings its own capabilities gets none of the contributions.

**After**: shared capabilities are set once for all servers and updated when a contributor is added. A server that starts after the contributor was added gets them. A server with its own capabilities now receives the contributions too, merged with its own.

**Behavior change** (small): a server's own capabilities no longer hide what other plugins contributed. A contributor that is a function is read when it is added, not when the server starts.

---

# Scenarios

## 1 - Health check on 0.13

```
Step 1: run :checkhealth beast.libs.lsp on Neovim 0.13
  "OK Neovim >= 0.13", then the usual list of servers and clients.
```

## 2 - Server registered once (nothing changes)

```
Step 1: a language plugin registers a server and opens a file
  The server starts as before. `:Beast log lsp` has "server registered".
```

## 3 - Server registered twice

```
Step 1: a plugin registers "foo" with filetypes {a, b} and a setting X
Step 2: the same plugin registers "foo" again with filetypes {c}
  Before: the server works for a, b and c with setting X.
  After:  the server works for c only; setting X is gone.
```

## 4 - A server with its own capabilities

```
Step 1: the completion plugin contributes capabilities
Step 2: a server that declares its own capabilities starts
  Before: the server never hears about completion.
  After:  it is told about completion and its own capabilities together.
```

## 5 - Contributor added after the first server connected

```
Step 1: a server is already running
Step 2: a plugin adds a contributor
  A Toast "LSP: capabilities contributor added after a client connected ..."
  explains that the running server will not see it; servers that start
  later will. `:Beast log lsp` has "late capabilities contributor".
```

## 6 - Big file

```
Step 1: open a very large file with a server that is already running elsewhere
  The server lets go of that buffer; others stay attached.
  `:Beast log lsp` has "client detached, big buffer name=... buf=...".
```

---

# Behavior Rules

- Wording and warning level of the one warning stay; only its look changes.
- Opening a file never writes to the log from the library, and capabilities are not logged.
- Servers registered once, with no contributors changing later, behave exactly as before.
- The two behavior changes (Changes 4 and 5) are the only visible differences; both can be reviewed on their own in the dev spec, last in the order.

---

# Success Criteria

- [ ] Health check expects 0.13 and errors below it
- [ ] The late-contributor warning is a Toast titled "LSP", same words
- [ ] `:Beast log lsp` shows the lines above and nothing on file open
- [ ] Registering a server twice leaves only the second call's settings
- [ ] A server with its own capabilities also receives contributed capabilities
- [ ] A contributor added late still reaches servers that start afterwards
- [ ] Existing tests pass, new tests cover Changes 4 and 5
- [ ] No bench regression (the capabilities bench stays at about 167 us)

---

# Out of Scope

- How a server's project root is found (own spec: lsp-native-roots).
- The Mason install flow (own spec: mason-nvim-013).
- Folding text, completion, formatting and other 0.13 language-server additions: nothing in this library uses them.
- Removing a server's settings entirely: Neovim still cannot do it.
