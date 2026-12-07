# ui2 and the message / cmdline / UI stack in 0.13

## TL;DR
- 0.13 removes ui2 config keys `msg.msg.timeout` and `pager_char`: `ui2.enable()` now `error()`s if they are passed (they moved to 'messagesopt'). The default message target is also now `targets.default`, not `msg.target`.
- Impact: `lua/beast/libs/messages/config.lua` passes `msg.msg.timeout = 4000` and `msg.target = "msg"`. On 0.13 that is a startup error (enable is not pcall'd), and even without it the default target would silently become "cmd".
- Action: gate the ui2 opts on `nvim-0.13`, move timeout to `vim.o.messagesopt`, use `targets.default = "msg"`. Keep ui2 (already adopted); keep select/input/confirm/notify/toast, they are not replaced.
- Priority P0 (breaks startup on 0.13), effort S. The rest (progress events, cmdwin, ruler) is P2 opportunity.

## Upstream status
All merged on master (nightly 3811b8440), ui2 is still labelled experimental ("WARNING: experimental feature" in `runtime/lua/vim/_core/ui2.lua`), module path still private `vim._core.ui2`.
- #41474 feat(ui2): lift ui2 options into 'messagesopt' (part 1) - merged 2026-08-25. Adds items `maxheight`, `pager`, `timeout`. "part 1": more options may still move before release.
- #40993 feat(ui2): remove enter-pager-via-<CR> default mapping - merged 2026-08-17. Pager key is now opt-in (`:set messagesopt+=pager:<CR>`).
- #41468 / #41465 / #42963 / #42614 / #41179 fixes around the pager key (keycode aliases, getchar() input no longer mistaken for the pager char, Insert/Terminal mode).
- #42960 fix(ui2): cmdline resizes windows -> with 'cmdheight' 0 (or cmdline taller than cmdheight) the cmdline overlays windows.
- #41508 fix(ui2): cmdwin is not special; #43011 pager placement with cmdwin.
- #42793 fix(messages): hit-enter prompt blocks events - merged 2026-11-10. Legacy prompt now processes `vim.schedule` callbacks, timers, RPC; `nvim_get_mode().blocking=false`; redraw postponed.
- #39280 "progress" kind for busy messages; #34846 `nvim_echo` can emit Progress; #36730 'messagesopt' `progress:` item (nightly doc: `progress:c` default; empty hides progress from cmdline). news: `msg_show.completion` -> `msg_show.progress`; slow :write/:edit emit `msg_show.progress`.
- #39488 feat(ui): use vim.ui.select for :oldfiles, :recover (news also lists :tselect, z=). #39570 `opts.scope` in `vim.ui.input` (#39906 is a backport title, so scope may already be in a 0.12.x - UNVERIFIED which patch).
- Statusline/ruler: #40369 feat(statusline)!: `%=` in item groups, `%<` scoped to item groups; 'rulerformat' default is a statusline expression and cannot be set empty.

## What it is
New ui2 contract (nightly `ui2.lua`):
```lua
require('vim._core.ui2').enable({
  msg = { targets = { default = 'msg', list_cmd = 'pager' },   -- string or table; 'default' key = fallback
          dialog = { height = 0.5 }, msg = { height = 0.5 }, pager = { height = 0.999 } },
})
vim.o.messagesopt = 'hit-enter,history:500,progress:c,timeout:4000,pager:<CR>,maxheight:50'
```
- `validate_old_cfg` raises: `ui2: config key "msg.msg.timeout" was removed, set "timeout" in the 'messagesopt' option instead` (same for `pager_char`, `msg.cmd.height` -> `maxheight`).
- `M.msg_show(kind, content, replace_last, _, append, id, trigger)` - handlers now receive an `id` (string/int, targets can match its prefix as a Lua pattern) and a `trigger` (e.g. `typed_cmd`). Target resolution: trigger -> id pattern -> kind -> `targets.default`. Plain `msg.target` is gone.
- Window setup: `cmd` window is `winpinned`; `msg/dialog/pager` are floats anchored to `laststatus`; FileType is still fired per window type with filetype `cmd|msg|dialog|pager` (BeastVim's FileType "msg" hook remains valid).
- Other 0.13 UI items: dialog scrolls with mouse wheel ('mousescroll'); `[+x]` spill uses `hl-MoreMsg`; float border hl groups combine with window-local Normal bg; new `Dimmed` highlight; `nvim_open_win` `zindex` picks dimmed cursor for unfocused float over cursor; bottom-right cell is no longer left empty with ruler; `nvim_echo` distinguishes percent 0 from omitted.
- cmdwin (`q:`) is now a normal buffer+window (not a modal loop): windows/tabs can be created while open, `nvim_buf_delete` etc. no longer fail with E11, 'inccommand' works, `CmdwinLeave` workarounds unnecessary, one cmdline level only, char shown via 'statuscolumn'. Ex mode is a persistent cmdwin.

## Impact on BeastVim
| File | Current | Change on 0.13 | Kind |
|---|---|---|---|
| `lua/beast/libs/messages/config.lua` L13-20 | `ui2 = { msg = { target="msg", targets={list_cmd="pager"}, msg={timeout=4000} } }` | `msg.msg.timeout` -> hard error in `enable()`; `target` ignored so default target becomes "cmd" (expanded cmdline overlay with cmdheight=0) instead of the ephemeral msg window | BREAKING P0 |
| `lua/beast/libs/messages/init.lua` L70 | `require("vim._core.ui2").enable(vim.deepcopy(config.ui2))`, no pcall | needs 0.13 branch (see plan); wrap in pcall so a future key removal degrades to defaults instead of aborting startup | BREAKING P0 |
| `messages/init.lua` L82-91 | wraps `messages.msg_show(kind, content, ...)`, forwards `...` | signature gained `id, trigger` but varargs forward them; still works. Router sees `kind` only; `progress` kind is unrouted (falls to ui2) | compatible |
| `messages/init.lua` L19 / `health.lua` | `has("nvim-0.12")` gate | keep; add health check that on 0.13 `vim.o.messagesopt` contains `timeout:` and flag leftover `pager` | adapt |
| `messages/highlights.lua`, FileType "msg" autocmd (init.lua L73-79) | appends `Normal:BeastMessagesMsg` to winhighlight | 0.13 msg window winhighlight is just `Search:,CurSearch:,IncSearch:` (no `Normal:MsgArea`), append still works; verify the leading comma does not yield an invalid group list | verify |
| `lua/beast/option.lua` L71 `cmdheight=0`, L114 `showcmd=false` | cmdheight 0 | 0.13 cmdline overlays windows when taller than cmdheight (#42960): cmdline popup no longer resizes/jumps layout; check `toast/stack.lua` L15 and `finder/layout.lua` L53, `window/frame.lua` L57 which read `vim.o.cmdheight` (unchanged semantics, cmdheight still 0) | opportunity |
| `lua/beast/libs/select/init.lua`, `input/init.lua` | override `vim.ui.select` / `vim.ui.input` globally | New builtin pickers (:browse oldfiles, :recover, :tselect, z=) will route through the override automatically, so they gain the themed UI for free. Check `select/ui.lua` handles `opts.kind`/`format_item` those callers pass (e.g. spell suggestions, `:tselect` items are tables with format_item) | opportunity + verify |
| `input/ui.lua` + `input/position.lua` (cursor-aware) | positions by cursor always; `Beast.Input.Opts` has no `scope` | `vim.ui.input` opts gain `scope` ('cursor'|'line'|'buffer'|'window'|'tabpage'|'editor'|'project'); add `scope` to Opts and let position.lua pick cursor vs window corner/center. Optional | opportunity |
| `lua/beast/libs/confirm` | replaces `vim.fn.confirm` (explicit lib call, not an override) | unaffected; ui2 dialog still handles native `confirm()`/prompts, now with mouse wheel scroll | none |
| `lua/beast/libs/notify`, `toast` | `vim.notify` override, own stack | unaffected by ui2 changes. Toast could subscribe to progress (below) | none |
| `toast/progress.lua` (LSP `LspProgress` only) | no `msg_show.progress` handling | slow :write/:edit and `nvim_echo(kind="progress")` (vim.pack already uses it, #35625) emit `progress` kind msg_show; today they land in ui2 msg window. Opportunity: add a `progress` route in `messages/config.lua` -> Toast progress renderer | opportunity |
| `explorer/autocmds.lua` L182 `CmdlineEnter` -> `restore_cursor`, `packer/builtin.lua` L24 `CmdlineEnter` trigger, `init.lua` L470 | cmdline hooks | CmdlineEnter/Leave still fire; no change. No code in lua/beast references CmdwinEnter/Leave, `getcmdwintype`, or `q:` workarounds (grep: only two comments in toast), so cmdwin rewrite needs no code change | none |
| `toast/stack.lua` L110, `toast/init.lua` L61 | always `vim.schedule` before `nvim_open_win` ("forbidden in textlock e.g. CmdwinEnter") | comment/behavior stays valid; textlock in cmdwin is relaxed upstream but scheduling is harmless | none |
| All `FloatBorder:BeastXBorder` winhighlight maps (notify/input/confirm/select/finder/key) | explicit border hl with own bg | `hl-FloatBorder` now combines with window-local Normal bg: because every lib maps `Normal:` and `FloatBorder:` explicitly, rendering should be unchanged; check borders whose group has no bg on a window whose Normal differs (finder highlights.lua L84 builds `FloatBorder` per ns) | verify visual |
| statusline lib (`libs/statusline`), `laststatus=3` | custom `%!` statusline, ruler hidden | 0.13 ruler is a statusline expression and "bottom-right cell is no longer empty": check the last column of the global statusline and any code using `vim.o.columns - 1` as usable width (UNVERIFIED, grep found no such offset in statusline/context.lua L51-55 but not exhaustively audited) | verify |
| `%<` truncation change (#40369) | statusline/tabline/winbar libs use `%<`? | grep before release; truncation now at first item in a group | verify (other agent's area) |

## Migration / adoption plan
1. Fix the breaking config (messages lib). In `messages/config.lua` split the ui2 opts:
   ```lua
   ui2 = { msg = { targets = { default = "msg", list_cmd = "pager" } } },  -- works on 0.12 too? see step 2
   timeout = 4000,                                                           -- applied via 'messagesopt' on 0.13 only
   ```
   In `messages/init.lua` build opts per version: 0.12 keeps `target="msg"` + `msg.msg.timeout`; 0.13 (`vim.fn.has("nvim-0.13")==1`) sets `targets.default="msg"` and does `vim.opt.messagesopt:append("timeout:4000")` (the item errors E474 on 0.12). Wrap `enable()` in `pcall`; on failure call it with `{}` and warn via Toast.
   Verify: `NVIM_APPNAME=BeastVim nvim` on 0.13 nightly starts clean; `:echo "x"` appears in the ephemeral msg window (not an expanded cmdline) and disappears after ~4s; `:set messagesopt?` shows `timeout:4000`.
2. Confirm 0.12 still works with the 0.13-shaped table: 0.12 ignores unknown `targets.default` (no kind named default) and requires `target`; passing both keys is harmless in both versions (0.13 uses `tbl_deep_extend("keep")`). Prefer one table with both keys plus a 0.13-only messagesopt line, to avoid two code paths. Verify with specs: add a `messages` spec asserting config shape (router is pure/testable, `make test`).
3. Pager: decide keybinding. BeastVim never relied on `<CR>` to enter the pager (not configured), so default behavior (use `g<` or `:messages`) is acceptable. If users miss it: `messagesopt+=pager:<CR>`. Verify: `:echo repeat("x\n", 50)` shows `[+x]`, `g<` opens the pager, `q` closes.
4. Health (`messages/health.lua`): report ui2 availability, version branch, and `messagesopt` timeout/pager items; warn if `ui2.cfg` still has removed keys. Verify `:checkhealth beast` output.
5. Optional: route `progress` kind to Toast. Add to `messages/config.lua` a route `{ kind={"progress"}, ... }` and extend `router.flatten` for the new content; reuse `toast/progress.lua` renderer (refactor first: extract the frame/spinner renderer shared with LspProgress instead of duplicating, per project rule). Needs the `msg_show` progress payload (percent, title, id) - UNVERIFIED shape; read nightly `ui-messages` doc before building. `messagesopt progress:` empty hides them from the cmdline if routed.
6. Optional: `vim.ui.input` `scope` support in `input/position.lua` (guard on `opts.scope` being nil for 0.12). Verify with a spec of position selection per scope.
7. Visual pass on 0.13: float borders (notify/input/confirm/select/finder/key), `[+x]` highlight, statusline last column, `:browse oldfiles`, `:recover`, `:tselect`, `z=` through the themed select, `q:` cmdwin with the finder/explorer open. Use wezterm UX bench (`./scripts/bench-ux.sh all`) after any plugin/extmark change.
8. Do NOT adopt anything for cmdwin; remove nothing. Drop candidates after 0.13-only: the version gate in `messages.available()` stays while 0.12 supported.

## Risks and open questions
- "part 1" in #41474 implies more ui2 options (heights, targets) may still migrate into options before the release; re-diff `ui2.lua` `validate_old_cfg` at release time.
- Trigger name `list_cmd` used in BeastVim config was not found in either runtime's ui2 Lua source (grep 0.12.6 and nightly) - it may come from C `msg_show` triggers; confirm it still routes `:ls`-style output to the pager (UNVERIFIED).
- 0.13 default for `messagesopt` includes `hit-enter`; with ui2 enabled hit-enter is replaced by the `[+x]` spill, but without ui (headless) legacy prompt now processes events (#42793) - benign for specs/benches.
- `vim.o.messagesopt` item `timeout` errors E474 on 0.12; must be version-gated.
- Dimmed hl, zindex dimmed cursor: BeastVim floats that are non-focusable overlays (toast/notify) may now dim the cursor if drawn over it; consider `zindex` choices (opportunity/UNVERIFIED, see nvim_open_win doc).
- Whether to replace the custom confirm/select/input libs by ui2: no. ui2 only restyles builtin prompts; vim.ui.select/input are still plain vim.fn-based defaults. The libs remain the value-add, and 0.13 widens their reach to oldfiles/recover/tselect/z=.
- Experimental status: keep the existing graceful-degrade design (`M.available()`, pcall route) and extend it to the enable call.
