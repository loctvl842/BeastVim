---
name: explorer-013-cleanup
description: Explorer cleanup for Neovim 0.13, no duplicate directory listing on startup and no change anywhere else
generated: 2026-12-18
---

# Summary

Neovim 0.13 is now the minimum version, and it ships a built-in directory listing that opens whenever a folder is opened. This cleanup stops that listing from appearing next to the explorer, and tidies the explorer's internals for 0.13 without changing anything the user sees or does.

---

# Problem

Open Neovim on a folder (`nvim .`) and, since 0.13, two panels show the same folder: the explorer on the side, and Neovim's own built-in listing in the main area. The built-in listing was never part of the explorer and duplicates it. It also brings its own keys (open, split, go up, reload) that compete with the explorer's.

Separately, the explorer still carries leftovers from supporting older Neovim versions: fallbacks that never run any more, an old option name that 0.13 has renamed, and hand-written "is this file inside the project folder" checks that Neovim now provides. Nothing is broken, but each leftover is noise in a part of the config that is meant to stay minimal.

## Why now

0.12 is no longer supported, so those leftovers are dead weight and the duplicate listing is the one visible side effect of upgrading. Cleaning both up first gives the later explorer changes a clean base.

---

# Target Behavior

Only one thing changes on screen: starting Neovim on a folder.

```
BEFORE (0.13, today):  nvim .
┌──────────────┬───────────────────────────────────────┐
│ EXPLORER     │ /home/me/project/                      │
│  src/        │ ../                                    │
│  docs/       │ src/                                   │
│  README.md   │ docs/                                  │
│              │ README.md                              │
│              │   (built-in listing, same folder)      │
└──────────────┴───────────────────────────────────────┘

AFTER:  nvim .
┌──────────────┬───────────────────────────────────────┐
│ EXPLORER     │                                        │
│  src/        │   (empty main area, as before 0.13)    │
│  docs/       │                                        │
│  README.md   │                                        │
│              │                                        │
└──────────────┴───────────────────────────────────────┘
```

Everything else looks and behaves exactly as it does today:

```
STATE 1 — nvim README.md:
  Explorer and file open together, README.md highlighted in the tree.
  Same as today.

STATE 2 — open a file from another project:
  The explorer re-roots to that file's project and highlights the file.
  Same as today.

STATE 3 — open a prompt (new file, rename):
  Same inline prompt, same keys, same cancel behavior.
  Same as today.
```

---

# Scenarios

## 1 — Start on a folder

```
Step 1: Run `nvim .` (or `nvim /path/to/project`).
  The explorer opens on that folder.

Step 2: Look at the main area.
  It is empty. No second listing of the same folder.

Step 3: Press Enter on a file in the explorer.
  The file opens in the main area, as always.
```

## 2 — Start on a file

```
Step 1: Run `nvim src/main.lua`.
  The file opens, and the explorer opens beside it on the project.

Step 2: Press the explorer toggle key.
  The explorer closes. Press it again and it reopens at the same place.
```

## 3 — Open a folder from inside Neovim

```
Step 1: Type `:edit docs/` (a folder path).
  Neovim does not show its built-in listing. The main area does not
  become a folder listing.

Step 2: Use the explorer to move around.
  The explorer works as before. It is the way to browse folders.
```

## 4 — Everyday explorer use is unchanged

```
Step 1: Expand folders, collapse them, open files, split files.
  Same results as before.

Step 2: Create, rename, copy, cut, paste, delete a file.
  Same prompts, same messages, same results.

Step 3: Edit a file from another terminal.
  The tree updates like before (git badges still refresh on focus, same
  as today).

Step 4: Open a file that lives outside the current project.
  The explorer switches to that file's project, as before.

Step 5: Search with `/` in the explorer, jump to a result.
  Same as before.
```

## 5 — Files at the edge of the project folder (edge case)

```
Step 1: Open a file directly in the project's top folder.
  The explorer treats it as inside the project and highlights it.

Step 2: Open a file whose path only looks similar, for example a sibling
  folder `project-old/` next to `project/`.
  The explorer treats it as outside the project, exactly as before.

Step 3: Open a file through a shortcut (symlink) that points into the
  project, and one with a trailing slash in the path.
  The explorer decides inside or outside the same way as before.
```

---

# Behavior Rules

- The built-in folder listing never appears: not at startup, not for `:edit` on a folder.
- No explorer key, prompt, message, color or timing changes.
- Whether a file counts as "inside the project folder" gives the same answer as before in every case, including the project's top folder itself, similarly named sibling folders, shortcuts and trailing slashes.
- Rendering the explorer is no slower than before.
- Only Neovim 0.13 and newer are supported. There is no fallback for older versions.

---

# Success Criteria

- [ ] `nvim .` shows the explorer and an empty main area, with no second listing.
- [ ] `:edit <folder>` does not open the built-in listing.
- [ ] Every scenario above behaves the same as before the cleanup.
- [ ] The inside-or-outside decision matches the old behavior for the project top folder, a similarly named sibling, a shortcut and a trailing slash.
- [ ] All existing explorer tests pass.
- [ ] The explorer render benchmark shows no regression against the 0.13 baseline (about 520 microseconds for the standard tree).
- [ ] No deprecation warning appears from the explorer on Neovim 0.13.

---

# Out of Scope

- Live git badges without focusing Neovim, a logging and error handling pass, the notification style, async copy and delete, window pinning, and per-buffer project folders. These are separate steps of the same 0.13 upgrade, each with its own spec.
- Any change to other libraries.
- Keeping the built-in folder listing available as an extra browser. It is turned off on purpose.
