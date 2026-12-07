# Lua stdlib and API additions in 0.13

## TL;DR
- 0.13 adds a large batch of stdlib/API helpers (vim.uri module, vim.fs.{mkdir,slug,abspath}, vim.log, vim.pos/range, vim.net.request, SystemObj changes, nvim_win_resize, string -> nvim_buf_set_lines, vim.hl.hl_op).
- Breaking impact on BeastVim is tiny: one deprecated call (`vim.uri_to_fname`, root.lua:80) and one `vim.fs.find` symlink semantics check. BeastVim uses no vim.pos/vim.range, no on_yank, no vim.net.
- Opportunity: ~17 `vim.fn.mkdir(...,"p")` sites -> `vim.fs.mkdir`, 3 hand-rolled slugifiers -> `vim.fs.slug`, 6 `nvim_win_set_width/height` calls (deprecated) -> `nvim_win_resize`, `vim.split(...,"\n")` before set_lines.
- Recommended: fix the deprecation with a `has('nvim-0.13')` shim now-ish, do the rest as an opportunistic cleanup after 0.13 is the floor.
- Priority P1 (one deprecation) / rest P2. Effort S overall.

## Upstream status
All items below are listed in nightly `news.txt` (master 3811b8440) under "LUA", "API", "DIAGNOSTICS" etc. Milestone 0.13 is due 2026-12-01, so they are effectively merged and frozen; breaking tweaks are listed under "Breaking changes" (news.txt:36-50, 181). `vim.pos`/`vim.range` are the newest and least stable modules (their breaking tweaks landed during the 0.13 cycle). Per-PR numbers were not looked up: UNVERIFIED, use `gh search prs --repo neovim/neovim "<term>" --merged` before citing. Deprecations are in `_source/deprecated.txt`: `vim.uri_*` (lines 40-45, renamed), `vim.hl.on_yank` (line 32), `nvim_win_set_width/height` (news.txt:230).

## What it is
Breaking / deprecated (news.txt):
- `vim.uri_to_fname/from_fname/to_bufnr/from_bufnr/encode/decode` renamed to `vim.uri.to_fname/from_fname/to_buf/from_buf/encode/decode`. `vim.uri.to_fname()` now returns "/" separators, drops the query, maps host to UNC.
- `vim.pos`/`vim.range` always require `buf`; `range.cursor()/to_cursor()` removed (use `mark()/to_mark()`); `pos.to_cursor()` returns a tuple `(row, col)`.
- `vim.log.new()` param `current_level` renamed.
- `vim.fs.find()` `type` now matches symlinks as `"link"` unless `follow=true`; upward searches with string/table names previously always followed symlinks.
- `vim.fs.normalize()` `opts.expand_env=false` renamed `opts.plain=true` (also stops `~` expansion); old key still accepted.
- `vim.opt.X:get()` shape change for "key:value" options (diffopt, mousescroll).
- `vim.o`, `vim.opt`, `nvim_set_option_value()` now expand `~` and env vars.
- `nvim_create_autocmd/exec_autocmds/clear_autocmds`: empty non-nil `pattern` no longer treated as nil.
- `vim.hl.on_yank()` -> `vim.hl.hl_op()`. `nvim_win_set_width/height` deprecated -> `nvim_win_resize()`.

New (opportunities):
```lua
vim.fs.mkdir(path, { parents = true })        -- replaces vim.fn.mkdir(path, "p")
vim.fs.slug("some/identity:string", 64)       -- filesystem-safe file name, optional length bound
vim.fs.abspath(p, { cwd=..., plain=true })    -- URLs returned as-is
vim.fs.find(...) -> matches, errors            -- 2nd return value
vim.uri.parse/new/join/normalize/encode_query/decode_query
vim.log                                        -- logging interface (levels, vim.log.new())
vim.net.request(url|vim.Uri, { method=, headers= }, on_response)  -- response has status, headers; awaitable
vim.system(...):wait(timeout, cond)            -- cond predicate; :close() stops process; SIGTERM then SIGKILL after 2s
vim.rpcrequest(..., { timeout = ms })
vim.isnil(x) / vim.nonnil(a, b, ...) / vim.npcall(fn, ...)
vim.list.unique(list, "key") / vim.list.bisect(list, v, { key = "k" })   -- string key shorthand
Iter:count(); vim.keycode(s) -> keys, info
vim.keymap.set/del(modes, {"a","b"}, rhs)      -- lhs may be a list; del({ lhs = true }) ignores rhs
vim.hl.hl_op(...)                               -- TextYankPost / TextPutPost highlight (faster for big regions)
nvim_win_resize(win, ...)                       -- anchor edge
nvim_buf_set_lines/set_text/put(buf, s, e, false, "a\nb")  -- String accepted (2x faster than vim.split)
nvim_buf_call/win_call preserve multiple returns
nvim_create_autocmd api-fast + `win` in event-args
nvim_get_mark('A')                              -- opts and trailing params optional (api-contract)
writefile(str, path, "b")                       -- Lua string as Blob
vim.diagnostic.status() uses config.signs severity names; virtual_lines.overflow; Status.format table form removed
```
Others (no BeastVim use found): `vim.inspect_pos` byte ranges, `vim.filetype.inspect()`, `vim.VersionRange.__eq`, `:marks` extmarks, `nvim_chan_set`.

## Impact on BeastVim
Verified by grep over `lua/` (excluding nvim-0.13/). Zero hits: `vim.pos`, `vim.range`, `on_yank`, `TextYankPost`, `vim.net`, `vim.list.*`, `rpcrequest`, `vim.log.new`, `vim.inspect_pos`. Note: `vim.log.levels` is used ~85 times; that table is unchanged.

| File:line | Current code | Change | Kind |
|---|---|---|---|
| lua/beast/util/root.lua:80 | `vim.uri_to_fname(ws.uri)` | -> `vim.uri.to_fname` (only deprecated-name call in repo). Shim: `(vim.uri and vim.uri.to_fname) or vim.uri_to_fname`. Behavior note: now drops query, "/" on Windows (irrelevant on macOS/Linux) | Deprecation, P1 |
| lua/beast/util/lsp.lua:66 | `vim.fs.find(new_names, {upward=true, type="file"})` | Symlink semantics change: a symlinked `package.json`/lockfile no longer matches `type="file"` unless `follow=true`. Verify, add `follow=true` if symlinked configs matter | Breaking (possible), P1 |
| lua/beast/util/root.lua:105,360; lsp.lua:117 | `vim.fs.find(fn/".git"/"node_modules", {upward=true})` (no `type`) | Not affected by `type` change; nothing to do. (`.git` can be a file or dir; no `type` set, OK) | none |
| lua/beast/libs/explorer/actions/{open.lua:36,split_open.lua:38}, autocmds.lua:278, libs/git/blame_view.lua:137, libs/window/win.lua:24,28 | `nvim_win_set_width/height` | Deprecated -> `nvim_win_resize`. Best: change only `window/win.lua` `set_width/set_height` wrappers (win.lua:23-29) and route the 4 direct callers through them (refactor-first, no duplication). Need exact signature from `api.txt` (anchor arg) - UNVERIFIED | Deprecation, P2 |
| lua/beast/profile.lua:320; libs/session/init.lua:134; libs/packer/failures.lua:32; libs/treesitter/install.lua:93,155,199,265,294; libs/explorer/actions/create.lua:28; libs/review/session.lua:191; libs/finder/source/live_grep/engine/index.lua:59 | `vim.fn.mkdir(x, "p")` (some preceded by `fnamemodify(...,":h")`) | `vim.fs.mkdir(x, { parents = true })`. Extract nothing; direct swap. Return/err handling differs (returns ok, err?) - UNVERIFIED, read `fs.txt` first | Opportunity, P2 |
| lua/beast/libs/review/server/{lockfile.lua:60, identity.lua:55} | `pcall(vim.fn.mkdir, dir, "p", tonumber("700", 8))` (0700 perms) | `vim.fs.mkdir` has `parents`; whether it takes a `mode` is UNVERIFIED. Keep as is unless mode supported | Opportunity (conditional) |
| lua/beast/libs/explorer/health.lua:223,224,298 | `vim.fn.mkdir(tmp, "p")` in health probes | Same swap; low value | P2 |
| lua/beast/libs/finder/source/live_grep/engine/index.lua:57-64 | `fnamemodify(root,":t"):gsub("[^%w%-_.]","_")` + `-%08x` fnv1a hash for cache filename | `vim.fs.slug(root, maxlen)` would give a safe name; but fnv1a suffix still needed for stable uniqueness unless slug embeds hash (UNVERIFIED). Candidate to simplify, keep hash | Opportunity, P2 |
| lua/beast/libs/tabline/icons.lua:45; libs/statusline/hlgroup.lua:62 | `gsub("[^%w_]","_")` for hl group names | NOT a filesystem name; `vim.fs.slug` may produce "-" or "." chars invalid in hl groups. Do not migrate | no-op |
| lua/beast/libs/finder/source/gl/api.lua:24 | `path:gsub("/", "%%2F")` | `vim.uri.encode(path, "rfc2396"/component rule)` could replace; check which encode rule maps "/" -> %2F. UNVERIFIED, low value | P2 |
| lua/beast/libs/treesitter/install.lua:74,275 | `curl --silent --fail -L url --output target` via `async_cmd` | `vim.net.request` (async, awaitable, status+headers) removes the curl dependency for query/tarball download. Needs: redirect following (-L) and binary body to file support - UNVERIFIED in docs; keep curl for the tarball unless verified | Opportunity, P2 |
| lua/beast/libs/finder/source/{gh,gl}/api.lua | shells out to `gh`/`glab api` (auth handled by CLI) | Not replaceable by vim.net.request (CLI owns auth/hosts). Keep. Only `SystemObj:close()` semantic change is relevant (below) | none |
| lua/beast/libs/finder/{session.lua:194,281; source/live.lua:37; source/gh/commit_preview.lua:163,174; gh/preview.lua:277,307}, gl/api.lua:144 | `handle.kill()` / `proc.kill()` custom wrappers around `vim.system` | `SystemObj:close()` now stops the process (and closing an async task stops it); could simplify the wrapper later. Also `:wait()` now SIGTERM -> SIGKILL after 2s: improves cleanup of stuck `git`/`rg`, no code change | Behavior improvement |
| libs/packer/ui.lua:1530; git/remote.lua:112; git/health.lua:115; gh/api.lua:72; gl/api.lua:192 | `vim.system(...):wait()` / `:wait(5000)` | CTRL-C during `:wait()` now errors "interrupted" instead of returning code 124. Check callers do not index `.code` of an erroring wait without pcall (ui.lua:1530 is a main-thread `:wait()` in a UI action: wrap in pcall or accept) | Behavior change, P2 |
| libs/key/core.lua:315; autopairs/keymap.lua:165; key/hint/init.lua:95,155,277 | `pcall(vim.keymap.del, mode, lhs[, {buffer}])` | `opts.lhs=true` would delete by lhs regardless of rhs; useful for key/core.lua where rhs may differ. No change needed | Opportunity, P2 |
| libs/key/core.lua:414 | `rhs == vim.NIL or rhs == false` | `vim.isnil(rhs)` is a drop-in (same semantics) | trivial, P2 |
| libs/git/{blame.lua:191, preview.lua:107,150, actions.lua:84, blame_view.lua:193}, messages/router.lua:30, packer/ui.lua:195 | `vim.split(text, "\n", {plain=true})` then (some) `nvim_buf_set_lines` | Only a win where split result goes straight into set_lines/set_text/put and `lines` is not otherwise needed. Must read each site: most need the array (counts, per-line hl) so keep. Candidate: preview.lua:107/150, blame_view.lua:193 | P2, verify each |
| libs/explorer/{diagnostics.lua:29, autocmds.lua:107, init.lua:25,61,115, tree.lua:98}, beast/init.lua:307, util/root.lua:53 | `vim.fn.fnamemodify(p, ":p"):gsub("/$","")` repeated 8x | Duplication already; natural refactor-first target (`Util.path.abs`) using `vim.fs.abspath` + `normalize`. Careful: `abspath` does not add trailing slash for dirs (":p" does), so the gsub may become unnecessary | P2 |
| lua/beast/util/root.lua:237-244 | `fs_realpath` then `vim.fs.normalize` | Fine. Note `normalize` now expands `~`/env in `vim.o` etc.; this site passes absolute paths. No change | none |
| lua/beast/util/lsp.lua:251-290 | `M.path.sanitize = vim.fs.normalize` and 5 `@deprecated` helpers built on `vim.fs.find` | Pre-existing dead-ish code; `vim.fs.find` now returns errors as 2nd value - `[1]` indexing unaffected. Mention only | none |
| libs/session/init.lua:120,123; explorer/health.lua:225,226,330 | `vim.fn.writefile({ json }, path)` | Could pass the string directly (Blob) and avoid wrapping in a table; trivial, optional | P2 |
| libs/treesitter/context/render.lua:270 | `vim.hl and vim.hl.priorities.treesitter or vim.highlight.priorities.treesitter` | 0.12 compat fallback to `vim.highlight`; still valid, `vim.highlight` is the old alias (check deprecated.txt for removal before 0.13 floor drop) | note |
| Logging | No `vim.log`-based logger; libs use Toast (convention: never vim.notify) but ~20 raw `vim.notify` calls remain (packer/state.lua:60,146,155,192; packer/ui.lua:1453-1534; packer/import.lua:8,23,36; triggers/cmd.lua:28; key/core.lua:316; explorer/actions/create.lua:29) | Pre-existing convention violation (CLAUDE memory: notices via Toast). `vim.log` is a file/level logger, NOT a notifier; do not mistake it as replacement. Possible fit: a debug log for review/server and packer failures (packer/failures.lua writes its own file). Needs reading `lua.txt` `vim.log` section - UNVERIFIED | Opportunity, P2 |
| Yank highlight | None in repo | Nothing to migrate. If wanted, `vim.hl.hl_op` in a `TextYankPost` autocmd | none |
| nvim_buf_call/win_call returns | 27 call sites, all single-return or closure | No break; multi-return is additive. `scroll/state.lua:35,100` and `treesitter/context/render.lua:201` pass `vim.fn.winsaveview` directly: unchanged | none |
| nvim_create_autocmd api-fast + `win` | autocmds across libs | Optional: libs that call `nvim_get_current_win()` inside callbacks could read `ev.win` (verify per site) | P2 |

## Migration / adoption plan
1. Fix `root.lua:80` with a feature-detect shim (`vim.uri.to_fname or vim.uri_to_fname`) so 0.12 and 0.13 both work -> verify: `NVIM_APPNAME=BeastVim nvim --headless +"lua print(require('beast.util.root'))" +q` on both versions, and open a file under an LSP workspace and check `Util.root()`.
2. Audit `lsp.lua:66` (`type="file"` upward find) -> verify: create a symlinked `package.json` fixture, confirm root detection on 0.13 nightly; add `follow=true` if it regresses.
3. Run `make test` and `scripts/bench-*.lua` on 0.13 nightly (per DEVELOPMENT.md) to catch `:wait()` / `vim.fs` behavior changes; grep health checks `:checkhealth beast`.
4. After 0.13 is the minimum supported (drop 0.12 compat): replace `nvim_win_set_*` via `window/win.lua` wrappers and route the 4 direct callers through them -> verify: explorer open/resize, blame_view width, bench-ux scenarios.
5. Swap `vim.fn.mkdir(...,"p")` -> `vim.fs.mkdir(..., {parents=true})` in one commit (skip the two 0700 sites until mode support confirmed) -> verify: `make test`, delete cache dirs and cold-start `bench-startup.sh cold`.
6. Consolidate the 8 `fnamemodify(":p"):gsub("/$","")` copies into one util (refactor first) using `vim.fs.abspath`/`normalize` -> verify: explorer specs.
7. Optional: `vim.fs.slug` in live_grep index cache_path (keep fnv1a suffix), `vim.isnil` in key/core.lua:414, `opts.lhs=true` in key/core del.
8. Feature-detect pattern if staging on 0.12: `local has13 = vim.fn.has("nvim-0.13") == 1`; wrap in a single `Util.compat` module, not per-site.

## Risks and open questions
- Exact signatures for `nvim_win_resize`, `vim.fs.mkdir` (mode? return value), `vim.fs.slug` (charset, hash behavior), `vim.net.request` redirect/binary support, and `vim.uri.encode` rules were not read from upstream docs here; fetch `runtime/doc/{api,lua}.txt` before implementing (all UNVERIFIED above).
- `vim.net.request` cannot replace the `gh`/`glab` CLI calls (auth); only the treesitter curl downloads are plausible, and only if redirects + file output work. Probably not worth it.
- `vim.log` is easy to over-read as a notification API; BeastVim policy forbids `vim.notify` and requires Toast, so it applies only as a debug logger.
- Existing ~20 `vim.notify` calls and the deprecated `util/lsp.lua` helpers are pre-existing and out of scope here; flagged only.
- Decision for coordinator: is 0.12 compat required during migration (shims) or switch cold to 0.13-only? That changes steps 1, 4, 5 from "shim" to "direct swap".
