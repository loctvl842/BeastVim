---
name: window-zoom-resize
description: Zoom survives a terminal resize and never leaves the command line stuck tall
generated: 2026-12-31
---

# Summary

Zooming a split and then resizing the terminal (for example by moving between tmux panes) can leave a large empty area under the statusline that does not go away. After this change, a zoomed split stays zoomed through a resize and the empty area never appears.

---

# Problem

You zoom a split with `<leader>zz`. The terminal pane changes height. You leave the zoom, by pressing `<leader>zz` again or by moving to another split. The editor puts the splits back at the sizes they had before the resize. If the terminal is now taller, the leftover rows become part of the command line ('cmdheight'), and they stay there: equalizing, switching splits and zooming again do not remove them. Only `:set cmdheight=0` does, and you have to know that.

A second, quieter problem: after a resize the zoom disappears from the screen, but the editor still believes you are zoomed, so your next `<leader>zz` seems to do nothing.

## Why now

It happens in everyday tmux use and leaves the screen broken.

---

# Target Behavior

```
STATE 1 - zoomed, small pane
┌──────────────────────────────────────────┬──┐
│ left split                               │ri│
│                                          │  │
│ statusline                                  │
└─────────────────────────────────────────────┘

STATE 2 - the pane grows: still zoomed, at the new size
┌──────────────────────────────────────────┬──┐
│ left split                               │ri│
│                                          │  │
│                                          │  │
│                                          │  │
│ statusline                                  │
└─────────────────────────────────────────────┘

STATE 3 - zoom left after a resize: equal splits, full height
┌──────────────────────┬──────────────────────┐
│ left split           │ right split          │
│                      │                      │
│                      │                      │
│                      │                      │
│ statusline                                  │
└─────────────────────────────────────────────┘
```

---

# Scenarios

## 1 - Zoom, the pane grows, zoom off

```
Step 1: zoom a split with <leader>zz in a small pane
  the split fills the screen, the others are thin
Step 2: the pane grows
  the split is still zoomed and fills the new height
Step 3: press <leader>zz
  equal splits, full height, no empty rows
```

## 2 - Zoom, the pane changes, move to another split

```
Step 1: zoom a split, then the pane grows or shrinks
  still zoomed at the new size
Step 2: move to another split
  the zoom ends; splits are equal (the focused one may then widen as usual)
  no empty rows
```

## 3 - The pane changes and comes back before you leave the zoom

```
Step 1: zoom a split
Step 2: the pane shrinks, then returns to its old size
  still zoomed
Step 3: press <leader>zz
  the exact sizes from before the zoom, as today
```

## 4 - No resize

```
Zoom and zoom off work as they do today: the previous sizes come back exactly.
```

## 5 - Resize without a zoom

```
Splits re-fit as they do today. No empty rows.
```

---

# Behavior Rules

- Resizing the terminal never ends a zoom. Only `<leader>zz`, `<leader>z=` or moving to another split does.
- Old sizes are restored only if the terminal is the same size as when you zoomed. Otherwise you get equal splits.
- Zooming, unzooming, equalizing and autowidth never change the height of the command line. If you set it to 1 or more yourself, it stays at your value.
- A resize during a resize animation ends the animation and uses the new size.
- A zoomed tab you are not looking at during the resize is not re-fitted. Leaving that zoom later gives equal splits.
- A command line that is already stuck tall is not repaired automatically. `:set cmdheight=0` repairs it.

---

# Success Criteria

- [ ] Zoom, grow the tmux pane, zoom off: no empty rows under the statusline
- [ ] The same when you leave the zoom by moving to another split
- [ ] A zoomed split is still zoomed after the pane grows or shrinks
- [ ] Without a resize, zoom off restores the previous sizes exactly
- [ ] The height of the command line is the same before and after every window command
- [ ] These behaviors are covered by automated tests (the layout part has none today)

---

# Out of Scope

- The `q:` window taking half the screen, and autowidth with 10 or more splits: PR 2.
- Keeping the exact old proportions after a resize.
- The `cmdline_show` error from the `vim` highlight query: separate from this lib.
