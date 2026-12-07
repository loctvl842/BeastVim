# Editor features, events, session/remote and performance in 0.13

## TL;DR
- Breaking: `BufModifiedSet` is REMOVED; BeastVim registers it in 3 libs (tabline, breadcrumb, starter). Creating an autocmd for an unknown event errors, so this can break lib setup on 0.13. Replace with `OptionSet` pattern `modified` (feature-detected for 0.12).
- Behavior shifts to verify: editing a directory now yields a `filetype=directory` buffer (`nvim .` path in `lua/beast/init.lua`), `:restart` now saves/restores a session on its own (overlaps `libs/session`), `current_line` diagnostics now fire on `CursorHold` (updatetime=500 in config).
- Mostly free wins: `:sort`/`:global` 10-20x, `vim.split` + `nvim_buf_set_lines` string form, autoread watchers, treesitter large-file speedups.
- Priority: P0 (BufModifiedSet), P1 (dir buffer, :restart vs session, tabline TabMoved), P2 (rest). Effort: S for P0, M for dir/restart work.

## Upstream status
All items below are in nightly `news.txt` (master 3811b8440), i.e. merged. Items I could cite by PR number (gh search worked, raw doc fetch did not):
- `:restart` no-bang restores session and window layout: neovim/neovim#40321 (merged 2026-07-01, labelled breaking-change).
- autoread watchers: #42428 (merged, "update watchers when buffers are renamed"); #40592 (closed, DO NOT MERGE, "share file watchers by directory" - superseded). So watcher behavior was still being fixed in Oct 2026 - re-check just before release.
- CmdAtom is tied to the multicursor work (#41996, #42325, #42934 merged). It is a new, still-moving event; treat as unstable.
- `dir` buffer / DirReadPost / new zip: no PR located by search. UNVERIFIED details beyond `news.txt` lines 391, 570, 654 (`:help dir`, `dir-render`, `zip`). Read the nightly `:help dir` before implementing anything against it.
- Milestone due 2026-12-01; anything marked experimental in help (multicursor, CmdAtom) may still change.

## What it is
Directory buffer (`:help dir`, `dir-render`):
- `:e some/dir` shows the listing in a `filetype=directory` buffer (previously netrw, which BeastVim disables). `DirReadPost` fires after each listing render so autocmds can sort/filter. New `zip` plugin is a read-only archive browser on the same mechanism; legacy via `:packadd old-zip`.

`:restart` / session:
```vim
:restart      " now saves the session (layout, buffers) and restores it in the new Nvim
:restart!     " old behavior, no session save/restore
ZR            " = :restart  (count changes behavior)
```
`v:startreason` tells normal start vs `:restart`. `SessionWritePre` fires just before `:mksession` (no longer fired for `:mkview`/`:mkvimrc`/`:mkexrc`; `SessionLoadPost` no longer in views).

Remote:
```vim
:connect ssh://host     " ssh:// URIs; bare :connect shows a menu of servers/ssh hosts
:detach %               " detach all UIs but this one
:detach!                " mark UI detachable: nvim keeps running if the UI drops
```
`:connect!` removed. API: `nvim_chan_set(chan, {detach=false, trust=false, addr=...})`; `sockconnect()` supports `trust=false`. TUI/`--remote-ui`/`--remote` reject server-to-client API calls by default.

Events: `CmdAtom` (after each atomic user action), `TextPutPre/Post`, `TabMoved`, `ChanClose`, `MarkSet` also from `:delmarks` (line==col==0), `BufModifiedSet` removed -> `OptionSet` pattern `modified`, hit-enter prompt now processes events (timers, `vim.schedule`, RPC) and `nvim_get_mode().blocking=false`. `vim.hl.hl_op()` replaces `vim.hl.on_yank()`.

Other: `:bcd` buffer-local dir (`getcwd(winid, tabnr, bufnr)`, `haslocaldir` take bufnr; `:lcd! :tcd! :bcd!` unset); `'autoread'` uses fs watchers; undo restores cursor to original position; `:log`, `:uptime`, `:marks` lists extmarks per namespace; `vim.diagnostic.status()` uses `signs` severity names; `virtual_lines.overflow`; `complete()` CTRL-N/P subject to insert mappings; `langmap` multibyte fix.

## Impact on BeastVim
Verified by grep of `lua/`, `init.lua`.

| File / lib | Current code | What changes | Kind |
|---|---|---|---|
| `lua/beast/libs/tabline/init.lua:95` | `BufModifiedSet` in the layout-invalidate event list | event gone; `nvim_create_autocmd` with unknown event likely errors (E216). Tabline would fail to set up | BREAKING |
| `lua/beast/libs/breadcrumb/init.lua:147` | `{ "BufModifiedSet", "BufWritePost", "BufFilePost", "BufDelete" }` | same | BREAKING |
| `lua/beast/libs/starter/init.lua:417` | `BufModifiedSet` to dispose intro overlay (mirrors `may_show_intro`) | same; use `OptionSet` `modified` | BREAKING |
| `init.lua:5-12` | `loaded_netrw`, `loaded_netrwPlugin`, `loaded_zipPlugin`, `loaded_tarPlugin`, `loaded_gzip` set | netrw is no longer the dir handler; whether `dir` honors a guard is UNVERIFIED. `loaded_zipPlugin` may or may not gate the new `zip`. Check `$VIMRUNTIME/plugin/*` on 0.13 for the guard names | verify |
| `lua/beast/init.lua:298-335` | `startup_dir()` -> if `argv(0)` is a directory, defer-open explorer on VimEnter | `nvim .` now also creates a `filetype=directory` buffer in the main window. Explorer opens beside it; main window shows a listing instead of an empty/no buffer. Decide: wipe the dir buffer, keep it, or let `dir` handle `:e dir` and have explorer attach to it | opportunity + UX risk |
| `lua/beast/libs/explorer/*` | own synthetic tree buffer (`state.view`), `isdirectory` checks, `fs_event` watchers in `watch.lua` | `:e <dir>` from anywhere (e.g. a `gf` on a dir, `:edit %:h`, finder/other libs) now opens a real dir buffer, not netrw-less blank. Consider an explorer hook: `FileType directory` or `DirReadPost` to redirect into explorer, or leave `dir` for ad hoc use. Read `dir-render` for a safe sort/filter hook (e.g. mirror explorer's dirs-first/hidden toggles from `beast.visibility`) | opportunity |
| `lua/beast/libs/tabline/buffers.lua:162` | lists bufs with `buftype==""` and not sidebar | directory buffers likely have `buftype==""` or similar (UNVERIFIED) -> may show as a tab named after the dir. Add `filetype=="directory"` filter or sidebar entry | verify |
| `lua/beast/libs/session/init.lua` | `VimLeavePre -> mksession! <per-project file>` plus explorer/visibility sidecars; `M.load()` sources it on `<leader>s` | `:restart` now does its own session save/restore. Collisions: (a) restart restores layout including whatever `mksession` captures, but explorer buffer is synthetic and is not in BeastVim's session sidecar flow unless restart path triggers `VimLeavePre` (UNVERIFIED whether it does), (b) `v:startreason` lets session/starter lib skip the starter screen and sidecar logic on a restart child. Starter screen currently shows on VimEnter; after `:restart` it should not | needs design |
| `lua/beast/libs/session/init.lua:118` | calls `mksession!` directly | `SessionWritePre` now fires; could be used to close explorer window (`capture_explorer_state`) from the event rather than from `save()` so `:restart` and `:mksession` get the same treatment | opportunity |
| `lua/beast/libs/starter/init.lua:404` | VimEnter autocmd shows start screen | gate on `vim.v.startreason ~= "restart"` (exact value UNVERIFIED, check `:help v:startreason`) | opportunity |
| `lua/beast/libs/tabline/config.lua:36` | `show_pid` option mentions "match a `:restart` child" | still valid; PID changes on restart child, resolved once per process | none |
| `lua/beast/libs/tabline/init.lua` `TabEnter` list, `context.lua:186` | tabpage list rebuilt on `TabEnter`, `BufWinEnter`, etc.; no `TabMoved`, `TabNew`, `TabClosed` | `:tabmove` / `tabmove` mappings do not fire any listed event; cached tabline can go stale until the next unrelated event. Add `TabMoved` (guard with `pcall` or feature-detect, unknown events error on 0.12) | opportunity (fix latent stale tabline) |
| `lua/beast/libs/git/init.lua:598`, `explorer/autocmds.lua:322`, `tabline/init.lua:125`, `git/remote.lua:92`, `git/current_line_blame.lua:317` | `FocusGained` refetch of base/head/status, stale-buffer cleanup | nvim `'autoread'` now watches files in real time, so buffer content refreshes without focus change. Git lib's `FocusGained` path is still needed for index/HEAD changes (not buffer content). Consider listening to `FileChangedShellPost`/reload event to re-diff after an external reload. Currently no `FileChangedShell*` or `checktime` anywhere in `lua/` (grep) | opportunity |
| `lua/beast/libs/review/session.lua:238` | sets `vim.bo[buf].modified=false` and relies on autoread to pick up new mtime | watchers make this smoother; also `OptionSet modified` fires for that programmatic change (see below) | verify |
| `lua/beast/libs/explorer/watch.lua`, `git_branch.lua:80` | own `uv.new_fs_event` watchers | independent of nvim's; no conflict. Possible duplicate fs work with autoread watchers; measure | none / bench |
| `lua/beast/libs/tabline/context.lua:170` | `vim.diagnostic.config()` read per redraw, own diag walk (`vim.diagnostic.get()`) | `vim.diagnostic.status()` exists; BeastVim statusline `components/diagnostics.lua` builds its own counts with `Icon.diagnostics`. `status()` could replace the string building but custom highlight groups per severity keep the custom code. Low value | optional |
| `lua/beast/libs/lsp/config.lua:3-24` | `virtual_text` (no `current_line`), `signs.text` already per-severity | `Status.format` table form removed: not used. `current_line` not set so the `CursorHold` change does not apply. `signs.text` defined, so `diagnostic.status()` would pick up icons automatically | none |
| `lua/beast/option.lua:93` | `updatetime = 500` | matters only if `current_line=true` is adopted (fires on CursorHold, so 500 ms latency). Fine | note |
| `lua/beast/libs/lsp/attach.lua:103` | own CursorHold/CursorHoldI autocmds | unaffected | none |
| `libs/bigfile` (`init.lua`, `window.lua`) | per-buffer memo, FileType/BufReadPost/BufWinEnter/BufUnload | 0.13 perf items (long-line read 530 -> 90 ms, treesitter injection reuse 50-100%, fewer messages) shift the thresholds. Re-benchmark `config.size` and `line_length`; the thresholds may now be too conservative. No API change | bench |
| `libs/git/*`, `libs/finder/*`, `review/hunks.lua`, `notify`, `messages/router.lua` | `vim.split(text, "\n", {plain=true})` then `nvim_buf_set_lines` (e.g. `git/preview.lua:107,150`, `git/actions.lua:84`, `git/blame.lua:191`, `finder/ui/diff.lua:39`) | `nvim_buf_set_lines/set_text/put` accept a string: up to 2x speedup where the split lines only feed a buffer write. Only valid where the split result is not also used (many of these keep the table) | opportunity |
| `libs/scroll`, `libs/searchcount`, `libs/key/hint` | `vim.on_key` | callbacks are not invoked for keys consumed by `getchar()` now. `key/hint` and `searchcount` should be checked for hint dismissal when a `getchar()` plugin (e.g. `input`, `confirm`) consumes keys | verify |
| keymaps (grep for `Q`, `ZR`, `gQ`, `zq`, `q=`) | no custom mappings found | new defaults claim `Q`, `gQ`, `zq`, `q=`, `ZR`, `CTRL-L`. `Q` was "replay last register"; no BeastVim mapping depends on it (grep). Check user key libs/cheatsheet in `libs/key` for conflicts | verify |
| `libs/select/ui.lua:220,229`, `libs/input/ui.lua:61` | insert-mode `<C-n>`/`<C-p>` maps | CTRL-N/P during `complete()` completion now go through insert maps; these are private prompt buffers, probably not using `complete()`. Check `input` which uses `<C-x><C-u>` when pum is closed | verify |
| `libs/packer/init.lua:126`, getcwd users (15 sites: finder format/match_hl, review, statusline `git_branch.lua:104`, explorer health) | `vim.fn.getcwd()` / `getcwd(winid)`; `lcd` used in packer | `:bcd` adds a buffer scope; `getcwd()` with no args remains window/tab/global. Only relevant if a user starts using `:bcd`. Session `project_dir()` uses `Util.root()` then `getcwd()`, fine | none |
| `libs/messages/health.lua:12`, `libs/messages/*` | ui2 on, `cmdheight=0`; `msg_show.completion` | `msg_show.completion` became `msg_show.progress` events. Check `messages/router.lua` for kind/event matching; slow `:write`/`:edit` now emits `msg_show.progress` too | verify |
| session/sockets: grep `sockconnect`, `serverlist`, `servername` | none in BeastVim except LSP names | `:connect`/`:detach`/`nvim_chan_set` have no consumer. `libs/review/server` is its own websocket/lockfile server (`review/init.lua:132`), unrelated to nvim RPC trust | none |
| `vim.hl.on_yank` | not used (grep `on_yank`, `TextYankPost` empty) | nothing to migrate | none |
| `MarkSet`, `ChanClose`, `CmdAtom`, `TextPut*`, `langmap`, `:sort`, `:global` | no usage | nothing breaks; `MarkSet` consumers (e.g. mark signs) do not exist | none |

## Migration / adoption plan
1. P0 - replace `BufModifiedSet` (3 files). Use feature detection so 0.12 keeps working:
```lua
-- one shared helper, e.g. lua/beast/util: returns the right event spec
local has13 = vim.fn.has("nvim-0.13") == 1
vim.api.nvim_create_autocmd(has13 and "OptionSet" or "BufModifiedSet", {
  pattern = has13 and "modified" or nil,
  callback = function(args) ... end,   -- args.buf is the buffer; OptionSet also sets v:option_new
})
```
   Follow "refactor first, no duplication": add one helper (events table builder) and call it from tabline, breadcrumb, starter instead of three copies. Mixed lists (tabline passes one big event list) need the OptionSet autocmd split out. Verify: on 0.13, edit a buffer -> tabline modified dot and breadcrumb update; starter intro disposes on first edit; `make test` and `bench-tabline.lua`, `bench-breadcrumb.lua` pass. Also check `OptionSet modified` fires for `vim.bo[buf].modified = false` (review lib) - see risk 2.
2. P1 - directory buffer: on 0.13 run `NVIM_APPNAME=BeastVim nvim .` and `:e lua/`. Record what the main window shows next to the explorer, whether tabline lists it, whether `explorer.open` still focuses correctly (`explorer/init.lua:55-90` reads the current buffer name before opening). Then decide: (a) delete the dir buffer after explorer opens (`startup_dir` path), or (b) keep `dir` for `:e dir` and add a `FileType directory` handler that opens explorer. Verify with the wezterm UX bench (`bench-ux.sh`) and a manual screenshot.
3. P1 - zip/netrw guards: read `$VIMRUNTIME/plugin/` on 0.13 for the guard variable of the new `zip` and `dir`. If `loaded_zipPlugin=1` also disables new `zip`, either remove it (zip listing is harmless) or keep it. Re-run `bench-startup.sh` to confirm the rtp plugin guards still shave what `docs/development/benchmarking.md` claims.
4. P1 - `:restart` vs `libs/session`: test `:restart`, `:restart!`, `ZR` on 0.13 in a project with explorer open + visibility toggles. Check whether `VimLeavePre` runs in the old process (then BeastVim's `save()` still runs and writes sidecars), whether the restored session reopens the explorer (probably not), and whether the starter screen shows. Plan: use `vim.v.startreason` to (1) skip the starter screen, (2) call `session.load()`-style sidecar restore (explorer, visibility) in the child, and rely on native restore for layout, instead of doing both. Possibly register `SessionWritePre` to snapshot/close explorer so the native `:restart` capture is also clean (currently only `save()` calls `capture_explorer_state`, which exists to avoid `mksession` hitting the synthetic explorer buffer and E444). Guard all new events/vars with `has("nvim-0.13")`.
5. P1 - add `TabMoved` to the tabline layout event list (feature-detected; unknown events error on 0.12). Verify: `:tabmove` re-renders tab order instantly.
6. P2 - git lib: with watcher-driven autoread, consider re-diffing on the buffer-reload event (`FileChangedShellPost`) so gutter signs refresh when an external tool edits the file while focused. Verify with a `bench-git*.lua` run and a wezterm scenario that edits the file from another pane.
7. P2 - `nvim_buf_set_lines(..., string)` in hot buffer-fill paths (git preview/blame, finder diff). Only where the table is not used afterward. Gate: 0.12 does not accept a string, so use a helper that branches on `has("nvim-0.13")` or wait until 0.12 is dropped. Verify with `bench-git.lua`.
8. P2 - optional: `vim.diagnostic.status()` in statusline; `virtual_lines` / `current_line` styling; `ZR`/`:restart` mappings in `libs/key` cheatsheet; list `:log`, `:uptime` there.
9. Regression bench run on 0.13 (compare with a 0.12.6 baseline stored under `~/.cache/beast-bench/`):
   - always: `make test`; every `scripts/bench-*.lua` headless (loop in DEVELOPMENT.md); `lua-language-server --check` (0.13 runtime types).
   - startup: `./scripts/bench-startup.sh` (hyperfine wall-clock authoritative), plus cold if a `dir`/rtp guard changed.
   - event-touching libs: `bench-tabline.lua`, `bench-breadcrumb.lua`, `bench-statusline.lua`, `bench-statuscolumn.lua`, `bench-context.lua` (BufModifiedSet replacement, diagnostics walk).
   - git/explorer: `bench-git.lua`, `bench-git-blame.lua`, `bench-explorer.lua`, `scripts/bench-git-wezterm.sh` (FocusGained/autoread interplay).
   - bigfile/highlight: `bench-highlight-reload.lua`, `bench-indent-scope.lua`, plus the `bench-ux.sh edit` scenario on the big fixture (commit 903ca85) to re-tune bigfile thresholds against the faster long-line read and treesitter.
   - finder/grep: `bench-finder-matcher.lua`, `bench-grep.lua`, `bench-grep-ab.lua` (RPC/string-allocation changes, `:global`/`:sort` do not apply).
   - end-to-end: `LOAD_USER_CONFIG=1 NVIM_APPNAME=BeastVim FIXTURE_LANG=lua FIXTURE_GIT=1 ./scripts/bench-ux.sh all`, with attention to the key-to-paint numbers after hit-enter/event changes and the leak diagnostic (`bench-ux/diag-bufswitch*.sh`).

## Risks and open questions
1. Unknown event behavior: `nvim_create_autocmd` with the removed `BufModifiedSet` - confirm it errors (E216) rather than silently ignoring on nightly; if it errors, tabline/breadcrumb setup dies at startup on 0.13. Test early (single-line headless check).
2. `OptionSet modified` semantics differ: it fires on `vim.bo.modified` writes and `:set nomodified`, with pattern matching the option name; it is buffer-scoped (`args.buf`). Confirm it fires for typed edits (first change), undo-to-clean, and `:w`, because BufModifiedSet covered exactly those. Starter's `may_show_intro` mirroring depends on this.
3. `OptionSet` is no longer triggered by startup `'background'` detection (changed features) - any BeastVim `OptionSet background` listener (grep not done for this exact case; treesitter has an `OptionSet runtimepath` handler) may behave differently at startup.
4. Directory buffer UX is the biggest unknown: `dir` file-type behaviors (mappings, sorting, rendering via `dir-render`) are UNVERIFIED here. Could interact with explorer, tabline, session (`mksession` on a dir buffer), statuscolumn, indent, git attach (git lib attaches on file buffers; directory buffer path should be skipped by bigfile/git/treesitter).
5. `:restart` session restore may restore buffers like the synthetic explorer or starter buffers incorrectly, or double-restore alongside BeastVim's `<leader>s` loader. Needs a real E2E run; `sessionoptions` in `option.lua:131` also governs what native restore saves (UNVERIFIED that `:restart` honors it).
6. New default mappings: `Q`, `gQ`, `zq`, `q=`, `ZR`, `CTRL-L` (clears cursors). If `libs/key` hint/which-key lists prefixes (`z`, `g`, `q`), new entries appear in hints; check the cheatsheet and hint trees. `q=` interacts with macro start (`q` prefix delay).
7. `vim.on_key` no longer sees keys consumed by `getchar()`: scroll/searchcount/key-hint state machines could miss a "key consumed" signal (e.g. hint stays up after an `input`/confirm prompt consumes the key).
8. Hit-enter now processes events: any Toast/notify timer or `vim.schedule` UI work can run while a prompt is open (blocking=false), and redraw is deferred. Messages lib uses ui2 with cmdheight=0 so hit-enter is rare, but `:!cmd` output or `:ls` can still land there.
9. autoread watchers vs BeastVim's own watchers (explorer, git_branch): possible double event load; the watcher implementation was still being fixed in Oct 2026 (#42428). Re-run `:checkhealth` (Performance section shows filewatcher info) and the explorer watch health check.
10. Version gating: `has("nvim-0.13")` is only true on a release/nightly that has the feature; before release, nightly reports 0.13.0-dev (`has("nvim-0.13")` is probably true on nightly; UNVERIFIED). Prefer feature probes (e.g. `pcall(vim.api.nvim_create_autocmd, "TabMoved", ...)` in a throwaway group, or checking `vim.fn.exists("##TabMoved") == 1`) over version checks. `exists("##Event")` is the cleanest and works for all new events.
11. Remote/ssh: no BeastVim code uses it, but `Default 'statusline' shows the hostname in an SSH session (hl-StatusLineRemote)`; BeastVim's own statusline lib replaces that, so it may want a remote-host indicator (optional P2 idea) and `nvim_chan_set trust=false` is relevant if the review lib ever talks RPC to untrusted peers (it does not today).
12. Unverified: whether `v:startreason` uses the string "restart" and whether `:restart` triggers `VimLeavePre` in the old instance; read `:help v:startreason` and `:help :restart` on nightly.
