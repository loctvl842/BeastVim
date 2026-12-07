# Options and statusline-family rendering (0.13)

## TL;DR
- 0.13 changes `%=`/`%<` semantics only INSIDE item groups `%(...%)`, plus default group truncation; vim.opt chaining of infix ops is removed; `vim.opt:get()` shape changes for key:value options.
- BeastVim impact: no breakage found. All render paths use `%!v:lua...` returning flat strings with no `%(` groups; `%<`/`%=` are top-level; no chained vim.opt operators; no `:get()` on changed options.
- Action: verify with a 0.13 smoke run (statusline/tabline/winbar/titlestring), then optionally adopt `%#(...%#)`, `scrolloffpad`, `winpinned`, Lua-function exprs.
- Priority P2 (no breakage); effort S (verify) / M (opportunities).

## Upstream status
All items below are listed in nvim-0.13/_source/news.txt (nightly 3811b8440), i.e. merged on master. 0.13 not released; milestone 2026-12-01. PR numbers were NOT looked up (UNVERIFIED); doc tags are cited instead. Statusline `%#(...%#)`, `%0{`, 'winpinned', 'scrolloffpad', 'previewpopup' are new options/items - re-check docs at release for any final naming changes.

## What it is
Breaking (news.txt "Breaking changes" / OPTIONS, ~l.186-203):
- `%=` is no longer ignored in item groups; it applies to the containing group and its `minwid` (e.g. `%-20.20(left%=right%)`).
- `%<` inside a group applies only to that group and its `maxwid`; multiple `%<` are now effective.
- Default truncation of a group is now at the first contained item (restore old left-truncation by starting the group with `%<`).
- Same for 'rulerformat', 'statuscolumn', 'tabline', 'winbar', 'titlestring', 'iconstring'.
- 'rulerformat' can no longer be empty (default expression restored). With ui2, ruler is no longer a fixed-width left-aligned box; use `%-20.20(...%)`.
- `vim.opt` no longer chains infix ops: `vim.opt.wildignore + '*.o' + '*.obj'` -> `vim.opt.wildignore + {'*.o','*.obj'}`.
- `vim.opt.x:get()`: "key:value" list options (diffopt, mousescroll) return `{key=value}` map instead of `"key:value"` strings; `,,` convention not reconstructed in structured view.
- `vim.o`, `vim.opt`, `nvim_set_option_value()` expand `~` and `$ENV` (|expand-env|).

Additions:
- `%=` in groups separates alignment sections until `minwid`; `%<` controls group truncation to `maxwid`; `%0{expr}` inserts result verbatim (no `%` re-parse, see |stl-%0{|); `%#(...%#)` highlight scope.
- 'scrolloffpad' (center cursor at EOF), 'winpinned' (window not closed unless targeted), 'previewpopup', 'packlockfile' (vim.pack lockfile path), 'completeopt' += `pathopt`, 'messagesopt' pager/timeout, 'shortmess' flag `u` (silence undo/redo msgs), 'scrollback' valid in prompt buffers, 'wrap' conceal-aware (extmark `conceal` and treesitter conceal; not syn-conceal/matchadd/ephemeral).
- `vim.o` table-style assignment; Lua functions/closures assignable to func/expr options (`vim.wo.foldexpr`, `vim.bo.indentexpr`, `vim.o.operatorfunc`); reading from Lua returns the function, from Vimscript/RPC a `"<Lua ...>"` hint string.
- `nvim_set_option_value(..., {operation=...})` modifies existing value (append/prepend/remove) and returns the new value.
- Tabpage-local 'cmdheight' (gettabvar, gettabwinvar, nvim_get/set_option_value, nvim_get_option_info2).
- 'statuscolumn' click labels can differ per row; `v:virtnum` and `v:lnum` available in click callback.
- hl-CursorLineFold / hl-CursorLineSign always used when 'cursorline' set.
- Extmarks: `virt_lines_overflow` accepts "wrap"/"auto"; `virt_lines` can extend the last `hl` to end of line.
- Default 'statusline' shows SSH hostname (hl-StatusLineRemote); 'rulerformat' default now a statusline expression.

## Impact on BeastVim
| File / lib | Current code | Effect in 0.13 |
|---|---|---|
| lua/beast/libs/statusline/init.lua:277,294-306 | `%!v:lua...render()`; emits `%<` first, `%#hl#`, `%=` x2, flat (no groups) | None. Top-level `%=`/`%<` semantics unchanged. Safe. |
| lua/beast/libs/statusline/config.lua:15 | `truncate_marker = "%<"` | None (top-level). |
| lua/beast/libs/tabline/init.lua:170-173, sections/*.lua | `%#hl#`, `%=`, `%@v:lua...@`, `%NT`, no `%(` | None. |
| lua/beast/libs/breadcrumb/* , cheatsheet/main.lua:64, packer/ui.lua:303 | winbar strings with `%#hl#...%*`, no groups | None. |
| lua/beast/option.lua:116 | `titlestring = "%<%F %= - BeastVim"` (top level, no group) | None; `%=` in titlestring top-level behaviour unchanged. |
| lua/beast/libs/statuscolumn/init.lua:90, fold.lua:34, view/diff.lua:319 | `%!` expr returning `%#hl#text%*`, no groups | None. No click `%@` labels used, so per-row labels not needed. |
| lua/beast/option.lua:67 `local o = vim.opt` | plain assignments, `:append("cS")`, `:remove("curdir")`; only single-op calls (grep `vim.opt` found no chained `+`/`-`/`^`) | No breakage. |
| lua/beast/libs/statuscolumn/fold.lua:45 | `vim.opt.fillchars:get()` -> `fc.foldopen/foldclose` | fillchars is a plain key:value dict (already map). Not in the changed-shape list (diffopt/mousescroll are). Likely unchanged; UNVERIFIED on nightly - quick check below. |
| libs/packer/builtin.lua:244 | `vim.opt.formatexpr = "v:lua.require'conform'.formatexpr()"` | Works. Opportunity: assign Lua fn. |
| libs/treesitter/init.lua:124,158 | `indentexpr` / `foldexpr` as `v:lua.` strings | Works. Opportunity: assign Lua functions directly (no `v:lua` string, no global-require lookup). |
| libs/input/ui.lua:130 | `completefunc = "v:lua.require'...'.completefunc"`, comment says 'completefunc' can only hold a global function name | Opportunity: pass closure, drop the shared `opts` indirection (ui.lua:15-16). |
| libs/key/builtin.lua:74 | `vim.opt.scrolloff = 999 - vim.o.scrolloff` "pinned scrolloff" hack | Opportunity: 'scrolloffpad' (see below) is related but not a replacement. |
| lua/beast/option.lua:71, libs/window/frame.lua:57, toast/stack.lua:15, notify/stack.lua | `cmdheight = 0` global, `vim.o.cmdheight` read | cmdheight becomes tabpage-local; `vim.o.cmdheight` still reads the current tab. Fine with a uniform 0. Only matters if some tab ends up != 0 (ui2 may raise it, news l.624). |
| lua/beast/libs/treesitter/context/render.lua:380, libs/bigfile/window.lua:24-31 | `nvim_get/set_option_value(..., {scope="local", win=})` | None. |
| lua/beast/option.lua:70 completeopt `{"menu","menuone","noselect"}` | table assign | None; `pathopt` optional. |
| lua/beast/option.lua:93 `shortmess:append("cS")`, starter `append("I")` | single ops | None; option: add `u`. |
| lua/beast/libs/starter/init.lua:233-366 | virt_lines intro | None; `virt_lines_overflow`/hl-extend are new options only. |
| lua/beast/libs/scroll/init.lua:130 | smooth-scroll animation, forces `scrolloff=0`, `virtualedit=all` during animation | See opportunities. |

## Migration / adoption plan
1. Smoke test on 0.13 nightly (verify: no errors, visuals identical):
   `NVIM_APPNAME=BeastVim nvim` and inspect statusline, tabline (click targets), breadcrumb winbar, statuscolumn (fold glyphs, signs, cursorline), titlestring. Also `:checkhealth beast`.
2. Check `vim.opt.fillchars:get()` shape: `NVIM_APPNAME=BeastVim nvim --headless +'lua print(vim.inspect(vim.opt.fillchars:get()))' +q` on 0.12 and 0.13 and diff (verify identical keys; fold.lua:45 depends on it).
3. Cursorline hl: with 'cursorline' on, CursorLineSign/CursorLineFold are now always used. Statuscolumn lib emits its own `%#hl#` per sign (statuscolumn/init.lua:90) and fold.lua:34; confirm cursor-row sign/fold cells still look right (verify: screenshot cursor row with a diagnostic sign and a fold; define the two groups in the colorscheme if mismatched with CursorLineNr).
4. Optional: add `shortmess` flag `u` only if undo/redo messages are noisy (messages lib handles ui2 anyway).
5. Optional (opportunity) 'scrolloffpad': set `vim.o.scrolloffpad` (check doc for type; UNVERIFIED whether bool or number) so the cursor can center at EOF; evaluate against libs/scroll animation (scroll animates via <C-e>/<C-y> and sets scrolloff=0 at scroll/init.lua:130 - confirm the pad does not fight the animation near EOF). The `<leader>to` 999-scrolloff toggle (key/builtin.lua:74) is a typewriter-mode hack; scrolloffpad may make it cleaner at EOF. Gate by `vim.fn.exists('&scrolloffpad') == 1`.
6. Optional 'winpinned': libs/window (frame/layout/animate) manipulates window sizes, not closing; explorer/finder/view float windows close themselves via nvim_win_close with explicit targeting, which per docs is still allowed. Candidate: pin the explorer/sidebar windows against `:only`/`<C-w>o`/`:close` from other windows. Needs doc read of exact semantics (UNVERIFIED) and a check against libs/window layout code that closes windows.
7. Optional Lua-function options: treesitter/init.lua:124/158 and input/ui.lua:130 can pass closures. Must feature-detect (0.12 requires strings). Use `vim.fn.has('nvim-0.13') == 1`. Low value; keep strings until 0.12 support is dropped. Note health checks compare `vim.wo.winbar == WINBAR_EXPR` (breadcrumb/health.lua:70) - such comparisons break if those options become functions, so only apply to foldexpr/indentexpr.
8. Optional statusline: `%#(...%#)` highlight scope could replace manual `%#hl#...%*` pairs in breadcrumb/filepath.lua and statuscolumn (cleaner reset semantics); `%0{}` helps when an expression result contains `%` (filenames with `%` in statusline items, util.lua:72 area). Gate by version; keep fallback for 0.12.
9. Optional: 'previewpopup' (preview window as popup) - no current BeastVim use of preview window found; 'packlockfile' - BeastVim uses own libs/packer, not vim.pack, so N/A.
10. Optional: 'wrap' conceal-aware + `conceallevel=0` in option.lua:75 means no effect for default config; markdown conceal use would benefit.

## Risks and open questions
- Per-group semantics matter only if future code adds `%(...%)`. If so, put `%<` at group start to keep old left-truncation, and test with narrow widths.
- libs/statusline truncation is done in Lua (truncate.fit) plus a single leading `%<`; behaviour with the new default is unchanged since no group.
- Tabpage-local cmdheight: toast/stack.lua and window/frame.lua read the current tab's value, correct per-tab. Confirm ui2 (messages lib) does not set a nonzero cmdheight on one tab (news l.624 says ui2 cmdline may grow beyond 'cmdheight').
- Exact doc semantics for scrolloffpad/winpinned/previewpopup not read from upstream docs here; fetch runtime/doc/options.txt before implementing (UNVERIFIED).
- PR numbers not collected; use `gh search prs --repo neovim/neovim "scrolloffpad" --merged` when writing a dev spec.
- Decision for coordinator: adopt Lua-function exprs only after dropping 0.12 support; otherwise feature-detect.
