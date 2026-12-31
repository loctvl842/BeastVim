---
name: image-nvim-013
description: Image previews that stay inside their window, draw once, and use Neovim 0.13's built-in image display
generated: 2026-12-31
---

# Summary

Image previews (opening an image file, and the preview pane of the file finder) stop painting over other parts of the screen, stop sending the same picture several times, and use Neovim 0.13's built-in image display for PNG files. No terminal or image format that works today is lost.

---

# Problem

- In a tmux split, an image can appear inside the neighbouring pane, over another program.
- An image in a window that has a title bar at its top (the breadcrumb line) is one row too tall and covers the statusline.
- Opening one image sends the whole picture to the terminal three times, which wastes time and can flicker.
- Neovim 0.13 can now display images itself. The editor still does it entirely on its own.

## Why now

The upgrade to Neovim 0.13 is when each feature is reviewed against what the editor now provides.

---

# Changes

## Change 1 - The image stays in Neovim's own tmux pane (P4)

**Today**: if another pane is focused when the image is redrawn, the image lands in that pane.

**After**: the image is always drawn in the pane that runs Neovim, whichever pane is focused.

```
Today                                    After
┌───────────────┬───────────────┐        ┌───────────────┬───────────────┐
│ Neovim        │ shell         │        │ Neovim        │ shell         │
│               │ ┌───────────┐ │        │ ┌───────────┐ │ $ make test   │
│               │ │   image   │ │        │ │   image   │ │               │
│               │ └───────────┘ │        │ └───────────┘ │               │
└───────────────┴───────────────┘        └───────────────┴───────────────┘
```

### 1 - Resizing while another pane is focused

```
Step 1: Open an image in Neovim, left pane. Focus the shell in the right pane.
  The image is in the left pane.
Step 2: Resize the split.
  The image is redrawn inside the left pane at its new size. The right pane shows only the shell.
```

**Added after approval (accepted)**: with the tmux status bar at the **top**, the image is drawn one row too high, over whatever is above the window's text. It must start on the right row with the status bar at the top or the bottom.

## Change 2 - The image always fits inside its window (P3)

**Today**: under a breadcrumb line the image is one row too tall and covers the statusline.

**After**: at any window size the image stays inside the window's text area. It never covers the breadcrumb line, the statusline, line numbers or a neighbouring window. It keeps its shape and is centred.

```
STATE 1 - tall image, wide window: the height limits it
┌ breadcrumb ────────────────────────────────┐
│               ┌──────────┐                 │
│               │          │                 │
│               │  tall    │                 │
│               │  image   │                 │
│               │          │                 │
│               └──────────┘                 │
└ statusline ────────────────────────────────┘

─────────────────────────────────────────────
STATE 2 - wide image, same window: the width limits it
┌ breadcrumb ────────────────────────────────┐
│                                            │
│┌──────────────────────────────────────────┐│
││               wide image                 ││
│└──────────────────────────────────────────┘│
│                                            │
└ statusline ────────────────────────────────┘

─────────────────────────────────────────────
STATE 3 - tall image, tall narrow window: the width limits it
┌ breadcrumb ────┐
│                │
│┌──────────────┐│
││              ││
││  tall image  ││
││              ││
│└──────────────┘│
│                │
└ statusline ────┘
```

### 2 - Shrinking the window

```
Step 1: Open a tall image.
  It fills the window's height and sits centred. The statusline is fully visible.
Step 2: Make the window shorter and shorter.
  The image shrinks with it and never leaves the text area.
Step 3: Leave no text row or no text column at all.
  No image is shown. It returns when the window grows again.
```

### 3 - Splitting beside an image

```
Step 1: With an image open, split the window vertically.
  The image shrinks into its half. The new window is not painted over.
Step 2: Close the split.
  The image grows back and leaves no leftover pixels behind.
```

## Change 3 - Each change on screen draws the image once (P5)

**Today**: opening an image draws it three times. When Neovim starts on an image, the first draw lands one or two rows too high before jumping into place.

**After**: one draw when something actually changes (a different image, or a different place or size). Nothing is sent when nothing changed. Closing a popup that covered the image still restores it.

### 4 - Opening, switching and popups

```
Step 1: Start Neovim on an image file.
  The image appears once, in its final place.
Step 2: Switch to a text file and back.
  The image disappears, then appears once.
Step 3: A popup opens over the image and closes.
  The image is whole again.
```

## Change 4 - PNG files use Neovim's built-in image display (P1, P2)

**Today**: the editor encodes every picture itself and sends the whole file again on each redraw.

**After**: PNG files are shown through Neovim's built-in image display. Resizing moves the picture already in the terminal without sending it again. It works inside tmux as it does today.

| Terminal | PNG | JPEG, GIF, WebP, BMP |
|---|---|---|
| Kitty, Ghostty | built-in display | as today: a text message, not supported |
| WezTerm | built-in display, only if the manual check passes | as today: shown |
| iTerm2 | as today: shown | as today: shown |

### 5 - PNG inside tmux

```
Step 1: In tmux, open a PNG.
  The image appears, as it does today.
Step 2: Resize the window.
  The image follows, without a visible reload.
Step 3: Quit Neovim.
  The shell shows no leftover image.
```

---

## Change 5 - A large image inside tmux says why it is missing (added after approval, accepted)

**Today**: tmux silently drops an image larger than its input limit (about 750 KB of picture file). The preview stays empty with no message. PNG files on the built-in display (change 4) are not affected.

**After**: a short message replaces the empty area.

```
  (image too large for tmux: raise input-buffer-size)
```

---

# Behavior Rules

- The image never covers anything outside the text area of its own window.
- Entering the image window, or the terminal getting focus back, draws the image again: a screen clear or a tmux window switch can lose it without the editor knowing (found in review).
- One image at a time, as today. The finder preview and an opened image file share it.
- A file that cannot be shown keeps today's text message.
- Inside tmux, image pass-through must be enabled, as today.
- WezTerm uses the built-in display only if the manual check passes (picture visible, moves cleanly, deletes completely, with and without tmux). Otherwise WezTerm stays exactly as today. The answer is needed before change 4 is built.
- Change 4 ships last and can be dropped without losing changes 1 to 3.
- Neovim 0.13 is required.

---

# Success Criteria

- [ ] In a tmux split, the image never appears in another pane.
- [ ] At any window size, the breadcrumb line, statusline and neighbouring windows stay fully visible.
- [ ] Opening an image draws it once.
- [ ] PNG previews work in your terminal, inside and outside tmux, and quitting leaves nothing behind.
- [ ] Every terminal and format that shows images today still does.
- [ ] The finder's image preview behaves as before, apart from the fixes above.

---

# Out of Scope

- Images that scroll along with text: Neovim 0.13 cannot place images that way.
- Showing JPEG, GIF, WebP or BMP on Kitty and Ghostty: needs a conversion tool.
- Dropping iTerm2 or non-PNG formats to make the code smaller: rejected in review.
- The "seems buggy after upgrade" symptom, if it is none of changes 1 to 3: not yet described. It is added here once reproduced.
