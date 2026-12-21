---
name: explorer-async-fs-ops
description: Pasting, deleting and trashing in the explorer no longer freeze Neovim, show progress, and can be cancelled
generated: 2026-12-21
---

# Summary
Pasting (copy or move), deleting and moving to the trash run in the background. The editor stays usable while a big folder is processed, a progress notice shows what is running and when it ends, the tree and git markers update when it finishes, and the operation can be cancelled.

---

# Problem

Paste a large folder (a `node_modules`, a build output, a copy of the docs) or delete one, and Neovim stops responding until the operation is done. The cursor does not move, nothing redraws, keys pile up. There is no sign that anything is happening and no way to stop it: if you picked the wrong folder you wait, or kill the terminal.

Small files are fine, which hides the problem until the one day it is a big folder.

## Why now
The explorer is also used next to coding agents that produce large trees. A frozen editor while a folder copies is the one moment the user most wants to keep looking at the project.

---

# Target Behavior

Small operations look exactly as today: they finish so fast that nothing extra is seen. Big ones show a progress notice and the editor keeps working.

```
STATE 1 — paste of a large folder is running (editor fully usable):

  ┌ Explorer ───────────────────────────────┐
  │ ⠹ Copying "node_modules" ...            │
  │   <Esc><Esc> in the explorer to cancel  │
  └─────────────────────────────────────────┘

  ▾ myproject
    ▸ lua
      node_modules     (copy)      <- source keeps its marker while running
      a.txt

─────────────────────────────────────────
STATE 2 — finished successfully:

  ┌ Explorer ───────────────────────────────┐
  │ ✔ Copied "node_modules"                 │
  └─────────────────────────────────────────┘

  ▾ myproject
    ▸ lua
    ▸ node_modules
    ▸ node_modules_copy        M/U markers update as usual
      a.txt

─────────────────────────────────────────
STATE 3 — failed:

  ┌ Explorer ───────────────────────────────┐
  │ ✘ Copy failed: "node_modules"           │
  │   Permission denied                     │
  └─────────────────────────────────────────┘

─────────────────────────────────────────
STATE 4 — cancelled:

  ┌ Explorer ───────────────────────────────┐
  │ Copy of "node_modules" cancelled        │
  │ A partial copy may remain at the target │
  └─────────────────────────────────────────┘
```

---

# Scenarios

## 1 — Paste a large folder (copy)

```
Step 1: Copy a big folder, move to another folder, press paste.
  If the folder already exists there, the same rename prompt as today appears first.

Step 2: The copy starts. The progress notice appears.
  The explorer and every other window stay responsive: scroll, switch windows, edit files.

Step 3: The copy ends.
  Notice turns into a success line and fades. The destination folder shows the new entry and
  git markers update. The "(copy)" marker on the source is cleared.
```

## 2 — Paste a large folder (move)

```
Step 1: Cut a big folder, paste into another folder.
  A move inside the same disk is instant, as today (no notice needed).

Step 2: Move to another disk is a copy followed by removing the original.
  The progress notice shows "Moving ..." while it runs.

Step 3: Done.
  The original disappears from the tree, the new location appears, the "(cut)" marker is cleared.
```

## 3 — Delete a large folder

```
Step 1: Press delete on a big folder, confirm "Remove".
  Notice "Deleting "node_modules" ..." appears, the editor stays responsive.

Step 2: Done.
  The folder disappears from the tree, any open file from it is closed (the window shows the
  previous buffer, same as today), git markers update.
```

## 4 — Move to trash

```
Step 1: Press trash on a big folder, confirm "Move to Trash".
  Notice "Moving "node_modules" to trash ..." appears.

Step 2: Done.
  Same result as scenario 3. It can be restored from the system Trash, as today.
```

## 5 — Delete or trash several selected items

```
Step 1: Select three entries, delete, confirm.
  One notice for the whole batch: "Deleting 3 items ...".

Step 2: Done (or one failed).
  The ones that worked are gone from the tree. A failure names the item that failed and does not
  stop the others.
```

## 6 — Failure (permission denied, no space, destination vanished)

```
Step 1: Paste into a folder you cannot write to.
  Notice turns into an error line with the reason. Nothing is silently dropped.

Step 2: Tree is refreshed to show the true state on disk.
  The clipboard marker stays on the source, so the paste can be retried elsewhere.
```

## 7 — Cancel

```
Step 1: A large copy or delete is running. Press <Esc><Esc> in the explorer.
  The background process stops within a moment. Notice: "... cancelled".

Step 2: The tree refreshes to show what is actually on disk.
  A cancelled copy can leave a partial folder at the target; a cancelled delete can leave part
  of the folder. Nothing is rolled back automatically, the user sees the real state and decides.
  The clipboard keeps its marker for a cancelled paste so it can be redone.
```

## 8 — Start a second operation while one runs

```
Step 1: A big paste is running. Press delete (or paste again) on something else.
  The second one is refused with a short notice: "Another operation is running. Wait or cancel
  it with <Esc><Esc>." The first one is not disturbed.
```

## 9 — Close the explorer while an operation runs

```
Step 1: Close the explorer (toggle, close key) during a copy.
  The operation keeps running in the background. The progress notice stays, and the result notice
  appears when it ends. Reopening the explorer shows the up to date tree.
```

## 10 — Quit Neovim while an operation runs

```
Step 1: :qa while a copy or delete is running.
  The operation is stopped as Neovim exits (no orphan process is left behind). The folder may be
  partial, as in scenario 7.
```

## 11 — Small paste

```
Step 1: Paste a single small file.
  No visible notice and no delay: the result appears as quickly as today.
```

---

# Behavior Rules

- Only the running of the copy, move, delete and trash is moved to the background. The questions the user is asked (confirm delete, name already exists) are unchanged and happen before the work starts.
- One operation at a time. A second one is refused while one runs (scenario 8).
- Progress notice appears only if the operation lasts longer than a short moment, so quick operations do not flash a notice.
- The result is always reported: a success line, an error line with the reason, or a cancelled line. Failures also go to the log.
- The tree, the git markers and the clipboard markers update when the operation ends, not before. On failure the clipboard is kept so the user can retry; on success it is cleared as today.
- Buffers of deleted or trashed files are closed when the deletion has really happened, not while it is still running.
- Cancel is a key in the explorer (`<Esc><Esc>`, the same key that leaves search), only meaningful while an operation runs. When none runs, `<Esc><Esc>` behaves as today.
- A cancelled operation is never rolled back.
- Delete behaves as today for links: a symbolic link is removed, never followed into its target.

---

# Success Criteria

- [ ] Pasting or deleting a very large folder does not freeze Neovim: typing, scrolling and window switching keep working.
- [ ] A progress notice shows during long operations and is replaced by a success, error or cancelled line.
- [ ] After completion the tree and git markers show the true state; clipboard markers behave as in scenario 1, 2 and 6.
- [ ] Failures are reported with a reason and nothing is lost silently.
- [ ] `<Esc><Esc>` cancels a running operation and leaves no process running.
- [ ] A second operation while one runs is refused with a clear notice.
- [ ] Quitting Neovim leaves no background process.
- [ ] Small operations feel the same as today.

---

# Out of Scope

- Percentage progress or file counts: the notice is a spinner with the name only.
- Queueing several operations: refused instead, to keep ordering simple.
- Automatic rollback of cancelled or failed operations.
- Undo for delete.
- Creating, renaming and the existing prompts: unchanged.
