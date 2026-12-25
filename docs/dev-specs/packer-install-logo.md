---
name: packer-install-logo
description: First-start install page with a logo that fills from the middle with the real overall vim.pack progress, driven by the Progress event, with a pure logo module, easing and size-by-terminal selection
generated: 2026-12-26
---

> PM Spec: [docs/pm-specs/packer-install-logo.md](../pm-specs/packer-install-logo.md)

# Summary

A new `install.lua` view replaces the dashboard as the first-start install page: a small centered window with the logo, the percent and a caption. Two small pure modules do the thinking and are tested without a UI: `logo.lua` (parse a text drawing, find the ink, the middle, the fill order, how many cells are lit, which drawing fits the terminal) and `ease.lua` (one easing step). The view is driven by the `Progress` event of `vim.pack` and finishes into the dashboard after the sweep. The update and retry flows, and the dashboard itself, are untouched. Six phases, one small commit series each.

---

# Context

## Problem

At startup `PackChangedPre` opens the dashboard (`ui.open()`), whose install state shows `Installing (n/N)` and an Operations list with a per-plugin elapsed time (`ui.lua:360-420`, `operation.lua`). The count stays 0 until the end because `PackChanged` fires after all installs, and the timers are just wall clock since the start. The real progress exists as the `Progress` event of `vim.pack` and is not used.

### Solution

`init.lua` listens to `Progress` (pattern `vim.pack`) and, for an install during startup, opens `install.lua` instead of the dashboard. A 30 ms timer eases the shown percent toward the real one and re-marks the logo cells; `install.finish()` runs after `vim.pack.add` returns, waits for the sweep, closes the page and opens the dashboard. No lib code depends on a particular logo: the drawing is a text file and the spread is computed from it.

---

# Research

### Repo Search
- Searched for: the install state of the dashboard (`Installing`, `Operations`, `refresh_timer`, `elapsed_ms`), the autocmds that open it, highlight application order, the View lib, config defaults, tests and benches for packer, other libs that draw with extmarks per cell.
- Found:
  - **Install page today** is the dashboard's install state: `ui.lua:360-420` (header `Installing (n/N)`, Operations rows with `%.0fms`), a 120 ms refresh timer with `vim.cmd("redraw")` (`ui.lua:1288-1308`), opened from `PackChangedPre` (`init.lua:296-312`); `PackChanged` then calls `ui().refresh()` (`init.lua:324`). The same Operations code serves update and retry, which are out of scope, so it stays.
  - **Highlights order problem**: `require("beast").apply_highlights("beast.libs.packer.highlights")` runs at the end of `setup()` (`init.lua:486`), after `vim.pack.add`. The install page opens before it, so new `BeastPackerLogo*` groups would be undefined at the first draw unless `install.open()` applies them itself. `Theme.get()` returns the default palette before `Theme.refresh()` (`theme/init.lua`), so applying early is safe.
  - **Palette** (`Theme.get()` defaults): `dimmed3 = #66686e`, `accent3 = #b3f6c0` (the light green already used for the packer title), window background `lighten(dark1, 10) = #32343a`. These are within a few shades of the mockup colors and follow the color scheme.
  - **Windows**: `Main.create()` builds backdrop + rounded float with `View.buf.new`, `View.win.wo`, `View(backdrop_buf, backdrop_win)` (`ui.lua:218-259`); `calc_main_geometry` sizes by `config.ui.width/height` fractions (`ui.lua:93`). A logo-sized window needs its own geometry.
  - **Libs to reuse**: `View` (buffer and window helpers, `View.buf.new`, `View.win.wo`, instance `:close()`), `notice`, `Log.get("packer")`, `config` (read-only proxy over `methods`), `highlights.lua` (`M.get()` using the palette), `state`, `operation`.
  - **Tests**: `test/libs/packer/*` (setup_spec stubs `vim.pack.add` and the ui module, helpers/notices recorder), `test/helper.lua`, `Screen` helper for sizes (`test.functional.ui.screen`, see `docs/development/testing.md`). No bench exists for packer; `scripts/bench-startup.sh` and hyperfine are the startup gates.
  - **Nothing in the repo** parses a text drawing or computes a radial reveal: `beast.libs.animate` is pure easing math for other libs (finder/toast) and is not a fit for a percent follower; `beast.libs.async` is a CPU budget executor.
- Reuse opportunity: `View`, `notice`, `Log`, `config` methods, `highlights.lua`, test helper and recorder. Build `logo.lua`, `ease.lua`, `install.lua`.

### Built-in / Existing Lib Check
- Checked: `Progress` event (`autocmd.txt` line 1039), `vim.fn.strdisplaywidth`, `vim.str_byteindex`, `vim.uv.new_timer`, `nvim_buf_set_extmark`, `vim.api.nvim_get_runtime_file`.
- Probes on 0.13.0:
  - **Order of events** (4 local repos): all `PackChangedPre`, then `Progress` 0, 25, 50, 75, 100, then all `PackChanged`. The page therefore opens before the first `Progress`, and `PackChanged` cannot drive it.
  - **Timers run during the blocking `vim.pack.add`**: a 30 ms `schedule_wrap` timer ticked 7 times during a 191 ms add (a blocked loop would give 0). So the sweep animates while the install runs, and `vim.cmd("redraw")` inside the tick is what paints it (the old refresh timer does the same).
  - **A failing plugin** still counts as finished: with one unreachable repo among four, `Progress` went 0, 25, 50, 75, 100 and `vim.pack.add` then threw. The page reaches 100%; failure reporting stays as `init.lua` does it.
  - **Drawing cost** (headless, one extmark per ink cell): exact wolf 2294 cells, re-marking every cell takes 1.21 ms per tick (incremental 0.04 ms), compact 727 cells 0.40 ms. A full re-mark every 30 ms tick is cheap enough; no incremental bookkeeping.
  - **Logo files**: `assets/logo.txt` 56 x 100 and `assets/logo-compact.txt` 28 x 50, only `█ ▀ ▄` and spaces, no trailing spaces, one connected piece (the spread does not need that).
- Decision: **Use** `Progress`, extmarks, `vim.uv` timers, `strdisplaywidth`. **Reuse** `View`, `notice`, `Log`, `config`, `highlights.lua`. **Build** `logo.lua`, `ease.lua`, `install.lua`.

### Decisions this spec makes where the PM spec left room (flag at review)
1. **Colors follow the palette** (`dimmed3` for not yet filled, `accent3` for filled) instead of fixed hex values, so the page follows the color scheme and reloads on `ColorScheme`. They are within a few shades of the mockup.
2. **"First install" means an install during startup** (`vim.v.vim_did_enter == 0`). A retry from the dashboard (`r`) also fires `PackChangedPre` with kind install, but it happens after startup and keeps today's behavior (decision 6).
3. **The update and retry Operations list keeps its timers.** The PM spec removes the list and timers from the install page; the same rendering code serves update and retry (out of scope), so it is not touched.
4. **Handover waits for the sweep with a bounded wait** (at most 5 s) after `vim.pack.add` returns, so startup is held for the sweep: about 0.6 s with the default smoothing 0.25, longer with a gentle setting.
5. **The install page floats on the editor background** (changed after review): no backdrop, no border, the window uses `Normal`, so only the logo, percent and caption show. The window is not focusable (no keys).
6. **Full-screen window** (changed after review): the page covers the screen above the command line and centers the content, so the drawing needs only width + 4 columns and height + 9 rows: 104 x 65 for the exact wolf, 54 x 37 for the compact one.
7. **A stop at the end** (added after review): after the sweep the page shows "Plugins installed", a wish and "Press Enter to continue" and stays open until Enter. Enter is the page's own mapping (buffer-local `<CR>`, nothing else is mapped), so every other key, `:` and `/` included, is plain Neovim; startup is not blocked (`finish(on_done)` returns at once and `on_done` opens the dashboard when the page closes, by Enter or by closing the window). The page takes the keyboard back at `VimEnter`. Without a UI it closes right after the sweep.

---

# Architecture Changes

| Path | New or modified | What and why |
|---|---|---|
| `lua/beast/libs/packer/logo.lua` | new | Pure: `parse`, `center`, `order`, `lit_count`, `pick`. No UI, no timers. |
| `lua/beast/libs/packer/ease.lua` | new | Pure: `step(shown, target, smoothing)`. |
| `lua/beast/libs/packer/install.lua` | new | The install page: logo loading and size choice, window, drawing, 30 ms ticks, resize, `set_target`, `finish`, `close`, `is_open`. |
| `lua/beast/libs/packer/config.lua` | modified | Defaults `install = { smoothing = 0.25, logos = { "assets/logo.txt", "assets/logo-compact.txt" } }`. |
| `lua/beast/libs/packer/highlights.lua` | modified | `LogoDim` (dimmed3) and `LogoFill` (accent3). |
| `lua/beast/libs/packer/init.lua` | modified | `Progress` autocmd; `PackChangedPre` opens the install page for a startup install; `PackChanged` skips the dashboard refresh while it is open; after `vim.pack.add`: `install.finish()` then `ui().open()`. |
| `assets/logo.txt`, `assets/logo-compact.txt` | new (committed) | The two drawings (untracked in the main checkout today; moved into the worktree). |
| `test/libs/packer/logo_spec.lua`, `ease_spec.lua`, `install_logos_spec.lua`, `install_spec.lua`, `install_wiring_spec.lua` | new | One per module and one for the wiring. |
| `docs/CODEMAP/libraries.md`, `nvim-0.13/TRACKER.md` | modified | Codemap through `update-codemap`; tracker row packer becomes `done`. |
| `docs/pm-specs/packer-install-logo.*`, `docs/dev-specs/packer-install-logo.*` | new | The specs ship in the PR. |

## Implementation Phases

Worktree `~/.config/BeastVim-packer-install-logo` on `feat/packer-install-logo`, created as in AGENTS.md section 6, `git fetch` first. Conventional commits, small, **no `Co-Authored-By` line**. The PR description has **no "Generated by" line**. After every phase: `make test TEST_FILE=test/libs/packer`, `stylua --check .`, and the lua-language-server lint with the CI version (3.19.2, downloaded into the scratchpad, `--checklevel=Warning`), because CI requires it. In specs use unique `_G` names (not `state`, `root`, `import`, `notices` is the shared recorder) and never count processes with `pgrep -f`. `cp` and `rm` are interactive aliases: use `/bin/cp -f` and `rm -f`.

## Phase 1: The pure logo module - parse, middle, order, count, pick

1. **`logo.lua`** (File: `lua/beast/libs/packer/logo.lua`)
   - Action: `M.parse(text)` returns a logo table `{ rows, width, height, cells, n }` or `nil, reason`. Rules: split on newlines, drop trailing blank lines, drop trailing spaces of each row; reject tabs; every character must have display width 1 (`vim.fn.strdisplaywidth`); at least one ink character (not a space). `cells` = ink as `{ row, col }`, 1-based, in reading order. `M.center(logo)` = middle of the bounding rectangle of the ink (floats, relative to the drawing, so blank margins do not matter). `M.order(logo)` = cells sorted by `(col - cc)^2 + (2 * (row - cr))^2`, ties by row then col; computed once and cached on the logo. `M.lit_count(logo, shown)` = `floor(n * shown / 100 + 0.5)` clamped to `0..n`. `M.pick(logos, columns, lines)` = the logo with the largest area that fits `width + 18 <= columns` and `height + 12 <= lines`, or `nil`.
   - Why: all the decided behavior is data and arithmetic: keep it testable without a window.
   - Depends on: None. Risk: Low.
2. **Specs** (File: `test/libs/packer/logo_spec.lua`)
   - Action: parse ok and every error (tab, double-width character, empty, only spaces, no input); trailing spaces and blank lines ignored; ragged rows; ink count; `center` of a symmetric shape, and unchanged relative to the ink when margins are added; `order` visits every ink cell exactly once, never decreases in distance, is deterministic on ties, a cell one column away comes before one row away; separate pieces work; `lit_count` at 0, 100, rounding and clamping; `pick` with both wolves (sizes 100 x 56 and 50 x 28) on 130 x 70 (exact), 100 x 45 (compact), 200 x 45 (compact: wide but short), 60 x 20 (none). Include a spec that reads the two real assets and checks size, characters and ink count.
   - Depends on: Step 1. Risk: Low.

Verify: specs, stylua, lint. Commit: `feat(packer): logo module, parse a drawing and compute the fill order`.

## Phase 2: Easing and the two settings

1. **`ease.lua`** (File: `lua/beast/libs/packer/ease.lua`)
   - Action: `M.step(shown, target, smoothing)`: if `target <= shown` return `target`; else `math.min(target, shown + math.max(0.5, (target - shown) * smoothing))`.
   - Why: PM rule: a fraction of the remaining distance, at least half a percent, so it always arrives; never moves backwards.
   - Depends on: None. Risk: Low.
2. **Settings** (File: `lua/beast/libs/packer/config.lua`)
   - Action: defaults `install = { smoothing = 0.25, logos = { "assets/logo.txt", "assets/logo-compact.txt" } }`; `methods.install_smoothing()` returns the setting clamped to `0.05..1.0` and logs a warning once for a bad value; `logos` paths are relative to the runtimepath.
   - Why: PM rule "setting from 0.05 to 1.0, default 0.25".
   - Depends on: None. Risk: Low.
3. **Specs** (Files: `test/libs/packer/ease_spec.lua`, `config_spec.lua`)
   - Action: from 25 toward 72 at 0.25 the shown (rounded) values are 52 after 3 ticks and 72 within 20 ticks (the numbers measured in the mockups); never exceeds the target; monotone; smoothing 1.0 snaps; a tiny gap moves 0.5 and arrives; target below shown snaps. Config: default 0.25, clamping, bad type falls back.
   - Depends on: Steps 1 and 2. Risk: Low.

Verify as above. Commits: `feat(packer): ease.step, a damped follower with a floor`, `feat(packer): install.smoothing and install.logos settings`.

## Phase 3: Logo files and loading

1. **Assets** (Files: `assets/logo.txt`, `assets/logo-compact.txt`)
   - Action: move the two files from the main checkout into the worktree and commit them. They are only block characters and spaces.
   - Depends on: None. Risk: Low.
2. **Loader** (File: `lua/beast/libs/packer/install.lua`, first part)
   - Action: `M.load_logos()` reads each configured path with `vim.api.nvim_get_runtime_file(path, false)[1]`, parses it with `logo.parse`; a missing, unreadable or invalid file is skipped and logged once (`log.warn("logo unusable", { path, err })`); returns the usable logos. `M.choose()` returns `logo.pick(logos, vim.o.columns, vim.o.lines)`.
   - Why: scenarios 4, 7, 8: any text drawing works, a bad file only means no logo.
   - Depends on: Phase 1. Risk: Low.
3. **Specs** (File: `test/libs/packer/install_logos_spec.lua`)
   - Action: files in a temp runtimepath: both defaults load; replacing with a small drawing works; missing, empty, unreadable, tab, wide character all skipped with a log entry and no error raised; `choose` on screen sizes via the `Screen` helper.
   - Depends on: Step 2. Risk: Medium (screen sizes in the harness).

Commit: `feat(packer): load the logo files and pick one by terminal size`.

## Phase 4: The install page view, driven by a fake percent

1. **Highlights** (File: `lua/beast/libs/packer/highlights.lua`)
   - Action: `LogoDim = { fg = p.dimmed3 }`, `LogoFill = { fg = p.accent3 }` (groups `BeastPackerLogoDim`, `BeastPackerLogoFill`).
   - Depends on: None. Risk: Low.
2. **View** (File: `lua/beast/libs/packer/install.lua`)
   - Action: `M.open()`: apply the packer highlights first (they are otherwise applied after the install page opens), choose the logo, build the backdrop and a centered window sized to the content (logo + 16 columns, logo + 10 rows, rounded border, not focusable, same `BeastPackerNormal` background), set shown and target to 0, write the buffer (logo rows, blank, percent, blank, caption "Installing plugins"), mark every ink cell dim. `M.set_target(percent)` stores the target (kept even when the page is closed, reset by `open()`). `M.tick()`: one `ease.step`, update the percent text (`floor(shown + 0.5)` and `%`), re-mark cells (the first `lit_count` in order get `LogoFill`, the others `LogoDim`; spaces are never marked), `vim.cmd("redraw")`. A 30 ms `vim.uv` timer calls `tick` through `vim.schedule_wrap` and stops when shown reaches the target. With no usable logo the page is the percent and caption only. `VimResized` re-chooses the logo, rebuilds if it changed, recenters. `M.close()` stops the timer, removes the autocmd, closes the windows. `M.is_open()`.
   - Why: the PM spec's page. Full re-mark per tick is 1.2 ms for the exact wolf (measured), so it stays simple.
   - Depends on: Phases 1 to 3. Risk: Medium (window geometry and redraw while blocked).
3. **Specs** (File: `test/libs/packer/install_spec.lua`)
   - Action: with a tiny drawing and a recorded screen size, no timer and `tick()` called by the spec: window centered and sized as specified; buffer lines; extmark groups: at shown 0 all ink dim, at 50 the nearest half fill, at 100 all fill, never on a space; percent text follows the shown value; set_target then ticks sweep (25 to 72 values); too-small screen gives percent and caption only; resize switches drawing and recenters; `close` leaves no window, timer or autocmd; open twice is safe.
   - Depends on: Step 2. Risk: Medium.

Commits: `feat(packer): highlight groups for the install logo`, `feat(packer): install page view, a logo that fills from the middle`.

## Phase 5: Wire it to vim.pack

1. **Progress and the install branch** (File: `lua/beast/libs/packer/init.lua`)
   - Action: before `vim.pack.add`, register `Progress` with pattern `vim.pack` calling `install.set_target(ev.data.percent)`. In the `PackChangedPre` handler, for kind install with `install.is_startup()` (a thin wrapper of `vim.v.vim_did_enter == 0`, replaceable in specs) call `install.open()` (once) instead of `ui.open()`; the update and retry paths are unchanged. In `PackChanged`, skip `ui().refresh()` while the install page is open. After the `vim.pack.add` failure handling and `clear_completed`, if the install page is open: `install.finish()` then `ui().open()`.
   - Why: the page opens at the first `PackChangedPre` (before any `Progress`), gets every percent, and the dashboard replaces it afterwards, as decided.
   - Depends on: Phase 4. Risk: Medium.
2. **Finish** (File: `lua/beast/libs/packer/install.lua`)
   - Action: `M.finish()` sets the target to 100, then loops `tick()` plus `vim.wait(30)` until shown reaches 100 or 5 seconds pass, then `close()`. It does not rely on the timer, so it is deterministic.
   - Why: PM rule "at 100% the window waits for the sweep to finish".
   - Depends on: Step 1. Risk: Medium (holds startup while it sweeps).
3. **Specs** (File: `test/libs/packer/install_wiring_spec.lua`)
   - Action: stub `vim.pack.add` to fire `PackChangedPre` for several plugins, `Progress` events with a table of percents, then `PackChanged`; assert: install page opens once on the first `Pre` at startup (`is_startup` stubbed true), targets follow, the dashboard refresh is skipped, `finish` runs after the add returns and the dashboard opens after the page closes; with `is_startup` false (a retry) the old path runs and no page opens; a throwing add (failed plugin) still finishes and opens the dashboard; no install events: nothing opens.
   - Depends on: Step 2. Risk: Medium.

Verify: specs; real-config E2E below. Commit: `feat(packer): show the install page from the Progress event, then the dashboard`.

## Phase 6: Docs and tracker

1. **Codemap** via the `update-codemap` skill (not by hand): `install.lua`, `logo.lua`, `ease.lua`, the two settings, the `Progress` wiring, the assets.
2. **Tracker** (File: `nvim-0.13/TRACKER.md`, row `packer`): Status `done`; Scopes `packer-nvim-013 (#38) merged`, `packer-install-logo (#PR)`; Notes: keep the existing deferred, dropped and rejected items; add what shipped (middle start, size by terminal, smoothing setting, the Progress event) and the leads: `Progress` gives an exact overall percent for any `vim.pack` operation; highlights of a lib applied late (after `setup()`) are undefined for an early page; a startup install runs inside `vim.pack.add`, where timers do run.
3. **Specs** commit: the PM and dev spec (`.md` and `.html`). Add the PR number to the tracker once known. Delete `nvim-0.13/proposals/packer*` only after the PR merges (they are untracked working files).

Commits: `docs(packer): codemap for the install page`, `docs(nvim-0.13): packer row done`, `docs(packer): install logo PM and dev spec`.

---

# Testing Strategy

- **Specs** (child Nvim, per `docs/development/testing.md`): `logo_spec` (pure), `ease_spec` (pure), `install_logos_spec` (files and screen sizes), `install_spec` (window, text, extmark groups, resize; `tick()` driven by the spec, no wall clock), `install_wiring_spec` (stubbed `vim.pack.add`, events fired by hand, `is_startup` replaced). Mutation-check each new module: change the distance weight (row counts double), the center, the rounding, the floor of the ease, the fit test, the startup branch, and the skipped refresh; a spec must fail each time.
- **Gates**: `make test-parallel` (whole repo), `stylua --check .`, lua-language-server lint 3.19.2 at `--checklevel=Warning` (CI requires it), no new `_G` names that collide with other specs.
- **Bench**: no packer bench exists; use `scripts/bench-startup.sh 10 warm <appname>` and an interleaved `hyperfine` of main and the worktree (40 runs each): nothing runs unless an install happens, so no regression is allowed. The per-tick drawing cost (1.21 ms exact, 0.40 ms compact, measured) is recorded in Research; re-measure in the real window.
- **E2E in a real tmux session** with `NVIM_APPNAME=BeastVim-packer-install-logo` (its own data dir; the first launch installs plugins from the lockfile). To see the page again, delete the plugin folders in that data dir (not the repo lockfile) and restart. Map to the PM scenarios:
  1. First install: terminal 130 x 72 (exact), capture the pane every 0.3 s with colors: the fill grows from the middle, never on spaces, the bottom-right message shows the true percent, the dashboard appears at the end.
  2. Burst: a plugin set where several finish together (the local-repos stub in the wiring spec) plus a visual check of the sweep.
  3. Failure: a spec with an unreachable source: the page reaches 100%, then today's message and the "Failed" list.
  4. Small terminal: 100 x 45 (compact), 200 x 45 (compact), 60 x 20 (no logo).
  5. Resize during the install with `tmux resize-window`.
  6. Nothing to install: normal start, no page.
  7. Replace the logo: a different drawing through the `install.logos` setting.
  8. Unusable logo: missing file, tab, emoji: percent and caption only, the reason in the log.
  9. Update (`u`) and retry (`r`) from the dashboard: no logo, as today.
  Look at the real rendering and be picky (centering, no gaps, no stray text, the box straight).

# Success Criteria

- [x] The first-start install page shows the logo, the overall percent and "Installing plugins"; no per-plugin list, timers or counter.
- [x] The fill starts in the middle of the drawing, grows outward, touches only characters of the drawing; 0% none, 100% all, in between `round(N x p / 100)`.
- [x] A jump from 25% to 72% sweeps in a fraction of a second; the bottom-right message is immediate; at 100% the page waits for the sweep, then the dashboard opens.
- [x] A failed plugin still lets the percent reach 100%, reported afterwards as today.
- [x] The size is the largest drawing that fits width and height; too small, or an unusable logo file, gives percent and caption only; resize re-evaluates; install is never affected.
- [x] A different drawing in the setting works with no other change.
- [x] Update and retry from the dashboard behave as today (no logo).
- [x] The new highlight groups are defined before the first draw; they follow the color scheme.
- [x] New specs pass, each mutation-checked; whole suite, stylua and the CI lint pass.
- [x] No startup regression (interleaved hyperfine, `bench-startup.sh`).
- [x] Codemap updated through `update-codemap`; the packer row of the tracker is `done` with this PR number; the logo assets are committed.
- [x] Commits are small and conventional, with no `Co-Authored-By` line, and the PR description has no "Generated by" line.

---

## Completed

2026-12-26. Six phases: pure logo module, ease and settings, logo files and loader, install view, wiring to `Progress`, docs.

- `bcb7cd2` feat(packer): logo module, parse a drawing and compute the fill order
- `a12ba7c` feat(packer): ease.step, a damped follower with a floor
- `5d7c5fb` feat(packer): install.smoothing and install.logos settings
- `e793311` feat(packer): add the wolf logo drawings, exact and compact
- `3b840b3` feat(packer): load the logo files and pick one by terminal size
- `3deb0d4` feat(packer): highlight groups for the install logo
- `d874e67` feat(packer): install page view, a logo that fills from the middle
- `3e2aa3b` feat(packer): show the install page from the Progress event, then the dashboard
- `90a2b62` docs(packer): codemap for the install page
- `f2dbf16` docs(nvim-0.13): packer row done
- `0efa02c` docs(packer): install logo PM and dev spec

Verification: packer specs 128 plus 19 install specs run green, every new module mutation-checked (the only survivors were an equivalent `<=` in `ease.step` and a no-op mutation); stylua and lua-language-server 3.19.2 (`--checklevel=Warning`) clean. Startup: hyperfine interleaved 3 x 20 runs, main 59.6 to 60.9 ms against 57.9 to 58.3 ms here; `bench-startup.sh` 60.2 ms. tmux E2E on a real first install: 130x72 exact wolf (fill grows from the middle, 2179 of 2294 cells at 95%, dashboard after 100%), 100x45 and 200x45 compact, 60x20 percent and caption only, resize from 130x72 to 100x45 switches to the compact drawing. Whole suite: `test/libs/treesitter/context_highlight_spec.lua` "replays the lua highlights" fails here and on `main` alike (the local nvim-treesitter query adds `@constant.lua`), unrelated; `gitdir_spec` failed once under parallel load and passed on rerun.
