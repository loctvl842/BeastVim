---
name: statuscolumn-nvim-013
description: Neovim 0.13 review of the statuscolumn lib - a faster gutter, and no empty gap in the command-line window
generated: 2026-12-27
---

# Summary

The gutter (diagnostic marks, line numbers, git marks, fold arrows) looks the same and draws with less work, above all in files with many changed lines. The command-line window loses the empty gap in front of every line.

---

# Problem

**A gap in the command-line window.** Neovim 0.13 turned the command history window (`q:`, `q/`) into a normal window. It now picks up the gutter settings of ordinary files, so every line starts with several empty cells between the `:` and the command.

**Wasted work on every screen refresh.** The gutter looks up every mark in the whole file each time the screen is drawn, although only the visible lines need one. In a new 5000-line file, where every line counts as added, that costs about 2 ms per refresh, including while scrolling. It also repeats the same questions about the window for every single line, and saves results that are never used again.

**Small stale things.** The health report says Neovim 0.10 is enough, and two internal declarations do not match what Neovim really uses. Nothing visible is wrong today.

## Why now

Neovim 0.13 is the floor for the libs already reviewed, and the command-line window change arrived with it.

---

# Changes

Order of shipping, one change per phase. The proposal numbers are those of the approved review.

## Change 1 - Health report matches the current setup (proposal P7)

**Today**: the health report says `Neovim >= 0.10`. Its "is the gutter switched on" line looks at whichever window is current, so it can warn although the gutter is set up.

**After**:

```
beast.libs.statuscolumn
- OK Neovim >= 0.13
...
beast.libs.statuscolumn - wiring
- OK statuscolumn wired to render()
```

On an older Neovim it reports an error saying 0.13 is required.

## Change 2 - Recognise diagnostic marks by their real internal name (proposal P6)

Replaces an outdated internal name used to tell diagnostic marks from other marks. Behavior unchanged: today they are still recognised by their colour names, which Neovim's diagnostics always use.

## Change 3 - Correct one internal declaration (proposal P5)

Replaces a wrong description of a Neovim internal that could corrupt memory in a case the gutter currently guards against. Behavior unchanged.

## Change 4 - Stop saving drawn lines that are never reused (proposal P1)

Removes the store of finished gutter lines: it was never read back in any situation tried. Behavior unchanged. The health report and the speed test no longer speak of "cache hits".

## Change 5 - Ask about the window once per refresh (proposal P3)

Replaces the per-line questions (is the gutter off here, are numbers on, how wide are they) with one question per window per refresh. Behavior unchanged.

## Change 6 - Look up marks only for visible lines (proposal P2)

Replaces the whole-file lookup with one lookup per visible line. The same marks show in the same places, and the strongest mark still wins when two share a line. Behavior unchanged.

| Marks in the file | Today, per refresh | After, 45 visible lines |
|---|---|---|
| none | about 0.0002 ms | about 0.01 ms |
| 500 | about 0.2 ms | about 0.02 ms |
| 5000 | about 1.9 ms | about 0.02 ms |

## Change 7 - No gap in the command-line window (proposal P4)

**Today**:

```
──────────────────────────────────
:      pwd
:      wq
:      echo 1
:      █
```

**After**:

```
──────────────────────────────────
:pwd
:wq
:echo 1
:█
```

The leading `:` (or `/`, `?`) stays. File windows above keep their full gutter.

### Scenarios

## 1 - Re-run an old command

```
Step 1: in a file, press q:
  The history window opens at the bottom. Each line starts ":" directly
  followed by the command. No numbers, fold or mark columns.

Step 2: move to an older command, edit it, press Enter
  The command runs and the history window closes.

Step 3: back in the file
  Line numbers, fold arrows and marks are exactly as before.
```

## 2 - Search history

```
Step 1: press q/ or q?
  Each line starts "/" or "?" directly followed by the pattern.
```

## 3 - Open a file from inside the history window

```
Step 1: press q:, then open a new split on a file (new in 0.13)
  The new window shows the file with its normal gutter.

Step 2: close both
  Nothing else changed.
```

## 4 - History window already open when the gutter switches on

```
Step 1: the gutter is set up while the history window is open
  The history window keeps its ":" and gets no gutter.
```

---

# Behavior Rules

- Only the command-line window loses its gutter. Every other window is as today.
- The command-line window never shows numbers, fold arrows, diagnostic or git marks.
- A gutter option you change yourself in a file window stays changed.
- Marks that appear, move or disappear show on the next screen refresh, as today.
- Big files keep showing line numbers only.

---

# Success Criteria

- [ ] `q:`, `q/` and `q?` show the command right after the leading character
- [ ] File windows look exactly as before, including diagnostics, git marks (staged and unstaged) and fold arrows
- [ ] With 5000 changed lines, a refresh costs under 0.1 ms more than with none (about 2 ms more today)
- [ ] Drawing one line is faster than on `main` (about 4.7 µs)
- [ ] A 200-line refresh is not slower than on `main` (about 0.94 ms)
- [ ] The health report asks for 0.13 and reports no false warning

---

# Out of Scope

- Click a fold arrow to open or close the fold: a new feature, would get its own spec.
- Opening a folder with `:edit` leaves an empty buffer with one line number: belongs to the file explorer.
- Command-line colouring breaking after the `vim` language files are downloaded: a problem in the syntax lib, found during this review, to be fixed separately.
- Keeping Neovim 0.12 working: 0.13 is the floor.

> Correction (2026-12-27, found during implementation): the "1.7 µs per line" and "0.37 ms per 200 lines" baselines came from a bench that rendered a buffer the lib ignores. With a bench that renders for real, `main` takes about 4.7 µs per line and 940 µs per 200 lines; this branch about 3.0 µs and 600 µs. The same applies to the Change 6 table: its figures are the mark lookup alone, not the whole redraw.
