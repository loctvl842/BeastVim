---
name: packer-logging
description: Packer records what it did and every failure it catches in the shared Log file, so a plugin that did not load can be explained after the fact
generated: 2026-12-13
---

# Summary
Packer (the plugin loader) starts writing to the shared log file through `Log`. After this, "why did plugin X not load?", "why is startup slow today?" and "what did that failed install say?" can be answered from the log, without reproducing the problem. What you see on screen (toasts, the Packer window) does not change.

---

# Problem

Packer is the part of BeastVim most likely to fail quietly, and it is the first thing to run at startup:

- **Errors live for a few seconds.** A plugin config error, a failed build or a failed install shows as a toast or message that disappears. If you were not looking, it is gone. The toast also shows only a short reason, not the full error with its traceback.
- **Some failures leave no trace at all.** A colorscheme that cannot be applied, a corrupt record of failed installs, an unwritable record file: today these are swallowed silently and you only notice a wrong colour or a plugin retried on every start.
- **No history of what happened.** You cannot tell afterwards which plugins were skipped because they failed recently, what triggered a lazy plugin to load, or what an update changed.

## Why now
`Log` exists and is usable (one shared rotated file, per-lib levels, `:BeastLog` to read it). Packer runs before every other lib, so it is the first lib that should use it, and it sets the pattern for the libs that follow.

---

# Target Behavior

Nothing new appears in the editor. The change is in the log file: Packer lines show up under the lib name `packer`.

## STATE 1 - A normal start (default level, info)

```
2026-12-13T08:10:00.101Z pid=8123 I beast   start  nvim=0.13.0 sha=c7e4511 cwd=/Users/me/project
2026-12-13T08:10:00.141Z pid=8123 I packer  setup done  plugins=34 eager=9 lazy=25 libs=22 skipped=0 failed=0 ms=38
```

One line per start, after all plugins are set up. Nothing is written per plugin while everything is healthy.

─────────────────────────────────────────
## STATE 2 - A plugin could not be installed

```
2026-12-13T08:10:00.420Z pid=8123 W packer  install failed  n=1 names=json err="vim.pack: `json`:\n  git clone failed ...(full error, all lines)"
2026-12-13T08:10:00.431Z pid=8123 I packer  setup done  plugins=34 eager=8 lazy=25 libs=22 skipped=0 failed=1 ms=335
```

Same toast as today ("Could not install json: ..."). The log keeps the whole error.

─────────────────────────────────────────
## STATE 3 - A later start skips the known-broken plugin

```
2026-12-13T09:30:00.140Z pid=8201 I packer  install skipped, retry window  n=1 names=json
2026-12-13T09:30:00.142Z pid=8201 I packer  setup done  plugins=34 eager=8 lazy=25 libs=22 skipped=1 failed=1 ms=37
```

─────────────────────────────────────────
## STATE 4 - A plugin's own code fails

```
2026-12-13T08:10:01.002Z pid=8123 E packer  plugin config failed  name=nvim-cmp err="...module 'cmp.foo' not found...\nstack traceback:\n\t..."
```

Same toast as today. The log has the full error with traceback.

─────────────────────────────────────────
## STATE 5 - Debug level: what loaded and why

Started with `BEAST_LOG=packer=debug`:

```
... D packer  plugin loaded  name=telescope.nvim trigger=cmd detail=Telescope ms=14
... D packer  plugin loaded  name=gitsigns.nvim trigger=event detail=BufReadPost ms=6
... D packer  lib loaded     name=beast.libs.finder trigger=keys detail=<leader>ff ms=9
... D packer  lib loaded     name=beast.libs.explorer trigger=module detail=beast.libs.explorer ms=3
```

One line each, only when the load really happens (never for a trigger that fires after the plugin is already loaded).

─────────────────────────────────────────
## STATE 6 - Actions in the Packer window

```
... I packer  plugin updated   name=gitsigns.nvim
... I packer  plugin deleted   name=old-plugin
... I packer  install retried  name=json ok=true
... E packer  update failed    name=gitsigns.nvim err="remote unreachable"
```

## STATE 7 - The whole screen: failed install, then :BeastLog packer

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ init.lua                                         ┌───────────────────────────┐│
│ 1  local M = {}                                  │ ⚠ Could not install "json"││
│ 2  ...                                           │   repository not found.   ││
│                                                  │   Skipped for now.        ││
│                                                  └───────────────────────────┘│
│ (toast unchanged, gone after a few seconds)                                   │
├──────────────────────────────────────────────────────────────────────────────┤
│ 08:10:00.420 W packer  install failed  n=1 names=json err="vim.pack: `json`.. │
│ 08:10:00.431 I packer  setup done  plugins=34 eager=8 lazy=25 libs=22 failed=1│
│ 09:30:00.140 I packer  install skipped, retry window  n=1 names=json          │
│ 09:30:00.142 I packer  setup done  plugins=34 eager=8 lazy=25 libs=22 skipped=│
├──────────────────────────────────────────────────────────────────────────────┤
│ beast.log [packer]                                            4 lines  100%  │
│ :BeastLog packer                                                              │
└──────────────────────────────────────────────────────────────────────────────┘
```

The bottom split is the existing `:BeastLog` view filtered to Packer. Warnings and errors are coloured by level; the toast above is exactly what is shown today.

─────────────────────────────────────────

---

# Scenarios

## 1 - Healthy start

```
Step 1: You start nvim with everything installed.
Step 2: :BeastLog packer shows one "setup done" line with counts and the time Packer took.
  No toast, no extra delay.
```

## 2 - A plugin could not be downloaded (happy path for diagnosis)

```
Step 1: You start nvim and the toast says: Could not install "json": repository not found.
  You dismiss it, keep working.
Step 2: Later you run :BeastLog packer level=W.
  You see the "install failed" line with the plugin name and the whole error from git.
Step 3: On the next start, :BeastLog packer shows "install skipped, retry window" so you know
  Packer did not try to download json again, on purpose.
```

## 3 - A plugin's config throws an error

```
Step 1: A toast shows "Error in config for nvim-cmp: ...".
Step 2: You did not read it in time. :BeastLog packer level=E shows the line with the
  plugin name and the complete error and traceback.
Step 3: The rest of the plugins load as before (behavior unchanged, only recorded).
```

## 4 - Why did this plugin load now?

```
Step 1: You start with BEAST_LOG=packer=debug.
Step 2: You press <leader>ff. :BeastLog packer shows a "lib loaded" line with
  trigger=keys detail=<leader>ff and the load time.
Step 3: Pressing it again writes nothing: the lib is already loaded.
```

## 5 - Failures that used to be invisible

```
Step 1: The colorscheme named in the config does not exist, or the file that remembers
  failed installs is corrupt or cannot be written.
Step 2: Nothing changes on screen (as today), but :BeastLog packer level=W now shows
  a line saying what happened, with the name and the error.
```

## 6 - A plugin depends on something that is missing or circular

```
Step 1: A plugin lists a dependency Packer does not know, or two plugins depend on each other.
Step 2: Same toast as today. The log has a WARN (unknown dependency) or an ERROR (circular),
  with the plugin and the chain, for example chain=a>b>a.
```

## 7 - Updating or deleting from the Packer window

```
Step 1: In the Packer window you press u on a plugin, later d on another.
Step 2: The log has one line per action with the plugin name, and an ERROR line with the
  full error if the action failed.
```

## 8 - Logging itself is broken or turned off

```
Step 1: The log folder is read-only, or you start with BEAST_LOG=*=off.
Step 2: Packer loads every plugin exactly as before, with the same toasts and the same
  startup time. Packer never depends on the log working.
```

---

# Behavior Rules

- **Screen output is unchanged.** Every existing toast and message stays as it is. The log is added next to them, never instead of them.
- **Errors are logged whole.** The complete error with traceback goes in the log, never a shortened or summarized one. Toasts may stay short.
- **Every error Packer catches is recorded once** where it is caught, at ERROR when it swallowed a failure, at WARN when it fell back to something else (skipped plugin, unknown dependency, unreadable failure record).
- **One event, one line.** A start with several failed installs writes one "install failed" line with the count and the names, not one line per plugin. No retry loop writes more than one line per episode.
- **Quiet when healthy.** At the default level a healthy start writes exactly one Packer line. Per-plugin and per-lib load lines exist only at debug.
- **Never on hot paths.** Triggers that fire often (events, keys, the module loader checking every `require`) write nothing themselves; only a load they actually cause can write a line.
- **No secrets.** Plugins are identified by name, not by their download address (an address could carry a token). Build commands log the command name, not the full command line.
- **Variable data goes in details, not the message.** Messages are fixed short phrases, so `:BeastLog packer` and grep find every occurrence.
- **Startup does not get slower.** Logging adds no measurable time to startup (checked with the startup benchmark, with logging on and with `BEAST_LOG=*=off`).

---

# Success Criteria

- [ ] A healthy start writes exactly one Packer line ("setup done") at the default level.
- [ ] A failed install writes one WARN line with the plugin names and the full error, and the toast is the same as before.
- [ ] A plugin config, init, build or lib setup error writes an ERROR line with the complete traceback.
- [ ] A later start that skips a known-broken plugin writes one "install skipped, retry window" line.
- [ ] With `BEAST_LOG=packer=debug`, each real lazy load of a plugin or lib writes one line with name, trigger and time; repeats write nothing.
- [ ] A missing colorscheme, a corrupt failure record and an unwritable failure record each write a WARN line (they were silent before).
- [ ] Unknown and circular dependencies are recorded with the plugin and the chain.
- [ ] Update, delete and retry from the Packer window write one INFO line each, and an ERROR line with the full error when they fail.
- [ ] With the log folder unwritable or `BEAST_LOG=*=off`, plugins load and toasts show exactly as before.
- [ ] The startup benchmark shows no regression.

---

# Out of Scope

- **Changing toasts or messages.** Some Packer messages still use the plain message line instead of a toast. Moving them to toasts is a separate cleanup; this spec only adds log lines next to them.
- **Per-plugin timing breakdown.** The Packer profile view already shows it; the log only carries the total and per-load times.
- **Logging inside plugins.** Only Packer's own actions are recorded, not what third-party plugins do.
- **Logging in other libs.** Each lib gets its own spec.
- **A log view inside the Packer window.** `:BeastLog packer` is the viewer.
