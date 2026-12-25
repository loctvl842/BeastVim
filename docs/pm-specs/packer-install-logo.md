---
name: packer-install-logo
description: The first-start install page shows a logo that fills in with the real overall install progress, instead of meaningless per-plugin timers
generated: 2026-12-26
---

# Summary

While plugins install on the first start, the Packer window shows your logo (the snarling wolf) drawn in blocks, a percent and the words "Installing plugins". The picture fills in from its middle outward as the real overall install progress grows, and the fill moves smoothly instead of jumping. The per-plugin list and its millisecond timers are gone.

---

# Problem

- On the first start (or after a plugin is added), the Packer window shows "Installing (0/24)" and a list of plugins, each with an elapsed time such as "5229ms". Every row shows about the same time and the count stays at 0 until the very end, so neither number tells you anything.
- The only real progress is the message at the bottom right of the screen ("vim.pack: 66% Installing plugins (16/24) - which-key.nvim"), which is not part of the window and easy to miss.
- The window is plain text. A first start is the one moment where BeastVim has the user's full attention for several seconds, and it looks like a log.

## Why now

The progress number already exists and is exact: the plugin manager reports one update per finished plugin with an overall percent (0, then one step per plugin, up to 100). Neovim 0.13 exposes it as an event, so the window can show it without guessing. The look was settled with real recordings before this spec.

---

# Target Behavior

The install page is a window with the logo, the percent and a caption. The percent is the overall install progress. The logo is drawn with block characters only; the black parts of the picture are blocks and the white parts are empty. As the percent grows, blocks turn from "not yet" (shown here as `░`) to "filled" (`█`; in the real window a dim blue-grey becomes light green), nearest to the middle first. The bottom-right message is the plugin manager's own and does not change.

The pictures below use the compact size of the wolf so they fit; the real logo is the same drawing at the size that suits the screen (see Behavior Rules: Size).

```
STATE 1 - the install starts (0%): every block is "not yet"

┌────────────────────────────────────────────────────────┐
│                                                        │
│          ░░░░                            ░░░░          │
│         ░░░░░░░                        ░░░░░░░         │
│         ░░ ░ ░░░░                    ░░░░ ░ ░░         │
│        ░░  ░░ ░░░░░                ░░░░░ ░░  ░░        │
│        ░░ ░░░░░ ░ ░░░ ░░░    ░░░ ░░░ ░ ░░░░░ ░░        │
│        ░░ ░░░░░  ░ ░░░░░░░░░░░░░░░░ ░  ░░░░░ ░░        │
│        ░░ ░░░░░  ░░░░░ ░░ ░░ ░░ ░░░░░  ░░░░░ ░░        │
│        ░░░ ░░░░░░░░  ░░░░░░░░░░░░  ░░░░░░░░ ░░░        │
│        ░░   ░░░░ ░░░░  ░░░░░░░░  ░░░░ ░░░░   ░░        │
│        ░░░░░░░ ░░░░  ░░░ ░░░░ ░░░  ░░░░ ░░░░░░░        │
│        ░░░░░░░░░░░░░░  ░░░░░░░░  ░░░░░░░░░░░░░░        │
│       ░░░ ░░░░░     ░░ ░ ░░░░ ░ ░░     ░░░░░ ░░░       │
│     ░░░ ░░░░░░░░░░░░   ░░ ░░ ░░   ░░░░░░░░░░░░ ░░░     │
│    ░░░░░░░░░░░ ░░  ░░░ ░░ ░░ ░░ ░░░  ░░ ░░░░░░░░░░░    │
│     ░░░ ░░░░░   ░░░░░░░░░░░░░░░░░░░░░░   ░░░░░ ░░░     │
│   ░░░░░░░░  ░░░     ░░░░░ ░░ ░░░░░░    ░░░  ░░░░░░░░   │
│   ░░░░░░      ░░░░ ░░░░░ ░  ░ ░░░░░ ░░░░      ░░░░░░   │
│     ░░░ ░░░░      ░░    ░░░░░░    ░░      ░░░░ ░░░     │
│     ░░░░░░  ░░░  ░░ ░  ░░░░░░░░  ░ ░░  ░░░  ░░░░░░     │
│     ░░░░░░ ░░░   ░░░░░ ░░░░░░░░ ░░░░░   ░░░ ░░░░░░     │
│        ░░░░░░  ░░ ░░░    ░░░░    ░░░ ░░  ░░░░░░        │
│         ░░░░░ ░░░░ ░░░░░░░░░░░░░░░░ ░░░░ ░░░░░         │
│          ░ ░░░░░░░░░░░  ░░░░░░  ░░░░░░░░░░░ ░          │
│              ░░  ░░░ ░░░░░░░░░░░░ ░░░  ░░              │
│                    ░░ ░  ░░░░  ░ ░░                    │
│                    ░░░░░░░░░░░░░░░░                    │
│                     ░░░░      ░░░░                     │
│                       ░░░░░░░░░░                       │
│                                                        │
│                           0%                           │
│                                                        │
│                   Installing plugins                   │
│                                                        │
└────────────────────────────────────────────────────────┘
                                   vim.pack:   0% Installing plugins (0/24) - 

─────────────────────────────────────────
STATE 2 - 12%: a small patch between the eyes is filled

┌────────────────────────────────────────────────────────┐
│                                                        │
│          ░░░░                            ░░░░          │
│         ░░░░░░░                        ░░░░░░░         │
│         ░░ ░ ░░░░                    ░░░░ ░ ░░         │
│        ░░  ░░ ░░░░░                ░░░░░ ░░  ░░        │
│        ░░ ░░░░░ ░ ░░░ ░░░    ░░░ ░░░ ░ ░░░░░ ░░        │
│        ░░ ░░░░░  ░ ░░░░░░░░░░░░░░░░ ░  ░░░░░ ░░        │
│        ░░ ░░░░░  ░░░░░ ░░ ░░ ░░ ░░░░░  ░░░░░ ░░        │
│        ░░░ ░░░░░░░░  ░░░░░░░░░░░░  ░░░░░░░░ ░░░        │
│        ░░   ░░░░ ░░░░  ░░░░░░░░  ░░░░ ░░░░   ░░        │
│        ░░░░░░░ ░░░░  ░░░ ░██░ ░░░  ░░░░ ░░░░░░░        │
│        ░░░░░░░░░░░░░░  ████████  ░░░░░░░░░░░░░░        │
│       ░░░ ░░░░░     ██ █ ████ █ ██     ░░░░░ ░░░       │
│     ░░░ ░░░░░░░░░░░█   ██ ██ ██   █░░░░░░░░░░░ ░░░     │
│    ░░░░░░░░░░░ ░░  ███ ██ ██ ██ ███  ░░ ░░░░░░░░░░░    │
│     ░░░ ░░░░░   ░░██████████████████░░   ░░░░░ ░░░     │
│   ░░░░░░░░  ░░░     █████ ██ ██████    ░░░  ░░░░░░░░   │
│   ░░░░░░      ░░░░ ░████ █  █ ████░ ░░░░      ░░░░░░   │
│     ░░░ ░░░░      ░░    ██████    ░░      ░░░░ ░░░     │
│     ░░░░░░  ░░░  ░░ ░  ░░░░░░░░  ░ ░░  ░░░  ░░░░░░     │
│     ░░░░░░ ░░░   ░░░░░ ░░░░░░░░ ░░░░░   ░░░ ░░░░░░     │
│        ░░░░░░  ░░ ░░░    ░░░░    ░░░ ░░  ░░░░░░        │
│         ░░░░░ ░░░░ ░░░░░░░░░░░░░░░░ ░░░░ ░░░░░         │
│          ░ ░░░░░░░░░░░  ░░░░░░  ░░░░░░░░░░░ ░          │
│              ░░  ░░░ ░░░░░░░░░░░░ ░░░  ░░              │
│                    ░░ ░  ░░░░  ░ ░░                    │
│                    ░░░░░░░░░░░░░░░░                    │
│                     ░░░░      ░░░░                     │
│                       ░░░░░░░░░░                       │
│                                                        │
│                          12%                           │
│                                                        │
│                   Installing plugins                   │
│                                                        │
└────────────────────────────────────────────────────────┘
                         vim.pack:  12% Installing plugins (3/24) - catppuccin

─────────────────────────────────────────
STATE 3 - 52%: the face is filled, the ears and edges are next

┌────────────────────────────────────────────────────────┐
│                                                        │
│          ░░░░                            ░░░░          │
│         ░░░░░░░                        ░░░░░░░         │
│         ░░ ░ ░░░░                    ░░░░ ░ ░░         │
│        ░░  ░░ ░░░░░                ░░░░░ ░░  ░░        │
│        ░░ ░░░░░ ░ ░░░ ░░░    ░░░ ░░░ ░ ░░░░░ ░░        │
│        ░░ ░░░░░  ░ ░██████████████░ ░  ░░░░░ ░░        │
│        ░░ ░░░░░  █████ ██ ██ ██ █████  ░░░░░ ░░        │
│        ░░░ ░░░█████  ████████████  █████░░░ ░░░        │
│        ░░   ████ ████  ████████  ████ ████   ░░        │
│        ░░░░███ ████  ███ ████ ███  ████ ███░░░░        │
│        ░░░███████████  ████████  ███████████░░░        │
│       ░░░ █████     ██ █ ████ █ ██     █████ ░░░       │
│     ░░░ ░███████████   ██ ██ ██   ███████████░ ░░░     │
│    ░░░░░██████ ██  ███ ██ ██ ██ ███  ██ ██████░░░░░    │
│     ░░░ █████   ██████████████████████   ████░ ░░░     │
│   ░░░░░░░█  ███     █████ ██ ██████    ███  █░░░░░░░   │
│   ░░░░░░      ████ █████ █  █ █████ ████      ░░░░░░   │
│     ░░░ ░░██      ██    ██████    ██      ██░░ ░░░     │
│     ░░░░░░  ███  ██ █  ████████  █ ██  ███  ░░░░░░     │
│     ░░░░░░ ░██   █████ ████████ █████   ██░ ░░░░░░     │
│        ░░░░░░  ██ ███    ████    ███ ██  ░░░░░░        │
│         ░░░░░ ░░██ ████████████████ ██░░ ░░░░░         │
│          ░ ░░░░░░░░░██  ██████  ██░░░░░░░░░ ░          │
│              ░░  ░░░ ░░░░░░░░░░░░ ░░░  ░░              │
│                    ░░ ░  ░░░░  ░ ░░                    │
│                    ░░░░░░░░░░░░░░░░                    │
│                     ░░░░      ░░░░                     │
│                       ░░░░░░░░░░                       │
│                                                        │
│                          52%                           │
│                                                        │
│                   Installing plugins                   │
│                                                        │
└────────────────────────────────────────────────────────┘
                        vim.pack:  52% Installing plugins (12/24) - mason.nvim

─────────────────────────────────────────
STATE 4 - 100%: every block is filled

┌────────────────────────────────────────────────────────┐
│                                                        │
│          ████                            ████          │
│         ███████                        ███████         │
│         ██ █ ████                    ████ █ ██         │
│        ██  ██ █████                █████ ██  ██        │
│        ██ █████ █ ███ ███    ███ ███ █ █████ ██        │
│        ██ █████  █ ████████████████ █  █████ ██        │
│        ██ █████  █████ ██ ██ ██ █████  █████ ██        │
│        ███ ████████  ████████████  ████████ ███        │
│        ██   ████ ████  ████████  ████ ████   ██        │
│        ███████ ████  ███ ████ ███  ████ ███████        │
│        ██████████████  ████████  ██████████████        │
│       ███ █████     ██ █ ████ █ ██     █████ ███       │
│     ███ ████████████   ██ ██ ██   ████████████ ███     │
│    ███████████ ██  ███ ██ ██ ██ ███  ██ ███████████    │
│     ███ █████   ██████████████████████   █████ ███     │
│   ████████  ███     █████ ██ ██████    ███  ████████   │
│   ██████      ████ █████ █  █ █████ ████      ██████   │
│     ███ ████      ██    ██████    ██      ████ ███     │
│     ██████  ███  ██ █  ████████  █ ██  ███  ██████     │
│     ██████ ███   █████ ████████ █████   ███ ██████     │
│        ██████  ██ ███    ████    ███ ██  ██████        │
│         █████ ████ ████████████████ ████ █████         │
│          █ ███████████  ██████  ███████████ █          │
│              ██  ███ ████████████ ███  ██              │
│                    ██ █  ████  █ ██                    │
│                    ████████████████                    │
│                     ████      ████                     │
│                       ██████████                       │
│                                                        │
│                          100%                          │
│                                                        │
│                   Installing plugins                   │
│                                                        │
└────────────────────────────────────────────────────────┘
                        vim.pack: 100% Installing plugins (24/24) - mini.icons
```

When the percent jumps (for example from 25% to 72% because several plugins finish together), the filled area sweeps outward over a fraction of a second instead of snapping. The number under the logo moves with the fill; the bottom-right message always shows the true number at once.

The window has no plugin list, no millisecond timers and no "n/24" counter. The key legend that the old install page showed is not part of the install page (decision 5).

---

# Scenarios

## 1 - First start, everything installs

```
Step 1: Start Neovim with plugins that are not installed yet
  The Packer window opens at once with the logo unfilled, "0%" and "Installing plugins".

Step 2: Plugins download
  The percent rises with the real progress. A patch between the eyes fills first and grows
  outward, ears and edges last. The bottom-right message counts (1/24), (2/24), ...

Step 3: The last plugin finishes
  The percent reaches 100% and every block is filled. The window then ends the install
  (decision 4: the window turns into the plugin dashboard).
```

## 2 - Progress arrives in a burst

```
Step 1: The percent is 25% and the fill matches it
Step 2: Several plugins finish together: the real percent jumps to 72%
  The bottom-right message shows 72% at once.
  The logo sweeps outward from 25% to 72% over about half a second (settings below);
  the number under it counts up with the fill.
Step 3: The fill settles at 72% and stays until the next update
```

## 3 - One plugin cannot be installed

```
Step 1: A plugin is private, removed, or there is no network for it
  The install carries on; that plugin counts as finished, so the percent still reaches 100%.

Step 2: The install ends
  The page behaves as in scenario 1. Afterwards the user sees what they see today: one message
  that the plugin could not be installed, and the plugin in the "Failed" list of the dashboard
  with the key to retry it.
```

## 4 - The terminal is too small for the logo

```
Step 1: Start Neovim in a small terminal (smaller than the compact wolf needs, about 68 columns by 40 rows)
  The window shows only the percent and the caption, centered. No logo, no error message.

┌──────────────────────────────────────┐
│                                      │
│                 52%                  │
│                                      │
│          Installing plugins          │
│                                      │
└──────────────────────────────────────┘
```

## 5 - The terminal is resized during the install

```
Step 1: Resize the terminal while the install runs
  The window re-centers. If the screen is now too small for the logo, it switches to the
  percent and caption only; if it is large enough again, the logo comes back with the
  fill where it was.
```

## 6 - Nothing to install

```
Step 1: Start Neovim when every plugin is already installed
  No install page appears (as today). The Packer window opens only when you ask for it.
```

## 7 - Replace the logo

```
Step 1: Replace the logo file with another drawing (any text drawing, any size or shape,
        even several separate pieces)
Step 2: Start an install
  The new drawing is used. It fills from its own middle, only where it has a character
  (never on blank space). Nothing else needs to change.
```

## 8 - The logo cannot be used

```
Step 1: The logo file is missing, empty, unreadable, or has characters that are wider than
        one column (such as emoji) or tab characters
  The page shows the percent and the caption only (as in scenario 4). The install is not
  affected, no error message appears on screen, and the reason is written to the log.
```

## 9 - Update or retry from the dashboard (u / r)

```
Updating or retrying a plugin from the dashboard also reports progress.
It does not show the logo (decision 6): the result appears in the dashboard as today.
```

---

# Behavior Rules

- **What is ink.** Every character in the logo file that is not a space is ink. Spaces are never filled, never colored.
- **Where the fill starts.** The middle of the smallest rectangle that encloses all the ink (blank margins and uneven line lengths do not move it). On the wolf the middle is between the eyes.
- **Order.** Ink is filled nearest to the middle first. Distance is measured as it looks on screen: one row counts as twice one column (a terminal cell is about twice as tall as wide), so the spread is a circle, not a tall oval.
- **How much is filled.** At a shown percent p, the nearest round(N x p / 100) ink characters are filled, where N is the number of ink characters. 0% fills none, 100% fills all.
- **Smooth movement.** The shown percent follows the real percent: each 30 milliseconds it moves a fraction of the remaining distance (default one quarter), and at least half a percent, so it always arrives. The setting is a number from 0.05 (slow and gentle) to 1.0 (no animation, snap). At 100% the window stays until the shown percent has caught up.
- **The percent is overall.** It is the plugin manager's overall progress. It is never per plugin and never a time.
- **Nothing per logo.** No start point, no list of cells, no connected-shape rule. Any drawing works, including drawings with separate pieces.
- **Size.** The window uses the largest drawing that fits the terminal, checking width and height together: the exact wolf (100 columns by 56 rows, every detail) when the terminal is about 120 columns wide and 68 rows tall; the compact wolf (50 by 28, simpler fangs) when it is about 68 columns wide and 40 rows tall; otherwise no logo (percent and caption only). A wide but short terminal therefore gets the compact wolf, never a cut-off exact one.
- **Drawing.** Block characters only (the half blocks that stack two picture-pixels in one character), so the proportions match the picture.
- **Bottom-right message.** Unchanged and always the true progress.
- **Failures.** A plugin that fails still counts as finished; failure reporting is as it is today.
- **No new startup cost.** Nothing is read or drawn unless an install actually happens.

---

# Decisions

All decided (1 to 3 in the review notes, the rest by approving the recommendations).

1. **Light on dark.** The blocks are drawn directly on the dark window, with no light rectangle behind them. They are the negative of the picture: the black parts of the image are the blocks, so the white details (eyes, teeth, cheek lines) are gaps.
2. **Size by terminal.** The window uses the largest drawing that fits the terminal (see Behavior Rules: Size). The compact drawing still has to be added as a file.
3. **Colors.** Blocks not yet filled are a dim blue-grey and filled blocks are a light green, as in the mockup recordings.
4. **At 100%.** The window turns into today's dashboard (loaded and not-loaded plugins), so the user can see what was installed and retry failures.
5. **Keys during the install.** None. The dashboard has them afterwards.
6. **Which operations show the logo.** Only the first install. Update and retry already show their result in the dashboard.
7. **Window size.** A window sized to the logo, centered.
8. **Start point.** The middle. A setting to start elsewhere (for example at the nose) is not built unless asked.

---

# Success Criteria

- [ ] The first-start install page shows the logo, the overall percent and "Installing plugins", and no per-plugin list, timers or counter.
- [ ] The fill starts in the middle of the drawing, grows outward, and touches only characters that are part of the drawing.
- [ ] At 0% nothing is filled, at 100% everything is, and the count in between follows the percent.
- [ ] A jump from 25% to 72% sweeps over a fraction of a second; the bottom-right message is immediate; the window waits for the sweep to finish at 100%.
- [ ] A plugin that cannot be installed still lets the percent reach 100%, and is reported afterwards as today.
- [ ] A small terminal, a missing or unusable logo file, or a resize never breaks the install: the page falls back to percent and caption.
- [ ] Replacing the logo file with a different drawing works without any other change.
- [ ] The drawing looks like the picture: the black parts as blocks, the white parts empty, no gaps between block rows.
- [ ] No effect on startup time when nothing needs installing; no regression in the startup benchmark.
- [ ] The packer row of the Neovim 0.13 tracker becomes done in the pull request.

---

# Out of Scope

- A per-plugin view of the install (the bottom-right message already has the current plugin name).
- The "update available" marker and the "restore from lockfile" key (deferred and dropped in the packer review).
- Changing the update and retry flows themselves (only whether they show the logo, decision 6).
- A setting to start the fill somewhere other than the middle.
- Animating the logo itself (only the fill moves).
