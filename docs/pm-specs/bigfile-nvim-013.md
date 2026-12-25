---
name: bigfile-nvim-013
description: Neovim 0.13 review of the bigfile lib - a faster check on special buffers and a health check that tells the truth
generated: 2026-12-25
---

# Summary

Big files keep being detected, announced and handled exactly as today. This spec makes two small improvements: the check that decides whether a buffer is a big file does less work on buffers that can never be one (empty buffers, the explorer, the finder and other plugin windows), and `:checkhealth` for the lib reports the right buffer and the same size unit as the "is large" notice. Nothing changes in day-to-day editing.

Covers proposals P3 and P1 of `nvim-0.13/proposals/bigfile.md`, in that shipping order. P2 (re-measuring the size limits) is deferred.

---

# Problem

- Several parts of BeastVim ask "is this a big file?" many times per redraw (the line-number gutter for each drawn line, indent guides, smooth scroll). For normal files the answer is remembered. For empty buffers and plugin windows it is not remembered, so the same questions are asked again every time, and one of them is slow compared with the rest.
- `:checkhealth` for the lib always says "current buffer: normal", even while you are looking at a big file, because the health report is itself a buffer and the lib checks that one.
- The "is large" notice reports sizes in decimal megabytes (like `ls` and the Finder), but the health check shows the size limit in binary megabytes. A file of 1.6 MB is announced as large while health says the limit is 1.5 MB.

## Why now

0.13 itself changes nothing in this lib, but the review measured these two leftovers. They are cheap to fix and make the lib's only diagnostic trustworthy.

---

# Changes

## Change 1 - Cheaper check for buffers that are never big (P3)

**Today**: every question about an empty buffer or a plugin window repeats the full set of checks, about 390 nanoseconds each time.
**After**: such buffers are ruled out after a quick look at their name (about 60 nanoseconds for an empty buffer, about 200 for a named plugin window). The answer is the same for every buffer. Behavior unchanged: big files are still detected at the same size and line length, announced once, and the same features are switched off.

## Change 2 - A truthful health check (P1)

**Today**: health shows the limit in a different unit than the notice, and always reports the health window as "normal".

```
:checkhealth beast.libs.bigfile

  beast.libs.bigfile
  - OK big when over 1.5 MB, or average line over 1000 characters
  - OK Toast available
  - switched off for a big buffer: breadcrumb, conceal, fold, git, lsp,
    matchparen, scroll, signs, treesitter
  - current buffer: normal                     <- always, even with a big file open
```

**After**: the limit uses the notice's unit, and the report lists the big buffers that are open.

```
:checkhealth beast.libs.bigfile

  beast.libs.bigfile
  - OK big when over 1.6 MB, or average line over 1000 characters
  - OK Toast available
  - switched off for a big buffer: breadcrumb, conceal, fold, git, lsp,
    matchparen, scroll, signs, treesitter
  - big buffers: big.txt (1.6 MB)
```

```
  - big buffers: none
```

### Scenarios

#### 1 - A big file is open

```
Step 1: Open a 1.6 MB file
  Notice: "big.txt (1.6 MB) is large. Some features are disabled."

Step 2: :checkhealth beast.libs.bigfile
  "big when over 1.6 MB, ..." and "big buffers: big.txt (1.6 MB)".
  The size in the notice and the size in health use the same unit.
```

#### 2 - Only normal files are open

```
Step 1: Open a small file, run :checkhealth beast.libs.bigfile
  "big buffers: none"
```

#### 3 - The feature is switched off

```
Step 1: The user sets enabled = false
Step 2: :checkhealth beast.libs.bigfile
  WARNING: disabled, no buffer is treated as big. (Unchanged.)
```

#### 4 - Plugin windows next to a big file

```
Step 1: Open a big file and the file explorer beside it
  The explorer and the empty scratch buffers are never listed as big.
  Scrolling, the gutter and indent guides behave as before.
```

---

# Behavior Rules

- A buffer is big when its file is over the size limit or its lines are very long on average. Both limits are unchanged.
- The notice appears once per open, with the same text.
- The health report lists only buffers that are loaded and big; unnamed and plugin buffers are never listed.
- No new messages, notices or log output.

---

# Success Criteria

- [ ] Big files are detected, announced and handled exactly as before (same features off, same single notice).
- [ ] Health shows the size limit in the same unit as the notice and lists the open big buffers ("none" when there are none).
- [ ] Empty and plugin buffers are answered faster (about 330 ns less per question on empty buffers) with the same answer.
- [ ] New and existing specs pass (44 before).
- [ ] Tracker row for bigfile is `done`, with the deferred size-limit re-measurement and the rejected items in its notes.

---

# Out of Scope

- Re-measuring the size and line-length limits under 0.13 (P2): it needs the wezterm UX bench and is a product choice. Deferred.
- The same slow option read in the other libs (gutter, scroll, indent, treesitter guards): their own runs.
- Changing what a big file switches off.
