# Neovim 0.13 preparation

Snapshot: 2026-12-01. Installed: v0.12.6. Upstream: milestone 0.13 due today with 3 open issues, nightly = master 3811b8440.
Sources: `_source/news.txt`, `_source/deprecated.txt`, `_source/pack.txt`. Shared agent brief: `_source/BRIEF.md`.

Progress per lib: [`TRACKER.md`](TRACKER.md).

## TL;DR

- No hard blockers, but two P0 items would break things on 0.13: `BufModifiedSet` (removed) and the ui2 config keys in `libs/messages`.
- Both P0 fixes can be applied now on 0.12 with no behavior change.
- Your four favorites: multicursor (adopt, P1), `vim.pack` manifest (`pkg.json`, mostly already delegated, wait on the bvim repos), `vim.async` (adopt for new code; our time-sliced scheduler was later removed, see `TRACKER.md` row `async`), `vim.ui.img` (Kitty-only and still moving, defer).
- Everything here is research. No repo code outside `nvim-0.13/` was changed. Many upstream details are marked UNVERIFIED in the individual files because 0.13 is not installed; re-verify after install.

## Reports

| # | File | Priority | Effort | Headline |
|---|---|---|---|---|
| 09 | [breaking-changes-audit](09-breaking-changes-audit.md) | P0 | S | Master checklist. No blockers beyond the two P0s below |
| 11 | [editor-events-perf](11-editor-events-perf.md) | P0 | S | `BufModifiedSet` removed, used in tabline, breadcrumb, starter. `dir` buffer, `:restart`, `TabMoved` are P1 |
| 07 | [ui2-messages](07-ui2-messages.md) | P0 | S | `ui2.enable()` errors on removed keys; `libs/messages/config.lua` would break startup |
| 01 | [multicursor](01-multicursor.md) | P1 | S | Merged. Nothing breaks. `<C-l>` mapping shadows the new clear-cursors key |
| 10 | [lua-stdlib-api](10-lua-stdlib-api.md) | P1/P2 | S | `vim.uri_to_fname` rename, `vim.fs.find` symlink semantics, `nvim_win_resize`, `vim.fs.mkdir` |
| 03 | [vim-async](03-vim-async.md) | P2 | M | `libs/async` removed (it stalled when the editor was idle). Adopt `vim.async` for I/O in new code |
| 04 | [vim-pack-manifest](04-vim-pack-manifest.md) | P2 | S | `pkg.json` packspec merged. Packer already delegates install/update/lockfile |
| 05 | [lsp](05-lsp.md) | P2 | S | Almost all additive. Smoke test `client/registerCapability` wrapper and cmd cwd = root_dir |
| 06 | [treesitter](06-treesitter.md) | P2 | S | One deprecated call (`autopairs/skip.lua:48`). `select()`, `@noconceal`, injection perf |
| 08 | [options-statusline](08-options-statusline.md) | P2 | S | No breakage. `scrolloffpad`, `winpinned` opportunities. Shortest report, needs upstream doc check |
| 02 | [vim-ui-img](02-vim-ui-img.md) | P2 | S | Kitty/PNG only, absolute placement. Cannot replace `libs/image`. Defer |

## Apply-now list (safe on 0.12, no behavior change)

1. DONE: `BufModifiedSet` replaced behind `Util.modified.on_change` (`lua/beast/util/modified.lua`). Correction to the audit: `OptionSet modified` does NOT fire for edits on 0.12.6 (verified in tmux); it only exists from 0.13 (neovim#35610, deferred, buffer is current, `<abuf>` unset). So the helper picks the event by `exists("##BufModifiedSet")`.
2. DONE: ui2 option shape in `libs/messages` (see item below).
2. `libs/messages`: version-gate ui2 opts (`msg.msg.timeout`, `target` -> `targets.default`, `messagesopt` timeout on 0.13 only), `pcall` the `enable()` call. Also review reliance on private `vim._core.ui2`.
3. Rename `buffer` to `buf` in autocmd calls (about 23 sites). 0.12.6 accepts `buf`. Keymap sites (about 54) are a separate decision, see below.
4. Route the 5 direct `nvim_win_set_width/height` calls through `libs/window/win.lua`, so the later `nvim_win_resize` swap is one place.
5. Cleanups: 7 bare `vim.loop` to `vim.uv`, dead `vim.highlight` fallback (`treesitter/context/render.lua:270`), legacy branches in `util/lsp.lua`.
6. Audit symlink behavior of `vim.fs.find(type="file", upward)` at `util/lsp.lua:66` and `typescript.bvim/lua/typescript/init.lua:179`.
7. Audit CTRL-C in `SystemObj:wait()` (now errors "interrupted" instead of code 124): `packer/ui.lua:1530`, `gh/api.lua:72`, `git/remote.lua:112`, `git/health.lua:115`.

## Needs 0.13 (feature-detect or wait)

`vim.uri.*` renames, `nvim_win_resize`, `get_captures`, `vim.hl.hl_op`, `vim.fs.mkdir/slug`, Lua-function options, multicursor, `vim.pack` new `get()` options, `vim.treesitter.select()`.

## Decisions needed from you

1. **0.12 support after 0.13 ships?** Drives shims vs direct swaps in reports 03, 08, 10 and the apply-now items. Recommended default: keep 0.12 compatible until you install 0.13 and verify, then cut over.
2. **Ship the P0 fixes now** (dual 0.12/0.13)? Recommended: yes.
3. **Multicursor:** clear key (`;`, `<Esc>`, leader), add a `<C-n>` add-next-match key, make `Q`/`zq` inert in explorer/finder/select buffers. No `Q` compat shim recommended.
4. **`nvim .`:** wipe, keep, or redirect the new `filetype=directory` buffer to the explorer.
5. **`:restart` session restore vs `libs/session`:** replace or coexist (use `v:startreason` to avoid double restore).
6. **`Key` lib spec field `buffer` -> `buf`**, or translate only at the `vim.keymap.*` boundary.
7. **`vim.lsp.foldtext()`** in scope? Conflicts with statuscolumn `foldtext=""`.
8. **`vim.ui.img`:** defer until #39496 lands (recommended) or accept a dual Kitty path.
9. **bvim language repos:** add `pkg.json` with `engines.nvim` now or after 0.13 (recommended: after).

## Suggested order once 0.13 is installed

1. Install 0.13 side by side, run `NVIM_APPNAME=BeastVim nvim` and `:checkhealth`. Check startup errors against the P0 items.
2. Re-run `make test`, the headless benches and `bench-ux.sh all`; compare to a 0.12.6 baseline (finder cancel latency and key-to-paint matter most for report 03).
3. Verify the UNVERIFIED items per report (each has a list).
4. Migrate feature by feature, one dev spec per feature: multicursor first, then `vim.async` I/O adoption, `dir`/session, `vim.pack` extras.

## Open upstream items to watch

#37727 (unmanaged plugins, breaking for packer paths), #39496 and #41287 (`vim.ui.img` placement), #42639, #41818 and #42040 (multicursor), #41474 follow-ups (ui2 options), #34778 (packspec tracking).
