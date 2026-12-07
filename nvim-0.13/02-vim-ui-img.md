# vim.ui.img (terminal image display)

## TL;DR
- 0.13 adds an EXPERIMENTAL `vim.ui.img` (set/get/del). It is Kitty-protocol only, PNG only, positioned in absolute screen cells. The health check moved to `:checkhealth vim.health`.
- It does NOT cover what `lua/beast/libs/image` needs: no iTerm2/OSC 1337 (WezTerm/iTerm2), no sixel, no tmux passthrough, no window/extmark anchoring, no non-PNG, no sizing/fit logic.
- Impact: low. Replacing the protocol layer now would regress WezTerm/iTerm2/tmux users. Only the Kitty branch (`protocol.kitty_seq` + `kitty_delete_seq`) is a candidate to delegate.
- Action: keep the lib; add an optional Kitty backend that delegates to `vim.ui.img` behind feature detection; revisit when relative (buffer/editor) placement lands upstream. Priority P2, effort S (Kitty delegation) / L (full replacement, blocked upstream).

## Upstream status
- Merged: #37914 "implement vim.ui.img api" (2026-04-26). #39449 health check, #39456 docs placement, #40782 "move vim.ui.img healthchecks into vim.health" (2026-07-17; this is the news.txt line 72 item).
- Open, not in milestone: #39496 "relative images (editor & buffer) using unicode placeholder" (adds `relative = ui|editor|buffer`, `buf`; last updated 2026-10-06, no review decision). #41287 "ext_images UI events for vim.ui.img" (stacked on #39496, for Neovide etc.; updated 2026-11-14). #41281 closed (superseded by #41287).
- Stability: module docs say "EXPERIMENTAL: This API may change in the future. Its semantics are not yet finalized." Currently "supports PNG images via the Kitty graphics protocol". Replaceable backend by overriding `vim.ui.img` with a table providing set/get/del.
- news.txt line 452: "`vim.ui.img` can display images. Use `:checkhealth vim.health` to confirm your terminal supports it." Docs: lua.txt `*vim.ui.img*`, `vim.ui.img.set()/get()/del()`.
- Source verified from upstream master: `runtime/lua/vim/ui/img.lua`, `runtime/lua/vim/ui/img/_kitty.lua`, `runtime/lua/vim/health/health.lua` (check_graphics).

## What it is
```lua
-- docs example
local id = vim.ui.img.set(vim.fn.readblob('/path/to/img.png'),
  { row = 5, col = 10, width = 40, height = 20, zindex = 50 })
vim.ui.img.set(id, { row = 8, col = 12 })   -- move/resize (re-place only, no retransmit)
local opts = vim.ui.img.get(id)             -- deep copy of last opts
vim.ui.img.del(id)                          -- one
vim.ui.img.del(math.huge)                   -- all (also auto-run on VimLeavePre)
```
Opts: `row`, `col` (1-indexed, absolute terminal cells), `width`, `height` (cells), `zindex`. Nothing else.

Implementation facts (`_kitty.lua`):
- Transmit `a=t,f=100` (PNG only), direct `t=d`, base64 in 4096-byte chunks, `q=2`; then place `a=p` with `C=1`, cursor save/hide/move/restore. Output goes through `nvim_ui_send` (not `v:stderr`).
- IDs: 10-bit pid hash + counter; `set(id, opts)` merges opts and re-places the same placement (flicker-free move).
- No tmux DCS wrapping, no cell-pixel query, no aspect fit (omit width/height and the terminal uses native size), no file-path transmission (`t=f` is a noted future idea), no cleanup on window close/resize (caller's job).
- Support probe is private: `vim.ui.img._supported({timeout, chan})` does an APC query `a=q` via `vim.tty.query_apc`, blocking up to 1s. Returns false on `Apple_Terminal` or when no UI has `stdout_tty`. The public way is `:checkhealth vim.health` ("Graphics protocol" under Terminal section). Do not depend on the `_` function.
- Terminal reality: Kitty, Ghostty yes. WezTerm: kitty graphics is off by default (`enable_kitty_graphics`), UNVERIFIED for current stable. iTerm2 does not speak kitty graphics. Sixel is not supported by the API at all (only protocol in PR set is Kitty).

## Impact on BeastVim
What `lua/beast/libs/image` is (783 LOC, verified by reading all four files):
- `init.lua` (286): `is_image(path)`, `protocol()`, `supported()`, `render(win, path, opts)`, `clear()`; tmux pane offset via `tmux display-message` cached until VimResized; iTerm2 erase-by-ECH-rect with Normal bg, clipped to window; single `last_placement`; 10 MiB cap; centring/fit.
- `protocol.lua` (170): env-based detect (WezTerm/iTerm.app -> "iterm", Ghostty/Kitty -> "kitty", Zellij -> none), `at_cursor`, `iterm_seq` (OSC 1337), `kitty_seq` (fixed id 1, PNG only), `kitty_delete_seq`, `erase_rect_seq`, `tmux_wrap`.
- `dimensions.lua` (140): header-byte size parse for PNG/JPEG/GIF/BMP/WebP (no decode), TIOCGWINSZ FFI `cell_aspect`, `fit_cells`.
- `viewer.lua` (187): `BufReadCmd` takeover for image files (`nowrite` buf, statuscolumn disabled), redraw on WinScrolled/VimResized/WinResized (debounced 60 ms), clear on BufWinLeave/WinClosed.

Consumers (grep of `lua/`, verified; there is NO markdown/inline-in-buffer image rendering, NO explorer use, NO cache or format conversion in the repo today):

| File | Current use | vim.ui.img effect |
|---|---|---|
| `lua/beast/init.lua:98` | eager `image.viewer.setup(cfg.image or {})` | none unless backend swapped; viewer logic (BufReadCmd, redraw, clear) stays |
| `lua/beast/libs/finder/ui/preview.lua:71,93,134,149,219` | `image.render(view.win, file, {cell_ratio})`, `is_image`, `supported`, `clear` | unchanged API if facade preserved |
| `lua/beast/libs/finder/session.lua:292` | `image.clear()` before closing windows; redraw at :382 | same |
| `lua/beast/libs/finder/config.lua:6-7` | `preview_image`, `preview_image_cell_ratio` | cell_ratio still needed (vim.ui.img has no fit) |
| `docs/CODEMAP/libraries.md:~650`, `architecture.md:118` | docs | update if backend changes |

Comparison of capabilities:

| Need | BeastVim image lib | vim.ui.img (0.13) | Verdict |
|---|---|---|---|
| Kitty/Ghostty | yes (PNG) | yes (PNG) | can delegate |
| iTerm2 / WezTerm (OSC 1337) | yes | no | must keep |
| Sixel | no | no | n/a |
| JPEG/GIF/WebP/BMP display | iterm only (terminal decodes); kitty bails to text | PNG only | keep iterm path; no gain |
| tmux passthrough + pane offset | yes | no (and absolute coords would be wrong in tmux) | must keep |
| Window-anchored fit + centre | yes (screenpos, gutter, aspect) | no (absolute row/col only) | keep |
| Cell pixel aspect | yes (ioctl FFI) | no (PR #39496 adds a CSI 16t query) | keep for now |
| Erase on overlay/resize | iterm rect-erase, kitty delete | `del(id)` only | keep |
| Support detect | env vars, sync, no tty round-trip | blocking APC query (private), 1s timeout | keep env detect (instant, works in tmux) |
| Multi-image / ids / zindex / move | single image | multi-id, zindex, cheap re-place | opportunity (kitty only) |

Breaking: nothing. `vim.ui.img` is additive; no BeastVim code uses it. Name does not collide.
Opportunity: for the Kitty branch, moving a placement via `set(id, {row,col})` avoids re-transmitting the whole base64 payload on every resize (current `kitty_seq` re-sends the full image each `render`). This is the only concrete win.

## Migration / adoption plan
Recommendation: do NOT replace the protocol layer. Narrow plan:
1. Wait/decide: no action required for 0.13 compatibility. Verify: on 0.13 nightly, run the finder image preview in Ghostty/WezTerm/tmux and confirm unchanged (`NVIM_APPNAME=BeastVim nvim`, finder over a png).
2. Optional Kitty backend (P2): in `protocol.lua`/`init.lua`, when `protocol == "kitty"` and `vim.ui.img` exists, call `vim.ui.img.set(bytes, {row=draw_row+row_off, col=..., width=draw_w, height=draw_h})` on first draw, `set(id, {...})` on resize re-render of the same file, `del(id)` in `clear()`. Keep the existing raw path as the fallback for 0.12 (`if vim.ui and vim.ui.img then`). Keep the png check (`is_png`). Verify: Ghostty finder preview moves/resizes with no flicker and no leaked placement after `<Esc>`; compare bytes written (no re-transmit on resize).
   - Caveat: when delegating, drop `erase_last`/id=1 handling for kitty only; tmux still needs a raw path since `nvim_ui_send` is not DCS-wrapped. So under `$TMUX` keep the current path. This makes the delegation Ghostty/Kitty non-tmux only, which is a small slice of users. Weigh against carrying two Kitty code paths (violates "no duplication"); likely not worth it.
3. Do not touch: `dimensions.lua`, `viewer.lua`, finder consumers. They are protocol-agnostic and are the real value.
4. Revisit when #39496 merges: `relative = "buffer"` with extmarks/unicode placeholders could enable true inline/scrolling images (placeholder cells live in the grid, so they survive redraws and tmux). That would remove the "re-render after repaint" burden for Kitty-class terminals. Only then reconsider the refactor: image lib becomes `detect -> {vim.ui.img (kitty+placeholder) | iterm legacy}`. Verify against the final API before any work.
5. Docs: if step 2 is done, update `docs/CODEMAP/libraries.md` image section.

## Risks and open questions
- API is experimental and unmerged pieces (relative placement, ext_images) will reshape it; coupling now means churn.
- Kitty-only + PNG-only means WezTerm and iTerm2 users (detected as "iterm" today) gain nothing. Whether WezTerm users have `enable_kitty_graphics` is UNVERIFIED, so the iterm path must stay as default there.
- `nvim_ui_send` bypasses tmux wrapping; verify whether upstream will add passthrough (not seen in merged code; the health check only warns about tmux).
- `vim.ui.img._supported()` blocks up to 1s and is private; avoid in startup or finder hot path. Keep env detection.
- Open question for coordinator: is a dual Kitty path (raw + vim.ui.img) acceptable, or defer entirely until relative placement ships? Recommendation: defer.
- No markdown inline image rendering exists in the repo; the BRIEF's "markdown/inline rendering, caching, conversions" keep-list has nothing to keep beyond the viewer and header-byte size probing. If such features are planned, #39496 is the thing to track.
