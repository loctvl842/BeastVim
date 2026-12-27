---
name: async-nvim-013
description: Neovim 0.13 review of the finder's background work - results no longer wait for something to wake the editor
generated: 2026-12-27
---

# Summary

When the finder filters a long list, the work can sit half done while the editor waits for something unrelated to happen. This makes results appear several times later than they should. This work fixes that and removes the home-made background scheduler behind it.

---

# Problem

You open a picker on a large project and type. The matching work itself takes a few hundredths of a second, but the result arrives after about a third of a second. The work is done in small pieces so typing stays smooth, and after each piece the editor can fall asleep. It continues only when a key, a timer or something else wakes it. How fast your results arrive depends on luck: with a quieter setup it is much worse, and a job that needs a twentieth of a second can still be unfinished after three seconds.

## Why now

Neovim 0.13 brings its own tool for background work, already used elsewhere in BeastVim. It does not have this problem, so the home-made scheduler can go.

## Measured today (100,000 files, your configuration)

| You do | Today | Expected |
|---|---|---|
| Type `file_04`, wait for the final count | about 0.32 s | about 0.12 s |
| Open the file picker, wait for the full list | about 0.12 s | about the same |

The expected figure comes from a trial fix of the wake-up problem. It must be measured again on the finished work.

---

# Changes

Affected pickers: files, buffers, help, colorschemes, code locations, git commits and branches and their files, GitHub commits and changed files, and the file explorer's `/` search, which runs on the same engine. Live search and the pull request, merge request and issue pickers are not affected.

## Change 1 - The list is taken in as it arrives (P4)

**Today:** items from a slow source are collected, then processed by a separate background job that sleeps and wakes.

**After:** each item is handled the moment it arrives. There is nothing to sleep or wake. The picker looks and behaves as before.

```
STATE 1 - still loading, nothing typed
╭──────────────── Files ────────────────╮
│                                  35200│
├───────────────────────────────────────┤
│▌  file_0324.lua  dir019               │
│   file_0442.lua  dir019               │
╰───────────────────────────────────────╯

STATE 2 - loading finished
╭──────────────── Files ────────────────╮
│                                 100000│
├───────────────────────────────────────┤
│▌  file_0324.lua  dir019               │
│   file_0442.lua  dir019               │
╰───────────────────────────────────────╯
```

## Change 2 - Filtering runs to the end without waiting (P1, P2, P3)

**Today:** after you stop typing, filtering can pause until something wakes the editor.

**After:** filtering keeps going until it is done, and still lets every keypress through.

```
STATE 1 - filtering a long list, early matches already shown (the count changes when it finishes)
╭──────────────── Files ────────────────╮
│ file_04                         100000│
├───────────────────────────────────────┤
│▌  file_0442.lua  dir019               │
│   file_0456.lua  dir019               │
╰───────────────────────────────────────╯

STATE 2 - a moment later, finished, with no further key pressed
╭──────────────── Files ────────────────╮
│ file_04                   35200/100000│
├───────────────────────────────────────┤
│▌  file_0442.lua  dir019               │
│   file_0456.lua  dir019               │
╰───────────────────────────────────────╯

STATE 3 - filtering failed (should never happen)
╭──────────────── Files ────────────────╮        ┌ Finder ─────────────────────┐
│ file_04                  100000/100000│        │ Search failed, see the log  │
├───────────────────────────────────────┤        └─────────────────────────────┘
│▌  (the results shown so far stay)         │
╰───────────────────────────────────────╯
```

The same change removes the home-made scheduler, and adds an automated check that fails if filtering ever waits for a wake-up again.

---

# Scenarios

## 1 - Type and wait (happy path)

```
Step 1: open the file picker on a large project and wait for the full list
  the count shows every file

Step 2: type file_04 and touch nothing
  first matches appear at once

Step 3: wait
  the final count is there in about a tenth of a second
```

## 2 - Keep typing while it filters

```
Step 1: type f, i, l, e quickly on 100,000 files
  every letter appears in the query line without delay

Step 2: stop
  the results are those for "file", never for an earlier, shorter query
```

## 3 - Type while the list is still loading

```
Step 1: open the file picker and type at once
  matches from the items loaded so far are shown

Step 2: loading finishes
  the results cover every item, including those that arrived after you typed
```

## 4 - Close in the middle

```
Step 1: type on a long list, then press Esc before it finishes
  the picker closes at once

Step 2: keep working
  nothing keeps running and no message appears
```

## 5 - Filtering fails

```
Step 1: an unexpected error happens while filtering
  one notice: "Search failed, see the log"
  the results shown so far stay on screen

Step 2: type another letter
  filtering is tried again
```

---

# Behavior Rules

- Results never require a further keypress to finish.
- Keypresses are never held back for long: the editor gets control many times per second while filtering.
- A newer query replaces an older one at once. An old answer never overwrites a newer one.
- Long lists still show partial results while filtering continues.
- The full details of a failure go to the log. The notice stays short.
- Neovim 0.13 is required.

---

# Success Criteria

- [ ] On 100,000 files, typing to final count takes less than half of today's 0.32 s.
- [ ] A long filter finishes with no input and nothing else running in the editor.
- [ ] Typing stays smooth during filtering, and the screen updates while it runs.
- [ ] Opening a picker is no slower than today.
- [ ] Apart from speed and the failure notice, pickers behave as before.
- [ ] No existing finder test or benchmark gets worse.

---

# Out of Scope

- Moving other parts of BeastVim to Neovim's background tool: each belongs to its own review.
- Live search and the pull request, merge request and issue pickers: they do not use this work.
- A spinner or progress bar while filtering: not needed at these speeds.
- Keeping Neovim 0.12 working: 0.13 is the floor.
