---
name: packer-nvim-013
description: Neovim 0.13 review of the packer lib - a faster first Packer window, no freeze after "update", notices through Toast, and cleanup of old compatibility code
generated: 2026-12-25
---

# Summary

Plugins are installed, loaded and updated exactly as today. This spec makes the Packer window and plugin manager faster and calmer: the first time the Packer window opens it no longer waits on git, pressing `u` on a plugin that is already up to date no longer freezes the editor, and every message the lib shows to the user comes through Toast like the rest of BeastVim. Behind the scenes it also removes code that only existed for old Neovim versions and adds tests where the lib had none. From now on the lib needs Neovim 0.13.

Covers proposals P8, P5, P2, P3, P1 and P4 of `nvim-0.13/proposals/packer.md`, in that shipping order. P9 (the install page with a logo) is split out into its own spec, `packer-install-logo`.

---

# Problem

- The first time the Packer window is opened in a session, the editor stops for about 140 milliseconds with 24 plugins installed. The window only needs the list of plugin names, but it asks git about every plugin (version, branches, tags) before drawing.
- In the Packer window, `u` on a plugin that has no update freezes the whole editor for about 0.8 seconds while the lib asks the plugin's server "are you reachable?". That is the most common result of pressing `u`. Nothing can be typed or clicked until the answer arrives.
- Messages about problems (a plugin that fails to load, a spec file that cannot be read, a build that fails) appear in two different styles: some as Toast, some as plain message-area text. The rest of BeastVim uses Toast.
- The lib carries code for Neovim versions BeastVim no longer runs, and only one of its parts has tests.

## Why now

Neovim 0.13 provides a task system (`vim.async`) that lets a probe run in the background and be stopped, and the review measured the two delays above. 0.13 is the base for BeastVim, so the old-version code has no remaining purpose.

---

# Changes

Each change is small enough to be one phase of the dev spec, in this order.

## Change 1 - Tests before changes (P8)

**Today**: only the "failed installs" memory has tests (14).
**After**: the parts that the next changes touch are covered first: which plugins the window considers installed, where a build step runs, the error for an unknown dependency, and the error for a spec that cannot be read. Behavior unchanged. These tests are written against today's behavior and must pass before and after each later change.

## Change 2 - Remove code for old Neovim versions (P5)

**Today**: the lib still contains an unreachable fallback for running build commands on Neovim without the modern process API, and uses an alias that Neovim 0.13 lists as deprecated.
**After**: both are gone, one way of doing each thing. Behavior unchanged.

## Change 3 - One place for the plugin folder (P2)

**Today**: five places rebuild the folder where `vim.pack` keeps plugins by joining strings, so each has to guess it right. The build step after an install or update recomputes the folder even though Neovim reports it in the event.
**After**: the build step uses the folder Neovim reports, and the other places ask one helper. Behavior unchanged: a build step runs in the same folder as before.

## Change 4 - Messages through Toast (P3)

**Today**: 27 messages use the plain message area, the rest of the lib uses Toast.

```
 Error in init for foo.nvim: ...        <- plain message area, can scroll away
```

**After**: the same text appears as a Toast with the title "BeastVim" at the same level (error, warning).

```
┌ BeastVim ───────────────────────────────┐
│ Error in init for foo.nvim: ...         │
└─────────────────────────────────────────┘
```

The wording does not change. A message raised very early in startup, before the editor is drawn (for example a spec file that fails to import), must still be seen. Every one of these messages also stays in the log, as today.

### Scenarios

#### 1 - A plugin's `init` function fails at startup

```
Step 1: Start Neovim with a plugin whose init function raises an error
  A Toast "Error in init for <plugin>: <error>" appears (error level).
  Startup continues and the other plugins load.
```

#### 2 - A spec file cannot be imported

```
Step 1: Start Neovim with a plugins file that has a syntax error
  A Toast "Failed to load specs from <module>: <error>" appears (warning level).
  The other plugins are still installed and loaded.
```

#### 3 - A plugin fails to load later

```
Step 1: Trigger a lazy plugin whose files are broken (key press, command, file type)
  A Toast "Failed to load <plugin>: <error>" appears (error level).
  Editing continues.
```

## Change 5 - Quicker first Packer window (P1)

**Today**: the first time the Packer window opens in a session, it waits about 140 milliseconds on git (24 plugins).
**After**: it asks only for the names, which takes about 0.1 milliseconds. The window shows the same plugins, in the same state. Behavior unchanged except that it opens faster.

### Scenarios

#### 4 - Open the Packer window for the first time

```
Step 1: Start Neovim, press <leader>p
  The window opens at once. Installed plugins show as installed.

Step 2: Close it and open it again
  Same, no delay either time.
```

## Change 6 - No freeze after "update" (P4)

**Today**: `u` on a plugin with no update shows nothing, then freezes the editor for about 0.8 seconds, then a Toast says "<plugin> is already up to date".

```
 Packer                                   <- u pressed
   conform.nvim   loaded                  ... editor frozen about 0.8 s ...
                                          Toast: conform.nvim is already up to date
```

**After**: the editor stays usable while the check runs. The same Toast appears when the answer arrives. The check can be stopped: closing the Packer window stops it, and pressing `u` again on the same plugin replaces it, so there is never more than one check per plugin and a check never reports after the window is gone.

```
 Packer                                   <- u pressed
   conform.nvim   loaded                  <- keys, scrolling, typing work
                                          Toast (about 0.8 s later): conform.nvim is already up to date
```

### Scenarios

#### 5 - Update a plugin that is already current

```
Step 1: Open the Packer window, put the cursor on a plugin, press u
  The editor does not freeze. You can move the cursor and scroll.

Step 2: Wait about a second
  Toast: "<plugin> is already up to date" (info level), as before.
```

#### 6 - Update a plugin whose server cannot be reached

```
Step 1: Go offline, press u on a plugin
  The editor does not freeze.

Step 2: When the check ends
  Toast: "Failed to update <plugin>: remote unreachable" (error level), as before.
```

#### 7 - Close the window while the check runs

```
Step 1: Press u, then close the Packer window right away (q)
  The check stops. No Toast appears afterwards, and no background git process is left running.
```

#### 8 - Press u twice

```
Step 1: Press u on a plugin, then press u again on the same plugin
  Only the second check reports. There is one Toast, not two.
```

#### 9 - A real update is available

```
Step 1: Press u on a plugin that has a new version
  Unchanged: the update runs, the Operations section shows it, no "up to date" Toast.
```

## Change 7 - Neovim 0.13 is the base

**Today**: the lib's declared floor is the version that introduced the plugin manager.
**After**: the lib requires Neovim 0.13, so Change 6 can use the task system. There is no fallback for older versions. Nothing changes for someone who already runs 0.13.

---

# Behavior Rules

- Plugins are installed, loaded, updated and deleted exactly as today. The lazy-load triggers (event, command, keys, module, file type, path), load order and dependencies, the early colorscheme, and the failed-install memory are not touched.
- The `build` option of a plugin still runs after an install or update, in the plugin's folder, with the same three forms (Ex command, shell command, function).
- Message wording, titles and levels are unchanged by Change 4. Only the way they are shown changes.
- Every caught problem is still written to the log, as today.
- The update check never blocks the editor, runs at most once per plugin, and never reports after the Packer window is closed.
- The Packer window's contents and key legend do not change.

---

# Success Criteria

- [ ] Plugins install, load, update and delete as before; failed-install memory and lazy triggers unchanged.
- [ ] The first Packer window opens without the roughly 140 ms git wait (about 0.1 ms to list names, 24 plugins).
- [ ] `u` on an up-to-date plugin does not freeze the editor (before: about 0.8 s), and the same Toast appears.
- [ ] Closing the window or pressing `u` again stops a running check; no stray git process remains.
- [ ] All 27 notices appear as Toast with the same text and level; an early startup error is still seen.
- [ ] No old-version fallback code and no use of the deprecated alias remains in the lib.
- [ ] Specs pass: 14 before, plus the new tests for Changes 1 to 6.
- [ ] No startup regression: before 38.45 ms mean (std 2.06), 56.0 ms wall.
- [ ] Tracker row for packer is `in progress` until `packer-install-logo` merges, with the deferred, dropped and rejected items in its notes. This PR is listed as its first scope.

---

# Out of Scope

- **The install page with a logo** (P9): its own spec, `packer-install-logo`, after this one merges. The look (variant B, logo and overall percent, damped smoothing) is already approved in `nvim-0.13/proposals/packer-install-page.html`. It still needs the logo file and a few window decisions.
- **"Update available" marker** (P6): deferred. A new feature that costs network time on every use. Revisit after the install page.
- **"Restore from lockfile" key** (P7): dropped. After an update the lockfile already holds the new version, so the key would do nothing.
- **Plugin manifest files (`pkg.json`)**: not used. The file belongs to each plugin's own repository, none of the 24 installed plugins ships one, and the `build` option already covers post-install steps.
- **The `:packupdate` and `:packdel` commands, the lockfile path option, and the other `vim.pack` options**: not needed, the lib already calls the Lua functions it needs.
- **Replacing the build step's callback with the task system**: kept as a plain callback, it is one step and never needs to be stopped.
- **Counting plugins with the iterator helper**: rejected. It is about 20 times slower than the loop already in use (40 ns against 805 ns for 25 entries), with no benefit.
- Other libs' notices and old-version code: their own runs.
