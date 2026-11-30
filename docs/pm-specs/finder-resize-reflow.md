---
name: finder-resize-reflow
description: When the terminal is resized while the finder is open, the result rows are laid out again for the new width instead of keeping the text cut for the old one
generated: 2026-11-30
---

# Summary
Resizing the terminal while the finder is open makes every result row fit the new list width: rows cut short to "..." in a narrow window show their full text once the window is wide, and rows that no longer fit when the window is narrowed are cut cleanly. The list, the cursor and the search do not otherwise change.

---

# Problem

Open the finder in a small terminal and the list rows are cut to fit, for example `feat(sessions): name and place sess...`. Make the terminal bigger and the finder window grows, but the rows stay as short as they were. A wide empty gap now sits between the cut text and the author and age at the right edge, and the text you actually want to read is still hidden behind "...".

The only way to get the full text back today is to close the finder and open it again, which loses the typed search and the position in the list.

## Why now
Terminal windows are resized all the time (moving between a laptop screen and a monitor, splitting a tmux pane, maximizing a window). Every one of those leaves the finder in a half-updated state, and it looks broken because the frame resizes but its content does not.

---

# Target Behavior

STATE 1 - narrow terminal (rows are cut to fit):

```
┌─ Git log ──────────────────────────────────────────────┐
│▌ 7eee2ad  feat(sessions): name and place...  loctvl842  just now │
│  90973fa  feat(finder): group sessions b...  loctvl842  just now │
│  dce145f  feat(claude): copy to the syst...  loctvl842  just now │
└────────────────────────────────────────────────────────┘
```

STATE 2 - the terminal is expanded (the same rows, laid out again):

```
┌─ Git log ─────────────────────────────────────────────────────────────────────────┐
│▌ 7eee2ad  feat(sessions): name and place sessions by their folder    loctvl842  just now │
│  90973fa  feat(finder): group sessions by folder                     loctvl842  just now │
│  dce145f  feat(claude): copy to the system clipboard                 loctvl842  just now │
└───────────────────────────────────────────────────────────────────────────────────┘
```

Text that was cut shows in full as soon as it fits. Text that is longer than even the wide list keeps its "..." and is cut at the new, later position. The author and age stay pinned to the right edge.

STATE 3 - the terminal is narrowed again:

```
Rows go back to the STATE 1 look, cut with "..." so that the author and age
are never pushed off the right edge or drawn over the text.
```

---

# Scenarios

## 1 - Expand the terminal

```
Step 1: Open the git log finder in a small terminal
  Long commit subjects end in "...".

Step 2: Drag the terminal wider (or maximize it)
  The finder frame grows.
  Every row is redrawn at once: subjects that now fit show in full,
  longer ones show more text before their "...".
  The author and age stay at the right edge, with no leftover gap
  from the old width.
```

## 2 - Narrow the terminal

```
Step 1: With the finder open on a wide terminal, shrink the terminal
  The finder frame shrinks.

Step 2: Look at the rows
  Subjects are cut with "..." to the new width.
  Nothing wraps, overlaps the author, or runs past the right edge.
```

## 3 - Resize in the middle of a search

```
Step 1: Type "finder" in the search box, move down to the 5th result
  The list is filtered, the 5th row is selected, matched letters are highlighted.

Step 2: Resize the terminal
  The same filtered results are shown, the 5th row is still selected,
  the highlights are on the same letters (or, for text that was newly cut,
  on the part still visible), and the search box still holds "finder".
```

## 4 - Other kinds of lists

```
Step 1: Open the file finder, the buffer list, a pull request's commits,
        and a grouped list (with folder headers), one after the other,
        resizing the terminal each time.
  In each, rows are fitted to the new width the same way.
  Group header rows and separator lines are as wide as the list.
```

## 5 - Resize with the preview shown

```
Step 1: Open a finder with a preview pane, resize the terminal
  The list and the preview each take their new size.
  The rows of the list fit the new list width, and the preview
  content (including an image) is drawn again at its new size.
```

## 6 - Very small terminal (edge case)

```
Step 1: Shrink the terminal until the list is only a few columns wide
  Rows are cut as far as needed, down to a minimal "..." and never
  cause an error message.

Step 2: Make it wide again
  Rows return to their full text.
```

## 7 - Resize while results are still loading (edge case)

```
Step 1: Start a project search that streams results in, resize the terminal
  The results already shown are laid out for the new width.
  Results that arrive afterwards are laid out for the new width as well.
```

---

# Behavior Rules

- A resize never changes which results are listed, their order, which row is selected, or the text in the search box.
- The visible part of the list stays where it was: the selected row does not jump, and the first visible row stays the same where it still fits.
- Rows are fitted to the width the list has after the resize, whether it grew or shrank.
- Cut text always ends in "..." and the author and age keep their place at the right edge.
- Highlights from the search stay on the letters that matched, as long as those letters are still visible.
- Resizing causes no visible flicker, no blank list and no message.
- A resize that does not change the list width (only the height) keeps the rows as they are.
- Behavior is the same for every list the finder can show, not only the git log.

---

# Success Criteria

- [ ] After expanding the terminal, rows that were cut with "..." show their full text when it fits
- [ ] After expanding the terminal, longer text is cut later, and no empty gap is left before the author and age
- [ ] After narrowing the terminal, rows are cut cleanly and stay inside the window
- [ ] The selected row, the scroll position and the search text are unchanged by a resize
- [ ] Search highlights are still correct after a resize
- [ ] Group headers and separator lines match the new width
- [ ] Works the same for files, buffers, git log, pull request commits and project search
- [ ] Preview pane and inline image are drawn correctly after a resize
- [ ] No error or flicker at very small or very large sizes

---

# Out of Scope

- Changing how wide the finder is for a given terminal size (only how the rows fill it)
- Changing the length at which a subject is cut for a given width (for example showing more of the subject when there is room to spare)
- Reflowing the rows of other windows (explorer, statusline, and so on)
