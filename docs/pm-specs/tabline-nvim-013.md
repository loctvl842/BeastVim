---
name: tabline-nvim-013
description: Neovim 0.13 review of the tabline lib - fix the stale tab number after moving a tab, close deleted files right away, and make the bar rebuild about 4x faster
generated: 2026-12-25
---

# Summary

The bar at the top (open files on the left, tab numbers on the right) keeps the right tab highlighted after a tab is moved, drops or renames a file the moment it is deleted or renamed outside Neovim, and rebuilds several times faster. The look and every other behavior stay exactly as today. Neovim 0.13 is now the minimum version for this part of the config.

---

# Problem

- **Moving a tab leaves the bar wrong.** Run the tab-move command or drag a tab with the mouse, and the bar keeps highlighting the old number. It fixes itself only when something unrelated happens (switching file, resizing).
- **Deleted and renamed files linger.** Delete or rename a file from another terminal, a git checkout, or another tool, and its entry stays in the bar until you click back into the Neovim window. Only then does the bar notice.
- **The bar does more work than it needs.** Every time the bar is rebuilt (switching file, resizing, new diagnostics) it looks up every file icon again, re-works every file name, and often asks for a redraw several times for one action. With 16 open files and file icons enabled, one rebuild costs about 319 microseconds. The existing speed test reports 49 microseconds, because it runs without file icons, so it has been under-reporting the real cost.

## Why now

Neovim 0.13 adds a tab-moved event and live file watching, which fix the first two problems directly. The speed work is the part of the review with the biggest measured gain, and it needs an honest speed test first so the gain can be proven.

---

# Changes

Eleven changes, in the order they ship. Most keep behavior identical; only Changes 3 and 11 (and the health message in Change 10) change what you can see. Numbers: baseline on Neovim 0.13.0, 16 open files, file icons on.

## Change 1 - An honest speed test (P9)

**Today:** the speed test runs without file icons and without diagnostics, and says 49 microseconds per rebuild.
**After:** it also loads file icons when they are installed, includes a case with 16 open files and a case with many diagnostics, and prints a clear marker when file icons are missing instead of quietly measuring less. Nothing the user sees in the editor changes.

## Change 2 - One redraw request instead of several (P5 + P11)

**Today:** one action can ask for the bar to be redrawn several times. Counted: switching to the next file 2 times, opening a file 3, deleting a buffer 3, five diagnostic updates in a row 5. Each request costs about 18 microseconds even when nothing changed. A few of these handlers are copies of each other, and one internal highlight name is spelled with a different letter case than its definition (it works, but only by luck).
**After:** all those places share one request. Several events in the same moment produce one redraw. The highlight name is spelled consistently. Behavior unchanged.

## Change 3 - A moved tab updates the bar (P1)

**Today:** after the tab-move command or a mouse drag, the old tab number stays highlighted.
**After:** the bar updates right away.

```
STATE 1 - three tabs, third one is current:
  ... files ...                              1  2 [3]

STATE 2 - after moving the current tab to the front:
  Today:   ... files ...                     1  2 [3]    (wrong, stale)
  After:   ... files ...                    [1] 2  3
```

## Scenarios (changes 3, 8 and 11)

### 1 - Move a tab to the front

```
Step 1: Open three tabs and stay on the third.
  The bar shows tab numbers 1 2 3 with 3 highlighted.

Step 2: Move the current tab to the front.
  The bar shows 1 2 3 with 1 highlighted, immediately.
```

### 2 - Drag a tab with the mouse

```
Step 1: Drag the second tab onto the third position.
  The highlighted number follows the tab to its new place, with no need to
  switch file or resize first.
```

### 3 - Closing a tab you are not on (regression check)

```
Step 1: On tab 3, close tab 1.
  The bar shows two tabs and the right one highlighted (works today, must keep working).
```

### 4 - A file is deleted from another terminal

```
Step 1: Two files are open, "a.txt" and "b.txt", and "a.txt" is current.
Step 2: In another terminal, delete "a.txt". Do not switch to the Neovim window.
  Within a couple of seconds, the "a.txt" entry disappears from the bar and
  the other file becomes current. Neovim does not show an extra prompt for a
  file that was removed and had no unsaved changes.
Step 3: Switch back to Neovim.
  Nothing else happens (the same cleanup on focus finds nothing left to do).
```

### 5 - A file is renamed in the same folder from another terminal

```
Step 1: "a.txt" is open. In another terminal run: mv a.txt c.txt
  Within a couple of seconds, the bar entry changes to "c.txt" and keeps its
  place, with no flicker to a new empty buffer.
```

### 6 - A deleted file has unsaved changes

```
Step 1: "a.txt" has unsaved edits (marked with a dot). Delete it from another terminal.
  The entry stays, still marked as modified, so the edits are not lost.
  Neovim shows its usual "file no longer available" warning.
```

### 7 - Other outside changes keep the usual prompts

```
Step 1: A file changes on disk while it also has unsaved edits in Neovim.
  Neovim shows exactly the same warning and choice it shows today.
```

### 8 - A file you renamed or retyped keeps the right icon

```
Step 1: Open "notes.txt" (text icon). Save it as "notes.lua".
  The bar entry shows the Lua icon at once.
Step 2: Change the file type of a buffer by hand.
  The icon follows the new file type.
```

## Change 4 - Cheaper reads of the open-file list (P3)

**Replaces:** the way the bar reads which files are open, their saved or unsaved state, and their manual order. One of these reads used to raise and catch an error on every rebuild when no file had been moved by hand.
Behavior unchanged (same files, same order).

## Change 5 - Faster file name tail (P12)

**Replaces:** the hand-written pattern that cuts a path down to its file name with the built-in path helper. Names such as `health://`, terminal names and git-view names must show exactly as today.
Behavior unchanged.

## Change 6 - Faster text width measuring (P10)

**Replaces:** the Vimscript width function with the faster built-in one everywhere the bar measures text (names, icons, labels, truncation). Text containing a tab character would measure differently, which file names and labels do not contain.
Behavior unchanged.

## Change 7 - Reuse file names between rebuilds (P8)

**Replaces:** re-working all "same name in two folders" labels on every rebuild with a reused result when the list of open file names has not changed. Edge-trimmed (shortened) cells must not leak their shortened text into the next rebuild.
Behavior unchanged.

## Change 8 - Reuse file icons between rebuilds (P7)

**Replaces:** looking up every icon on every rebuild with a reused result for the same file name and file type. The reused results are thrown away when the colorscheme or the dark/light background changes, and are capped in size. Icon width is stored with the icon so it is not measured again.
Behavior unchanged. This is the biggest speed gain: icon lookups are 213 of the 319 microseconds.

## Change 9 - Count diagnostics per open file (P4)

**Replaces:** reading every diagnostic of every file (including files not in the bar) and counting them by hand with the built-in per-file count. About 12x faster with 1000 diagnostics, about 4.5 microseconds slower with none. The bar's diagnostic numbers and colors stay the same.
Behavior unchanged. If the new speed test shows this is slower for the typical case, this change is dropped from the PR instead of shipping.

## Change 10 - Health check names the real minimum (P6)

**Today:** the health report says "Neovim >= 0.10".
**After:** it checks for and says Neovim 0.13, as the other upgraded parts of the config do.

```
Today:  OK  Neovim >= 0.10
After:  OK  Neovim >= 0.13
```

## Change 11 - Deleted and renamed files are handled right away (P2)

**Today:** the bar only cleans up deleted or renamed files when the Neovim window regains focus or a shell command finishes.
**After:** Neovim 0.13 notices the deletion by itself (its automatic file reloading now watches files), and the bar cleans up within a couple of seconds, while keeping the same focus and shell-command cleanup as a backup. See scenarios 4 to 7.

Candidate for its own spec and PR: this is the only change that visibly alters behavior and it touches a global Neovim event. You decided to keep it in this spec as the last, separately revertable step.

---

# Behavior Rules

- Neovim 0.13 is the minimum for the bar. Older versions are no longer supported here.
- A rebuild never changes what the bar shows, except for the corrections in Changes 3 and 11.
- A file with unsaved changes is never removed by the cleanup, as today.
- Files that never existed on disk (a new file you just named) are never treated as deleted, as today.
- For every outside file change other than "deleted", Neovim's own warning and choice appear unchanged.
- A cleanup request from several events at the same moment produces one redraw.

---

# Success Criteria

- [ ] Moving a tab by command or mouse updates the highlighted number at once (scenarios 1, 2, 3).
- [ ] An outside delete or rename shows in the bar within a couple of seconds, without focusing the window (scenarios 4, 5).
- [ ] A deleted file with unsaved changes stays in the bar with its warning (scenario 6).
- [ ] Other outside file changes keep Neovim's usual prompts (scenario 7).
- [ ] A renamed or retyped file shows the right icon (scenario 8).
- [ ] The bar looks identical to today in every other situation (behavior unchanged for Changes 2 and 4 to 9).
- [ ] The speed test includes file icons and diagnostics, and a cold rebuild with 16 open files drops from about 319 to about 67 microseconds (projected from prototypes, to be measured).
- [ ] No speed regression in the cached case (about 0.08 microseconds).
- [ ] All 59 existing tests still pass, plus new tests for scenarios 1, 4, 5, 6, 7, 8 and the reuse rules.
- [ ] The health report says Neovim 0.13.

---

# Out of Scope

- A per-file cell cache or an incremental open-file list: measured to save at most about 10 microseconds more, and adds more places to go stale.
- Skipping explicit redraws for events Neovim already redraws for itself: only verifiable in a real terminal, so a later follow-up.
- Deleting or renaming across folders (only same-folder rename is rewired, as today).
- Linux and Windows file-watching behavior: only macOS was verified in this review.
- Replacing the redraw command with Neovim's internal redraw call: the internal call is not a stable interface.
- Restoring a manual file order after `:restart`: belongs to the session review.
