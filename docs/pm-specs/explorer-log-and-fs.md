---
name: explorer-log-and-fs
description: Explorer leaves a trace in the log, shows the truth about unreadable folders, and uses Toast for its messages
generated: 2026-12-20
---

# Summary

The explorer starts writing to the shared BeastVim log (what it did, and what went wrong), stops showing files from a folder it can no longer read, and shows its messages as Toasts like the rest of the config.

---

# Problem

Three things are frustrating today.

**The explorer never says what it is doing.** When the tree jumps to another project, or the git badges do not update, there is nothing to look at. The explorer swallows its failures (git did not answer, a watcher did not start, a folder could not be read) without leaving any trace, so every "why did it do that" has to be guessed.

**The explorer can show files that are no longer there.** Expand a folder, then take away its permissions from another terminal (`chmod 000`). The explorer keeps listing the old files in that folder as if nothing happened, even though they cannot be opened.

**Its messages look different from everything else.** The explorer reports "Already exists", "Failed to delete" and similar through Neovim's plain message line, while the rest of BeastVim uses Toast.

## Why now

Later steps of the 0.13 upgrade (live git badges, async copy and delete) add more background activity. Without a log, those are hard to debug. The log and the honest folder listing are the base they stand on.

---

# Target Behavior

## The log tells the story of the explorer

Open it with `:Beast log`. Only the explorer's lines are shown here:

```
:Beast log explorer

12:04:11 I explorer  opened             path=/home/me/project
12:04:19 I explorer  re-rooted          path=/home/me/other buf=7 why=file outside root
12:04:31 I explorer  git refresh start  path=/home/me/other
12:04:31 I explorer  git refresh done   ms=38 n=12
12:05:02 W explorer  cannot read folder path=/home/me/other/private err=EACCES: permission denied
12:05:40 I explorer  closed
```

Letters are the level: `I` is info, `W` is a warning, `E` an error. Debug lines (`D`) are hidden unless you ask for them with `:Beast log set explorer debug`.

## An unreadable folder stops showing old files

```
BEFORE: sub2 was expanded, then its permissions were removed
┌──────────────────────────┐
│  PROJECT                 │
│   sub2/                  │
│     f.txt     (stale)    │
│   top.txt                │
└──────────────────────────┘

AFTER:
┌──────────────────────────┐
│  PROJECT                 │
│   sub2/                  │
│   top.txt                │
└──────────────────────────┘
(the folder shows no files, a warning is in the log)
```

## Messages are Toasts

```
BEFORE (plain message line):        AFTER (Toast, same words):
  Already exists: notes.md           ┌──────────────────────────┐
                                     │ Explorer                 │
                                     │ Already exists: notes.md │
                                     └──────────────────────────┘
```

---

# Scenarios

## 1 — A folder becomes unreadable while it is open (the bug)

```
Step 1: Open the explorer on /tmp/repro and expand sub2.
  sub2 shows f.txt.

Step 2: In another terminal run `chmod 000 /tmp/repro/sub2`.
  Within a moment the explorer notices a change.

Step 3: Look at the explorer.
  sub2 is still listed but shows no files. f.txt is gone from the tree.

Step 4: Run `:Beast log explorer level=W`.
  One warning: cannot read folder, path=/tmp/repro/sub2, permission denied.

Step 5: In the other terminal run `chmod 755 /tmp/repro/sub2`.
  The explorer shows f.txt again, without restarting.
```

## 2 — A folder is deleted while it is open (normal case)

```
Step 1: Expand sub in the explorer.
  sub shows its files.

Step 2: In another terminal run `rm -rf /tmp/repro/sub`.
  sub disappears from the tree. This works as it does today.

Step 3: Run `:Beast log explorer level=W`.
  Nothing. A deleted folder is normal, not a problem. With
  `:Beast log set explorer debug` the same event shows as a debug line.
```

## 3 — Expanding a folder that is already unreadable

```
Step 1: A folder `locked/` exists with no permissions.
  It is listed in the tree as usual.

Step 2: Press Enter on locked/.
  It opens with no files inside, and does not crash or hang.

Step 3: `:Beast log explorer level=W`.
  One warning with the folder path and the reason.
```

## 4 — Following a file into another project, and open and close

```
Step 1: Run `nvim .` in a project.
  Log: opened, path=...

Step 2: Open a file from a different project.
  The explorer switches to that project, as today.
  Log: re-rooted, with the new path, which buffer and why.

Step 3: Close the explorer.
  Log: closed.
```

## 5 — Git refresh leaves a trace

```
Step 1: Save a file.
  Git badges update as today.

Step 2: `:Beast log explorer`.
  A "git refresh start" line and a "git refresh done" line with how long it
  took and how many entries changed. If git fails (for example the folder is
  not a repository any more), one warning with the exit code.
```

## 6 — Live updates cannot start (error path)

```
Step 1: Open the explorer on a place where live watching is not possible
  (for example a folder on a network share).
  The explorer opens and works. The tree refreshes when you focus Neovim.

Step 2: `:Beast log explorer level=W`.
  One warning saying watching could not start for that folder.
```

## 7 — Messages are Toasts

```
Step 1: Create a file that already exists (press the create key, type an
  existing name).
  A Toast appears with the same words as before: "Already exists: notes.md".

Step 2: Try to rename, delete, copy or paste something that fails
  (for example delete a read-only folder).
  Each failure is a Toast with the same words, at the same level (warning
  or error), then it fades like other Toasts.
```

## 8 — Creating a file in a new folder path still works

```
Step 1: Create `docs/guides/intro.md` where docs/guides do not exist yet.
  Both folders and the file are created, and the tree shows them, as today.
```

---

# Behavior Rules

- The explorer's log lines use the log's normal levels: opened, closed, re-rooted and git refresh are info. A folder that cannot be read for a real reason (no permission and similar) is a warning. A folder that vanished is only a debug line.
- One line per user action or event, never one per keystroke. Nothing is logged while scrolling, moving the cursor, resizing or redrawing.
- A line carries the folder or file path and the reason, so it can be found with `:Beast log explorer`.
- A folder that cannot be read shows no files, and does not hide the real state with old entries. Making it readable again brings its files back.
- Existing messages keep their exact words and their level (info, warning, error). Only the way they appear changes, to Toast.
- Messages meant only for debugging (for example the node inspector) go to the log, not to a Toast.
- Opening a folder or expanding it feels as fast as before (the extra cost is a few thousandths of a millisecond).
- The explorer itself looks and behaves as before in every other way.

---

# Success Criteria

- [ ] After `chmod 000` on an expanded folder, the explorer no longer lists its old files, and a warning is in the log.
- [ ] After `chmod 755`, the files come back without a restart.
- [ ] Deleting a folder from outside makes it disappear, with no warning in the log at the default level.
- [ ] `:Beast log explorer` shows opened, re-rooted, git refresh and closed lines for the matching actions.
- [ ] A watcher that cannot start, and a failing git, each leave one warning and the explorer keeps working.
- [ ] Every explorer message appears as a Toast with the same words and level as before.
- [ ] Scrolling, moving the cursor and resizing write nothing to the log.
- [ ] Creating a file inside new folders still works.
- [ ] Explorer tests pass, and the render benchmark shows no regression (about 490 to 520 microseconds for the standard tree).
- [ ] Expanding a folder is at most a few microseconds slower than before.

---

# Out of Scope

- Updating git badges live without focusing Neovim, and watching git commits (a separate step).
- Copy, delete and trash without freezing the UI (a separate step).
- Pinning the explorer window and the project-folder-per-file feature (separate steps).
- A popup for every unreadable folder. It is only in the log, because background refreshes would make popups noisy.
- Changing the wording of any existing message.
