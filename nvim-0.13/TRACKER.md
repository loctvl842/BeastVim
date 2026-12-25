# Neovim 0.13 upgrade tracker

One row per lib under `lua/beast/libs/`. Driven by the temporary `/nvim-013-upgrade <lib>` skill, which reads and updates this file. Research and background: [`README.md`](README.md).

**Status values**

| Status | Meaning |
|---|---|
| `todo` | Not reviewed yet |
| `in progress` | Reviewed. At least one agreed scope is not merged yet |
| `done` | Reviewed, and every agreed scope is merged (or nothing was worth changing) |
| `n/a` | Nothing in 0.13 touches this lib. Say why in Notes |

**Updating it.** Each scope's PR updates its own row in the same PR, so a merged PR always leaves the tracker correct. A lib with nothing to change gets a small `docs(nvim-0.13)` PR that marks it `done`. In **Scopes**, list each agreed scope as `name (#PR)`, and mark the merged ones `merged`. Put deferred and dropped proposals in **Notes** with the reason.

**Finished** when every row is `done` or `n/a`. Then remove the `nvim-013-upgrade` skill from the harness repo (`claude/skills/nvim-013-upgrade/`, then `./sync.sh`) and decide whether to keep or delete this file.

| Lib | Status | Scopes | Notes |
|---|---|---|---|
| autopairs | todo | |  |
| bigfile | todo | |  |
| breadcrumb | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| confirm | todo | |  |
| explorer | done | explorer-013-cleanup (#15) merged, explorer-log-and-fs (#16) merged, explorer-window-pin (#17) merged, explorer-live-git (#18) merged, explorer-async-fs-ops (#19) merged, explorer-bcd-project-dir (#20) merged, explorer-worktree-live-git (#22) merged | Deferred or dropped: `nvim_buf_set_lines` string form (about 1.5 us of a 358 us write, the explorer has no `vim.split` to remove); `vim.fs.rm` (async delete in explorer-async-fs-ops replaces those calls); `DirReadPost` (builtin `dir` plugin is disabled) and `vim.pos` (no use); cursor hiding, quit on last window and sticky headers (no 0.13 replacement); review of plain `getcwd()` callers in finder, review, git and statusline (follow-up of explorer-bcd-project-dir); `.git` watcher in the git lib (follow-up of explorer-live-git). |
| finder | done | finder-nvim-013 (#24) merged, finder-async-requests (#26) | Deferred or dropped: P6 (file preview from one string through `nvim_buf_set_lines`) prototyped and dropped, +9 lines and a byte cap that changes what a long-lined file shows (the characterization tests stay); `vim.npcall` skipped at the per-line `rg` JSON decode in `live_grep/init.lua` (about 5% slower per line) and at the two optional requires and the FFI flags; `vim.fs.slug` only for the index cache name; `vim.pos`/`vim.range`, `vim.net.request`, `vim.ui.img` (image lib), `DirReadPost`, the LSP `reuse_win`/`switchbuf` changes (no matching code); `Iter:count` (8x slower in `source.count`, lead for toast and notify); `vim.ui.input` scope (input lib); `vim.fn.systemlist` in `engine/builder.lua` (runs in the index child). Duplicate search on open measured: none. The one flaky test of the baseline did not reproduce in 27 runs (clock jump). |
| git | done | git-nvim-013 (#23) merged, git-live-signs (#25) | Deferred or dropped: `nvim_buf_set_lines` string form (the other sites need a slice of the base text, blame_view saves nothing hot); `SystemObj:close()` for stale blame (each run about 8 ms, debounced); interrupted `:wait()` in remote.lua (cached local call); `winpinned` for the blame pane (it closes with its source); `autoread` needs nothing here (BufReadPost and on_reload already re-diff), but index-only changes still need the watcher; `getcwd()` follow-up closed for git (no callers); `repo.get_username` runs `git config user.name` without `-C` (not 0.13). Leads for other rows: `review` relies on `autoread` (`review/session.lua:240-244`), `view/diff.lua:16-18` has the same `vim.diff` fallback. The three-line blame result stays on `vim.notify` because Toast joins lines. PR #22 (explorer worktree live git) delivered the shared git-dir resolver and watcher (`Util.gitdir`), so the planned three-lib watcher scope shrank to `git-live-signs`: the git lib subscribes to it. `autoread` on hidden `.git/index` and `.git/HEAD` buffers was rejected (probe on 0.13.0: it works, but loads the binary index as text on every git write and adds loaded buffers other code walks). |
| image | todo | |  |
| indent | todo | |  |
| input | todo | |  |
| key | todo | |  |
| lsp | todo | |  |
| mason | todo | |  |
| messages | done | messages-nvim-013 (#27) | Already applied before the review (nvim-0.13/README apply-now): ui2 option shape. Deferred: P3 (route the `progress` kind to Toast: needs a renderer shared with toast and a screen test of the payload, revisit after the toast review). Dropped: `pager:<CR>` (never configured, `g<` works); idempotent `timeout` append (`vim.opt` append already skips a present value, recorded); replacing the FileType `msg` winhighlight append (valid on 0.13); `MoreMsg` for the `[+x]` spill (ui2 only, the Toast spill is plain text); `Iter` use in the router, `v:echospace` and hit-enter deprecations (no use); the cmdline overlay change (ui2 internal). Leads for other rows: `treesitter/health.lua` and `lsp/health.lua` still check `nvim-0.12`; `msg_show` handlers now get `id` and `trigger` (the wrapper forwards them). |
| notify | todo | |  |
| packer | todo | |  |
| review | todo | |  |
| scroll | todo | |  |
| searchcount | done | searchcount-nvim-013 (#29) | Dropped: `vim.on_key` no longer fires for keys consumed by `getchar()` (the Esc handler matters in normal mode, where it does not apply); `searchcount()` itself (no 0.13 change); `on_range` instead of `on_win` (same result, more code, kept as fallback); `vim.pos`/`vim.range`, `Iter`, `vim.fs` (no match); a bench (none exists, no cost added). Leads for other rows: `nvim_set_decoration_provider` `on_line` (deprecated since 0.12) is still used in `finder/match_hl.lua:187` and `log/highlight.lua:64` (log is core); the CODEMAP searchcount section was stale (`is_wrap()` does not exist). |
| select | todo | |  |
| session | in progress | | Review done. Scope `:restart` coexistence in flight: `docs/pm-specs/session-nvim-013.md`, `docs/dev-specs/session-nvim-013.md`, branch `fix/session-restart`. |
| starter | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| statuscolumn | todo | |  |
| statusline | todo | |  |
| tabline | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| toast | todo | |  |
| treesitter | done | treesitter-nvim-013 (#32) | Deferred or dropped: remember query files upstream does not have (P6: the requests are async and off the main thread, so no visible gain, and it needs disk state plus an expiry rule); the `c` and `lua` parser pins (dead the same way as `diff`, but already on 0.12, not a 0.13 change); the `runtimepath` touch that busts the query cache (0.13 has no public invalidate, the only reset is the `OptionSet runtimepath` handler); `vim.treesitter.indentexpr` (still nil on 0.13.0, `indent.lua` stays); `language.add` in `has_parser` (same behavior); `@noconceal` and conceal-aware wrap (the float has `wrap=false`, `conceallevel=0`); `register_cbs` unregister and the injection highlight speed-up (not used, not measurable here). Measured: the sticky header read through `get_captures` costs about 5 percent more than the private path (RenderFull 110 to 116 us) once the call asks for the exact header range instead of whole rows. Leads for other rows: `key` (check that the hint vocabulary lists the new default Visual maps `an`, `in`, `]n`, `[n`, `]N`, `[N`, UNVERIFIED), `lsp/health.lua` still checks `nvim-0.12`. |
| view | todo | |  |
| window | todo | |  |
