---
name: statusline-nvim-013
description: Neovim 0.13 review of the statusline lib - fix a branch name that breaks the bar, and three small speed and cleanup changes
generated: 2026-12-24
---

# Summary

The bottom bar keeps working when a git branch or commit author contains a `%`, counts diagnostics faster, measures text widths faster, and its health check names the right Neovim version. Everything else looks and behaves exactly as today. The redraw itself also does less work.

---

# Problem

**The bar can disappear.** Git allows a `%` in a branch name. Today, on a branch called `fix/100%x`, Neovim cannot draw the bar text, reports an error, and throws away the custom bar for its plain built-in one. The user loses the mode, branch, diagnostics and position until they restart. The same can happen with a commit author whose name contains a `%`.

**Small waste on every refresh.** Counting diagnostics builds a list of every diagnostic in every open file just to add up four numbers (3.7 ms with 10 000 diagnostics, and it runs on each diagnostic update, often while typing). The bar also measures the width of its text with a slower call than necessary on each redraw.

**A stale promise.** The health report says Neovim 0.10 is enough, but this config is tested on 0.13.

## Why now

Neovim 0.13 is the floor for the libs already reviewed. The review reproduced the bar-reset bug on 0.13.0 with the real config, and the other two items came out of the same pass.

---

# Changes

Order of shipping, one change per phase.

## Change 1 - Health report names Neovim 0.13 (proposal P4)

**Today**: `:checkhealth beast.libs.statusline` says `Neovim >= 0.10`.

**After**:

```
beast.libs.statusline
- OK Neovim >= 0.13
```

On an older Neovim it reports an error saying 0.13 is required. Nothing else in the report changes.

## Change 2 - Faster text width measuring (proposal P3)

Replaces the slower width call with the faster built-in one in the three places the bar measures text. Widths are identical for every text the bar shows (letters, icons, spinner, wide characters); only a literal tab would differ, and the bar never contains one. Behavior unchanged.

## Change 3 - Faster diagnostic count (proposal P2)

Replaces "list every diagnostic, then add them up" with Neovim's built-in project-wide count. Same numbers, same colors, same icons, same hiding of empty levels. Behavior unchanged; about 15 times less work per update with 10 000 diagnostics.

```
 E 2  W 3  I 4  H 5        (as today)
```

## Change 4 - A `%` in a branch or author no longer breaks the bar (proposal P1)

**Today**: on branch `fix/100%x` the bar is replaced by Neovim's default bar and an error is shown.

**After**: the bar stays, and the `%` is shown as typed.

```
 󰊢  fix/100%x                                    Ln 1, Col 1   Text   Spaces: 2   UTF-8   NORMAL
```

The same holds for the last-commit text:

```
 Ana 100% Dev (3 days ago)
```

This change also adds the first automated checks for the bar's text assembly, width fitting and caching, which have none today.

### Scenarios

#### 1 - Branch with a percent sign

```
Step 1: In a repo, run `git switch -c 'fix/100%x'` and open a file.
  The bar shows the branch `fix/100%x`, every other part of the bar is present.

Step 2: Switch to another branch.
  The bar shows the new branch name; nothing was reset.
```

#### 2 - Author with a percent sign

```
Step 1: Open a file whose last commit author is named `Ana 100% Dev`.
  The commit part of the bar shows `Ana 100% Dev (3 days ago)`.
```

#### 3 - Ordinary names (regression)

```
Step 1: Open a file on branch `main`.
  The bar looks exactly like before (same text, colors and spacing).
```

#### 4 - Narrow window

```
Step 1: Make the terminal narrow so low-priority parts are dropped.
  The same parts are dropped as before; a `%` in the branch does not shift the cut.
```

## Change 5 - Faster redraw (added at implementation, requested by the user)

The bar re-joins every part's text and re-resolves every color on every redraw, even when nothing changed. After: parts that did not change reuse their already-built text, so a redraw only rebuilds what actually changed (the cursor position, search count and other parts that refresh on every redraw). A colorscheme change still re-colors the bar. Behavior unchanged; the bar's text is byte for byte the same. Success is measured by the bench against lualine, heirline, mini.statusline and windline (see Success Criteria).

---

# Behavior Rules

- Only text containing `%` changes; every other bar renders byte for byte as before.
- A `%` is always shown literally. Parts of the bar can no longer inject Neovim bar codes through their text (none do today).
- The bar's speed must not get worse; Change 5 makes it faster.

---

# Success Criteria

- [x] On a branch named `fix/100%x` the full custom bar stays and shows that name.
- [x] A commit author with a `%` shows literally.
- [x] On ordinary branches the bar looks identical to before.
- [x] Diagnostic counts and colors match before and after, with and without diagnostics.
- [x] `:checkhealth beast.libs.statusline` mentions 0.13, no new warnings.
- [x] The statusline tests pass and the new bar-assembly checks exist.
- [x] The statusline bench (fair, median of many runs) is faster than before the change, and the comparison with lualine, heirline, mini.statusline and windline is reported.
- [x] A `:colorscheme` change re-colors the bar.

---

# Out of Scope

- A host-name badge over SSH (dropped: only useful over SSH, a new feature).
- Per-buffer diagnostics through Neovim's built-in diagnostic status (it would change the project-wide count).
- Neovim 0.13's new bar codes (`%0{}`, `%#(...%#)`), a global render function, and the internal redraw call: no gain, or a worse trade (see the review file).
- Two transient window types missing from the bar's "ignore" list (pre-existing, not 0.13).
- None of these changes needs its own spec: all four stay in one PR.
