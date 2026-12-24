---
name: searchcount-nvim-013
description: Neovim 0.13 upgrade of the searchcount lib - a truthful health check, one shared debounce, and the label drawn without a deprecated hook
generated: 2026-12-24
---

# Summary

The search match counter (the `2/4` at the end of the cursor line and in the statusline) keeps working exactly as it does today. This spec fixes its health check, which warns about a problem that does not exist, and replaces two internals that are outdated on Neovim 0.13: a hand-written timer and a deprecated drawing hook. What you see day to day does not change.

Covers proposals P2, P3 and P1 of `nvim-0.13/proposals/searchcount.md`, in that shipping order.

---

# Problem

- `:checkhealth` for the counter shows a warning on every healthy setup. The warning asks for a setting that would actually break the "Search wrapped" notice if followed. People learn to ignore health warnings, so a real problem would be missed.
- The counter waits a moment after you stop moving before it recounts. It does this with its own timer code, while the rest of BeastVim uses one shared helper for the same job.
- The counter draws its label with a Neovim hook that is deprecated since 0.12. It still works on 0.13, but it is scheduled for removal, and nothing tests that the label is drawn at all.

## Why now

0.13 is the floor for the libs already reviewed, so the old-version leftovers can go. The deprecated hook is the one real risk: if it is removed, the label would silently disappear, with no failing test to say so.

---

# Changes

## Change 1 - Make the health check truthful (P2)

**Today**: `:checkhealth beast.libs.searchcount` warns even though everything is fine. The warning says the message settings lack two flags and claims wrap and count messages "will duplicate". Following it would stop the "Search wrapped" notice from appearing.

```
:checkhealth beast.libs.searchcount

  beast.libs.searchcount
  - OK Neovim >= 0.10
  - OK searchcount() available
  - WARNING shortmess lacks S and/or s: native [n/m] / wrap messages will
    duplicate the count and toast
  - OK Toast available
```

**After**: the check requires Neovim 0.13, requires that the native `[n/m]` count message is switched off, and requires that the wrap message is NOT switched off (the notice needs it). Each failing case has its own reason.

```
:checkhealth beast.libs.searchcount

  beast.libs.searchcount
  - OK Neovim >= 0.13
  - OK searchcount() available
  - OK Native [n/m] count message is off (the counter shows it instead)
  - OK Wrap messages are on (they feed the "Search wrapped" notice)
  - OK Toast available
```

### Scenarios

#### 1 - Healthy setup

```
Step 1: :checkhealth beast.libs.searchcount
  Every line is OK, no warning.
```

#### 2 - The wrap messages were switched off by the user

```
Step 1: The user adds the "s" flag to the message settings
Step 2: :checkhealth beast.libs.searchcount
  WARNING: wrap messages are off, so the "Search wrapped" notice cannot appear.
  The warning names the flag to remove.
```

#### 3 - The native count message is still on

```
Step 1: The user removes the "S" flag from the message settings
Step 2: :checkhealth beast.libs.searchcount
  WARNING: the native [n/m] message would show next to the counter.
  The warning names the flag to add.
```

## Change 2 - One shared debounce (P3)

**Today**: the counter waits 100 ms after you stop moving using its own timer code.
**After**: it uses the same shared waiting helper as the other libs. Behavior unchanged: holding `j` or `k` still costs one recount after you pause, not one per line.

## Change 3 - Draw the label without the deprecated hook (P1)

**Today**: the label at the end of the cursor line is drawn through a hook that Neovim deprecated in 0.12. No test checks that the label is visible.
**After**: the label is drawn through a supported path, and new tests check it on a real screen: visible at the end of the cursor line, not shown on other lines, gone after `:noh`. Behavior unchanged:

```
  10    sample line 10    2/4        <- label at the end of the cursor line
                                     <- same count in the statusline pill
  !=vcs                   2/4    Ln 10, Col 8   ...
```

---

# Behavior Rules

- The counter text, its position, its colors, the 999 cap (`999+`) and its timing do not change.
- The label is still drawn only on the cursor line of the active window, only while the search highlight is on, and only when the cursor sits on a match.
- The statusline pill still reads the same cached count and never scans the buffer.
- No toast, message or log output is added.

---

# Success Criteria

- [ ] `:checkhealth beast.libs.searchcount` shows no warning on the real BeastVim setup.
- [ ] A user who sets the wrap-silencing flag, or removes the count-silencing flag, gets a specific warning.
- [ ] The label and the statusline pill look and behave exactly as before (search, `n`, `N`, `:noh`, moving the cursor, leaving the window).
- [ ] New screen tests cover the label; the existing 18 tests still pass.
- [ ] No bench regression (the lib has no bench; nothing in the drawing path gets more expensive).
- [ ] The tracker row for searchcount is `done`, with the rejected items and the leads for other libs in its notes.

---

# Out of Scope

- The same deprecated hook in the finder match highlighting and in the log highlighter: those belong to their own runs (leads recorded in the tracker).
- Any change to when or how the "Not found" and "Search wrapped" notices appear (owned by the messages lib).
- A bench for this lib.
