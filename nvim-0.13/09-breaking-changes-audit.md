# Breaking Changes and Deprecations Audit (0.12.6 -> 0.13)

## TL;DR
- Walked every item in news.txt (BREAKING IN HEAD, BREAKING, CHANGED, REMOVED) and deprecated.txt (0.13 plus older sections) against lua/, colors/, init.lua, scripts/, test/, Makefile, .github/, and the 7 local language plugins (`neovim_plugins/*.bvim`).
- No hard blockers found. Nothing uses `-ll`, `ctx*`, `stdpath("log")`, `vim.F.*`, `hl.on_yank`, `rpcnotify/rpcrequest` (vimscript form), `character_offset`, `vim.pos/range`, `Q`/`gQ`/`ZR`, `vim.opt` infix chaining, or `:connect!`.
- Real hits: `BufModifiedSet` (3 sites, REMOVED, silent breakage), `vim.fs.find(type="file", upward)` in `util/lsp.lua:66` and typescript.bvim (symlink semantics), `nvim_win_set_{width,height}` (6 sites, soft-deprecated), `vim.uri_*` (4 sites), `get_captures_at_pos` (1 site), autocmd `buffer` key (about 23 sites), keymap `buffer` key (about 54 sites, not yet deprecated in docs but TODO'd).
- Priority P0 (BufModifiedSet is the only silent functional break), effort S.
- Key finding: none of the 0.13 deprecations warn on 0.12 or on 0.13 (see "Warning timeline"); the 0.13 replacement APIs mostly do NOT exist on 0.12, so a guard is needed to migrate early. `buf` key for autocmds and keymaps already works on 0.12.6.

## Upstream status
- Sources: `nvim-0.13/_source/news.txt`, `deprecated.txt` (nightly at 3811b8440). 0.13 is unreleased; the "BREAKING CHANGES IN HEAD OR EXPERIMENTAL" section is still marked "Remove this section before release", so those items (vim.pos/range, vim.opt get shapes, vim.uri backslash, ui2 pager) may still move.
- Verified on the installed 0.12.6 runtime (`/opt/homebrew/Cellar/neovim/0.12.6/share/nvim/runtime`):
  - ABSENT on 0.12: `vim.nonnil`, `vim.npcall`, `vim.uri.decode/from_buf` (no `vim.uri` table), `vim.hl.hl_op`, `nvim_win_resize`, `vim.treesitter.get_captures`.
  - PRESENT on 0.12: `vim.rpcnotify/rpcrequest`, `nvim_get_context`, `vim.str_utfindex`, `buf=` key in `nvim_create_autocmd` (probe: passing `buf` + `pattern` raises "Conflict: 'pattern' not allowed with 'buf'", i.e. the key is parsed) and in `vim.keymap.set/del` (`keymap.lua:88-93` has `buf` plus a "soft-deprecate `buffer` in 0.13, remove in 0.15" TODO).

## What it is - Warning timeline (0.12 vs 0.13)
`vim.deprecate()` (`_core/editor.lua:1259`) only prints a warning when `has("nvim-<removal_version minus 1 minor>")`; a removal version with major > 0 or a minor above current+1 is "soft" (health report only, no message). Consequences:

| Group | Warns on 0.12.6 now? | Warns on 0.13? |
|---|---|---|
| deprecated-0.13 items (win_set_height/width, `buffer` key, BufModifiedSet, vim.F.*, vim.uri_*, on_yank, get_captures_at_pos, character_offset, rpcnotify) | No (replacements mostly missing) | No: soft-deprecated, only `:checkhealth vim.deprecated`. Hard warnings expected ~0.14. UNVERIFIED exact removal versions; docs say "will be removed in the future" |
| Removed in 0.13 (BufModifiedSet event, ctx* funcs, nvim -ll, `reuse_win`, `:connect!`) | No | Gone: BufModifiedSet autocmd silently never fires (no error) |
| `vim.tbl_flatten` (deprecated-0.10, `shared.lua:845` passes removal `'0.13'`) | Yes on 0.12 (has nvim-0.12) | Likely removed or loud; BeastVim already guards it (see table) |
| `vim.tbl_islist`, `vim.tbl_add_reverse_lookup` (removal '0.12') | Warn on 0.11+ | Probably removed on nightly; not used in repo |
| Behavior changes (statusline `%=`/`%<` in groups, autocmd empty pattern, `vim.on_key`+getchar, ClientConfig.cmd cwd, fs.find link, ...) | No | Yes, immediate, no warning |

## Impact on BeastVim - audit table
Legend: AFF = affected. Guard = needs `vim.fn.has("nvim-0.13")` / feature-detect to keep working on 0.12.

### BREAKING (news-breaking) and HEAD-breaking

| Item | Grep evidence | AFF | Fix | 0.13 guard |
|---|---|---|---|---|
| `BufModifiedSet` removed (use `OptionSet modified`) | `lua/beast/libs/starter/init.lua:417`, `lua/beast/libs/tabline/init.lua:95`, `lua/beast/libs/breadcrumb/init.lua:147` | YES (silent: autocmd never fires on 0.13) | Add `OptionSet` with `pattern="modified"` (note `args.buf` is set; `args.match=="modified"`). `OptionSet` exists on 0.12, so it can be applied NOW; keep `BufModifiedSet` only if you want zero risk (unknown events error on nvim_create_autocmd? On removed event name 0.13 would raise E216, so remove it in the same change) | No (OptionSet works on 0.12), but must verify: OptionSet fires for `modified` on 0.12 with same cadence. UNVERIFIED, test in tabline/starter/breadcrumb specs |
| `vim.fs.find` `type` matches symlinks as "link" unless `follow=true` | `lua/beast/util/lsp.lua:66` (`type="file", upward=true`), `neovim_plugins/typescript.bvim/lua/typescript/init.lua:179` (`type="file", upward`). Other finds have no `type` (lsp.lua:117,275-290, root.lua:105,360, explorer/git.lua:314, explorer/health.lua:363) | PARTIAL: a symlinked eslint/package.json would stop matching | Add `follow = true` to both (check `follow` is valid in 0.12: it is documented for 0.12 `vim.fs.find`, UNVERIFIED, verify with `:h vim.fs.find()` before apply) | No if `follow` is accepted on 0.12 |
| `vim.opt` infix chaining removed | grep `vim.opt` in lua/: only `:append/:prepend`, plain assigns (`libs/starter/init.lua:400`, `libs/packer/init.lua:336`, `statuscolumn/config.lua:130-136`, ...) | NO | none | n/a |
| `vim.opt.X:get()` shape changes ("key:value" lists -> map) | only `lua/beast/libs/statuscolumn/fold.lua:45` (`fillchars:get()` already returned a map, read as `fc.foldopen`); `diffopt`/`mousescroll` never read | NO | none | n/a |
| `vim.o/opt/nvim_set_option_value` expand `~` and `$ENV` | `lua/beast/option.lua` has no value containing `~` or `$`; grep of `set_option_value` with `~`/`$`: none | NO | none (re-check any user-provided option strings passed through config) | n/a |
| `vim.diagnostic Status.format` table removed | grep `Status`/`status` in diagnostic config: none in `lua/beast/libs/lsp/config.lua` (no `format =` table) | NO (UNVERIFIED for plugin specs under `lua/beast/plugins/`; no hits) | n/a | n/a |
| `current_line` of virtual_text/virtual_lines applied on `CursorHold` | `grep current_line`: none in repo | NO (check `lua/beast/libs/lsp/config.lua:12` `float = {}` is the diagnostic float, unrelated) | n/a. Note `libs/lsp/attach.lua:103` already uses CursorHold; `updatetime` set in option.lua to verify (value reasonable) | n/a |
| `ClientConfig.cmd` (string array) default cwd = `root_dir` | `lua/beast/libs/lsp/init.lua:175-178` builds `root_dir` for every server; `neovim_plugins/typescript.bvim` uses function `cmd` at 37/109 (unaffected: function form) | LOW: servers with array `cmd` and relative paths/`node_modules/.bin` now run in project root | Prefer absolute binaries (Mason `bin/` is absolute, so OK). Run bench `scripts/bench-lsp.lua` and one real server per language | n/a (behavior only) |
| `client.attached_buffers[buf]` = languageId string (was true) | `lua/beast/libs/lsp/attach.lua:213` and `lua/beast/libs/breadcrumb/init.lua:226` only use `pairs()` keys | NO | none | n/a |
| `vim.on_key` not invoked for keys consumed by `getchar()` | `lua/beast/libs/key/hint/init.lua:128` (autorepeat watch timer, resets on any key), `scroll/init.lua:291`, `searchcount/init.lua:211` (only ESC), `scripts/bench-ux/probe.lua:43`; getchar users: `hint/init.lua:228,300,311`, `hint/loop.lua:80`, `confirm/ui.lua:320`, `explorer/search/prompt.lua:23` | LOW-MED: hint autorepeat watch only runs outside the hint getchar loop; but `probe.lua` key-to-paint timing and searchcount ESC (if ESC is consumed by getcharstr in a prompt) lose events | Re-run `bench-ux.sh` on 0.13; confirm hint resume still triggers (test `test/libs/key/hint*`) | n/a |
| `stdpath("log")` -> `stdpath("state")/logs` | `grep stdpath.*log`: none (Makefile:39 uses `NVIM_LOG_FILE` explicit) | NO | none | n/a |
| `nvim -ll` removed | none in scripts/, Makefile, .github, docs; all benches use `-l` | NO | none | n/a |
| `nvim -l` `print()` now to stdout, no line-stripping | benches use `print`/`io.stdout` heavily (`scripts/bench-*.lua`) | LOW: output formatting only | glance at bench output on 0.13 | n/a |
| `Q`/`v_Q` add multicursor | no `Q` mapping in `lua/beast/libs/key/builtin.lua`; only `<leader>Q` (builtin.lua:6) | NO (behavior change for user muscle memory of `Q`) | optional: copy the old-behavior map from news if wanted | n/a |
| `gQ` Ex mode -> `1q:`/`:exmode`; `:restart` changed; `ZR` | `grep gQ|:restart|ZR`: only a comment `tabline/config.lua:36` | NO | none | n/a |
| ins-repeat replays full Insert, visual-repeat semantic, diffget/put repeatable | no `inoremap <Left>` style maps; `lua/beast/libs/key/builtin.lua` has no `<Left>`/`<Right>` insert maps (UNVERIFIED for whole config: grep "i\", \"<Left>" none) | NO (user-visible behavior; mention) | optional `i_CTRL-O` maps | n/a |
| `cgn` doesn't change `'<`/`'>`, `g@<C-v>l` block `']` | no `operatorfunc`/`g@` usage in lua/ (UNVERIFIED, quick grep `operatorfunc`: none) | NO | none | n/a |
| `:connect!` removed | none | NO | none | n/a |
| cmdwin: one level, no expr-reg `c_CTRL-F` | none | NO | none | n/a |
| API: Lua callbacks serialize as `"<Lua ...>"` over RPC | no RPC consumers of get_keymap callbacks in repo (review lib is its own WS server) | NO | none | n/a |
| `nvim_create/exec/clear_autocmds` empty non-nil pattern no longer nil; empty array event | grep: every call passes explicit patterns; `lua/beast/libs/statusline/init.lua:194` passes `pattern = pattern` from `split_event` (can be nil: fine) | NO unless `pattern = ""` is generated. Check `split_event` returns nil (not "") for no-pattern events | verify `split_event` | n/a |
| TUI/--remote-ui reject server-to-client API calls | repo has no remote-ui clients | NO | none | n/a |
| Statusline: `%=`/`%<` now apply inside item groups; default group truncation changed | `lua/beast/libs/statusline/init.lua:294-306` (`%<`, `%=` at top level, not in `%(...%)`), `tabline/init.lua:173`, `option.lua:116` titlestring (`%<%F %= - BeastVim`, top level) | NO unless any component emits `%(`. `grep "%%%("` in components: none | none (re-verify component output with `%-N.M(` if added) | n/a |
| `rulerformat` can't be set empty | `grep rulerformat`: none | NO | none | n/a |
| Bottom-right cell no longer empty with ruler | repo uses cmdheight=0/ui2 | NO | visual check only | n/a |
| ui2 pager no longer `<CR>`; `cfg.pager_char`, `cfg.msg.msg.timeout` replaced by 'messagesopt' | `lua/beast/libs/messages/init.lua:70` (`ui2.enable(deepcopy(config.ui2))`), `messages/config.lua:12-22`; grep `pager_char`/`cfg.msg`: none | LOW: only if `config.ui2` sets `msg.timeout`/`pager_char` (check `config.lua:13-20`; it passes ui2 opts through, so any removed key is ignored or errors) | Open `messages/config.lua`, drop removed keys on 0.13; add `messagesopt` timeout path | YES (ui2 option shape differs by version). Also `vim._core.ui2` is private API (messages/health.lua:19 already handles missing) |
| `vim.pos`/`vim.range` always need `buf`, `cursor()` removed, `pos.to_cursor` tuple; `vim.log.new` param rename | `grep vim.pos|vim.range|vim.log.new`: none | NO | none | n/a |
| `vim.uri.to_fname()`/`vim.uri_to_fname` returns `/` seps, drops query, UNC host handling; backslash URIs not URLs | `lua/beast/util/root.lua:80`, `typescript.bvim/.../init.lua:134,198,208` (`cpp.bvim/lua/cpp/init.lua:198,208`) | LOW (Linux/macOS identical for file:// without query/host) | migrate to `vim.uri.*` alias with guard (see deprecations) | YES for the rename |
| `ctxget/pop/push/set/size` removed | none | NO | none | n/a |
| `msg_show.completion` -> `msg_show.progress` events | `libs/messages/*`, `libs/toast/*`: grep `completion` in router: none | NO (confirm `router.lua` has no `kind == "completion"` rule; UNVERIFIED) | check `lua/beast/libs/messages/router.lua` route matchers | n/a |
| Interactive Ex mode as cmdwin; `mode()` "cv" only for -es | `grep -e|exmode`: none; `mode()=="cv"` check: none | NO | none | n/a |
| Windows trust db path reset | macOS only | NO | none | n/a |

### CHANGED FEATURES

| Item | Grep evidence | AFF | Fix | Guard |
|---|---|---|---|---|
| `"buffer"` -> `"buf"` in nvim_{create,exec,clear,get}_autocmds (old still accepted) | AUTOCMD call sites passing `buffer = ...`: `libs/input/ui.lua:138,183`, `libs/explorer/autocmds.lua:219`, `libs/explorer/prompt.lua:155`, `libs/explorer/search/init.lua:140`, `libs/lsp/attach.lua:105,112,180`, `libs/key/cheatsheet/init.lua:92`, `libs/finder/autocmds.lua:40,46,53`, `libs/finder/ui/input.lua:110,119`, `libs/review/session.lua:367`, `libs/view/diff.lua:245`, `libs/select/ui.lua:205,237`, `libs/git/preview.lua:357,369`, `libs/git/blame_view.lua:278`, `libs/packer/ui.lua:1583`, tests `test/libs/finder/input_initial_spec.lua:17`, `test/libs/finder/helpers/child/finder.lua:160`. Non-autocmd false positives excluded (`key/core.lua:239` is a `User` data payload). Wrappers passing opts through: `libs/treesitter/context/init.lua:200` (`au(event, opts)`) | YES, cosmetic, not breaking | rename to `buf =`. Works on 0.12.6 (verified: parsed, conflicts with `pattern`) | NO |
| keymap `buffer` -> `buf` (`vim.keymap.set/del`; deprecated-0.12 table lists it, source TODO says soft-deprecate in 0.13, remove 0.15) | about 54 keymap sites, e.g. `libs/notify/ui.lua:62`, `libs/explorer/keymaps.lua:16`, `libs/finder/keymaps.lua:255`, `libs/key/core.lua:315,343` (wrapper: `opts.buffer = buffer`), `libs/key/cheatsheet/init.lua:79`, `libs/packer/ui.lua:1570`, `libs/git/blame_view.lua:214,219,243`, `beast/init.lua:522` | YES, cosmetic | rename; `buf` accepted on 0.12.6 `keymap.lua:88`. NOTE `libs/key/core.lua` wrapper `Key` spec API also uses `buffer` as public spec field - decide whether to rename the BeastVim-level API or only the final `vim.keymap.*` opts | NO |
| `vim.fs.normalize` `expand_env=false` -> `plain=true`, `~` not expanded | `lua/beast/util/root.lua:244`, `libs/review/server/lockfile.lua:28,30` (`normalize("~/.claude/ide")` relies on `~` expansion: unchanged unless `plain`), `identity.lua:17`, `colorschemes.lua:23,26`, `tools.lua:63`; no `expand_env` option used | NO | none | n/a |
| `vim.fs.abspath` returns URLs as-is | no direct use | NO | none | n/a |
| `vim.uri.from_fname` resolves relative paths | uses `vim.uri_from_bufnr/fname`: `typescript.bvim:134`, `cpp.bvim:198` | NO | none | n/a |
| `nvim_exec_autocmds({buf=})` runs in target buffer context | `test/libs/finder/input_initial_spec.lua:17`, `test/libs/finder/helpers/child/finder.lua:160` (fire `TextChanged(I)` on input buf) | LOW: now executes in the input buffer context (previously current). Specs should be fine or improved | rerun finder specs | n/a |
| Editing a directory shows `filetype=directory` buffer | `lua/beast/init.lua:297-310` (`startup_dir()` for `nvim <dir>` -> explorer), `libs/explorer/init.lua:70`, `util/root.lua:52` | LOW-MED: `nvim .` now creates a directory buffer before explorer opens; verify explorer/starter/tabline treat it (buftype/filetype) like previous netrw-less empty state | manual E2E: `nvim .`, `nvim dir/` on 0.13 | n/a |
| `OptionSet` not triggered by background detection at startup | `libs/treesitter/context/init.lua:207`, `statuscolumn/init.lua:321`, `git/current_line_blame.lua:335` (match specific options) | NO | none | n/a |
| `SessionLoadPost` not in :mkview; Session{Write,Load} not triggered by :mkview | `lua/beast/libs/session/init.lua` (grep Session events: none by name) | NO | none | n/a |
| LSP floating preview converted to normal window no longer auto-closed | no conversion in repo | NO | none | n/a |
| `hl-CursorLineFold/Sign` always used with cursorline | `lua/beast/theme/highlights.lua:138` sets `CursorLineFold = { fg = p.text, bg = p.background }` | YES (visual): foldcolumn/signcolumn cell on cursorline will now use these groups; `CursorLineSign` unset in theme | pixel check on 0.13 cursorline; define `CursorLineSign` to match `CursorLineNr`/Normal bg | n/a |
| `vim.lsp.util.apply_text_edits` `keep_cursor` | no use | NO (opportunity) | n/a | n/a |
| `vim.keymap.set/del` accept list `lhs` | opportunity | n/a | n/a | n/a |
| `$NAME` validity not by 'isident' | none | NO | none | n/a |
| statuscolumn click labels per row; v:virtnum in click fn | `libs/statuscolumn/*` click fns | NO (opportunity) | n/a | n/a |
| `:Open` no args uses current file | none | NO | none | n/a |
| `tagfunc` used for :tag completion, char cluster widths (Thai, half-width kana) | none | NO (statusline width calc via `strdisplaywidth` is unaffected) | none | n/a |
| `DiffUpdated`: window layout change disallowed | `grep DiffUpdated`: none | NO | none | n/a |
| `sockconnect()` closes on EOF | no `sockconnect`; review lib uses uv TCP (`libs/review/server/tcp.lua`) | NO | none | n/a |
| `:helptags` needs vimdoc parser | BeastVim generates helptags? `grep helptags`: none | NO | none | n/a |
| Markdown inline conceal of backslash escapes, `@string.escape` no longer for escapes | `markdown.bvim` queries / `lua/beast/theme/highlights.lua` markdown captures | LOW visual | glance at markdown rendering on 0.13 | n/a |

### REMOVED FEATURES

| Item | Grep | AFF | Fix |
|---|---|---|---|
| Vimscript `ctxget/pop/push/set/size` | none | NO | none |
| `reuse_win` in `vim.lsp.buf.declaration/definition/type_definition/implementation` | `grep reuse_win`: none | NO | none |

### DEPRECATIONS (deprecated-0.13)

| Item | Grep evidence | AFF | Fix | Guard |
|---|---|---|---|---|
| `nvim_win_set_width` / `nvim_win_set_height` -> `nvim_win_resize(win, width, height, {anchor})` (-1 = no change) | `lua/beast/libs/window/win.lua:24,28` (wrappers `M.set_width/set_height`), `libs/explorer/autocmds.lua:278`, `explorer/actions/split_open.lua:38`, `explorer/actions/open.lua:36`, `libs/git/blame_view.lua:137` | YES (soft, no warning) | Funnel all through `libs/window/win.lua` wrappers (explorer/blame_view call API directly, refactor to wrapper first per repo rule); in wrapper: `if api.nvim_win_resize then api.nvim_win_resize(w, n, -1) else api.nvim_win_set_width(w, n) end` | YES (feature-detect `api.nvim_win_resize`). NOW-on-0.12: only the refactor-to-wrapper step |
| `BufModifiedSet` | see BREAKING table | YES | see above | no |
| `vim.hl.on_yank` -> `vim.hl.hl_op` | `grep on_yank`: none | NO | none | n/a |
| `vim.F.if_nil/ok_or_nil/npcall/nil_wrap` -> `vim.nonnil`/`vim.npcall`/... | `grep "vim.F."`: none | NO | none | n/a |
| `vim.uri_decode/encode/from_bufnr/from_fname/to_bufnr/to_fname` -> `vim.uri.*` | `lua/beast/util/root.lua:80` (`uri_to_fname`), `cpp.bvim/lua/cpp/init.lua:198,208`, `typescript.bvim/lua/typescript/init.lua:134` | YES (soft) | add local helper in `util/` (`uri.to_fname = vim.uri and vim.uri.to_fname or vim.uri_to_fname`), use in root.lua; same shim in language plugins (they are separate repos, so inline `(vim.uri and vim.uri.from_buf or vim.uri_from_bufnr)`) | YES (`vim.uri` table absent on 0.12) |
| `vim.treesitter.get_captures_at_pos(buf,row,col)` -> `vim.treesitter.get_captures(buf, {row,col})` | `lua/beast/libs/autopairs/skip.lua:48` (pcall-wrapped), `autopairs/health.lua:16` message | YES (soft) | `local get = vim.treesitter.get_captures; if get then ... get(0,{row,col}) else get_captures_at_pos(...)`; check return shape (captures with `capture` field) is the same on 0.13. UNVERIFIED | YES |
| `v:echospace` | `grep echospace`: none | NO | none | n/a |
| `vim.lsp.util.character_offset` -> `vim.str_utfindex` | none | NO | none | n/a |
| `ctx*` Vimscript | none | NO | none | n/a |
| `rpcnotify()`/`rpcrequest()` -> `vim.rpcnotify/rpcrequest` | no Lua `vim.fn.rpc*`; grep `rpc(notify|request)\(`: none | NO | none | n/a |

### Still-pending older deprecations (deprecated-0.12 / 0.11 / 0.10 / <=0.9) relevant to removal soon

| Item | Evidence | AFF | Fix | Guard |
|---|---|---|---|---|
| `vim.loop` (0.10) | `libs/explorer/autocmds.lua:87`, `libs/key/cheatsheet/init.lua:88`, `libs/packer/ui.lua:1579` (`vim.loop.hrtime()`), `libs/packer/init.lua:90`, `libs/notify/test.lua:43`, `libs/toast/test.lua:32`, `util/lsp.lua:120`; the many `vim.uv or vim.loop` are fine | YES (cosmetic; `vim.loop` still alive on 0.12) | replace the 7 bare `vim.loop` with `vim.uv` | NO (`vim.uv` exists since 0.10) |
| `vim.highlight` (0.11) | `libs/treesitter/context/render.lua:270` fallback `vim.highlight.priorities.treesitter` after `vim.hl` branch | LOW (dead fallback) | drop the `or vim.highlight...` branch | NO |
| `vim.tbl_flatten`, `vim.lsp.get_active_clients` | `util/lsp.lua:204,331` both behind `nvim_eleven` guard | dead branch on >=0.11 | delete the legacy branch (min version is 0.12 per messages/health.lua) | NO |
| `nvim_buf_add_highlight` (0.11) | `libs/input/ui.lua:100` (pcall) | YES (still works on 0.13, UNVERIFIED removal) | `nvim_buf_set_extmark` / `vim.hl.range` | NO |
| `vim.lsp.start_client` | comments only (`libs/lsp/init.lua:181`, scripts/bench-lsp.lua:9, `test/libs/lsp/init_spec.lua:64`) | NO | none | n/a |
| `vim.lsp.buf_request_all` | `libs/finder/source/lsp.lua:82`, `libs/breadcrumb/symbols/lsp.lua:204`; both already read `res.err` (renamed from `error`) | NO | none | n/a |
| `vim.diagnostic.goto_next/prev`, `win_id`, `float` jump opts | grep none (key lib/lsp use `vim.diagnostic.jump`? UNVERIFIED, grep `goto_` in lua/: none) | NO | none | n/a |
| `vim.diff`, `ownsyntax`, `vim.keymap` "buffer", semantic_tokens.start/stop, codelens.* | none (only the keymap `buffer` spelling, covered above) | NO | none | n/a |
| `nvim_set_decoration_provider on_line` (0.12) | `grep on_line`: not found in lua (uses `on_win/on_range`? UNVERIFIED) | NO | none | n/a |

## Migration / adoption plan

### Quick wins applicable NOW on 0.12 (no behavior change)
1. `BufModifiedSet` -> `OptionSet` pattern `modified` in `starter/init.lua:417`, `tabline/init.lua:95`, `breadcrumb/init.lua:147`. Verify: specs for tabline/breadcrumb/starter (`make test TEST_FILTER=...`); manual: edit a file, confirm modified dot/state toggles (also covers `:w` -> unmodified).
2. Autocmd `buffer =` -> `buf =` at the ~23 sites listed. Verify: grep `buffer\s*=` inside autocmd calls (use the script approach: no hit), `make test`.
3. Keymap `buffer =` -> `buf =` (about 54 sites). Decide the `Key` lib's public spec field name first (`libs/key/core.lua:315,343`, `cond.lua:48-93`, `api.lua`). Verify: `make test` (key specs), cheatsheet and hint E2E.
4. `vim.loop` -> `vim.uv` (7 sites), delete `vim.highlight` fallback (`render.lua:270`), delete `vim.tbl_flatten` and `get_active_clients` legacy branches (`util/lsp.lua:204,331`).
5. Route the 5 direct `nvim_win_set_width/height` calls through `libs/window/win.lua` wrappers (pure refactor; wrapper becomes the single place to swap in `nvim_win_resize`). Per repo convention: refactor first, no duplication.
6. `vim.fs.find(type="file", upward)` at `util/lsp.lua:66` and `typescript.bvim:179`: add `follow = true` ONLY after confirming 0.12 accepts the option (UNVERIFIED), else leave for the 0.13 step.
7. Replace `nvim_buf_add_highlight` in `libs/input/ui.lua:100` with extmarks (optional).

### Needs 0.13 (guard with feature detection, not version)
8. `nvim_win_resize` in `win.lua` wrappers: `local resize = api.nvim_win_resize`.
9. `vim.uri.*`: shim `util.uri` (root.lua) and inline in the two language plugins.
10. `get_captures` in `autopairs/skip.lua:48`: detect `vim.treesitter.get_captures`.
11. `messages/config.lua`: drop `pager_char`/`msg.msg.timeout` equivalents if present, add 'messagesopt' pager/timeout when `has("nvim-0.13")`.
12. Theme: define `CursorLineSign` (and re-check `CursorLineFold`, `theme/highlights.lua:138`).

### Prioritized checklist
- [ ] P0 (silent break on 0.13): BufModifiedSet x3 (quick win 1).
- [ ] P0: fs.find `type="file"` symlink semantics at `util/lsp.lua:66`, typescript.bvim:179.
- [ ] P1: ui2 config keys vs 'messagesopt' (`libs/messages/config.lua`), verify pager behavior with `<CR>` removal.
- [ ] P1: `nvim <dir>` directory buffer behavior (`beast/init.lua:297-310`, explorer, starter, tabline).
- [ ] P1: `vim.on_key` + getchar semantics for key hint / bench-ux probe / searchcount.
- [ ] P1: `CursorLineSign`/`CursorLineFold` visual check.
- [ ] P2: `nvim_win_set_width/height` migration with guard; `vim.uri.*` shim; `get_captures_at_pos` guard.
- [ ] P2: autocmd/keymap `buffer` -> `buf` rename (cosmetic, but doing it early silences future hard warnings).
- [ ] P2: `vim.loop` / `vim.highlight` / dead legacy-branch cleanup.
- [ ] P3: ClientConfig.cmd cwd (run one server per language), `print()` bench output, markdown capture visual check, `Q` muscle memory, ins-repeat behavior.

## Risks and open questions
- Removal versions for the 0.13 deprecations are not in the docs (UNVERIFIED); `vim.deprecate` "soft" rule implies no warnings on 0.13, hard warnings around 0.14.
- The HEAD-breaking section (vim.pos/range, `opt:get`, uri backslash, ui2 pager) can still change before the release; re-diff news.txt at release.
- `OptionSet modified` parity with `BufModifiedSet` (fires on `:e!`, undo to saved state, `:w`): UNVERIFIED on 0.12; test before swapping on tabline (hot path, covered by `scripts/bench-tabline.lua` and the UX bench).
- `follow` option for `vim.fs.find` on 0.12: UNVERIFIED (check `:h vim.fs.find()`).
- `vim._core.ui2` is a private module that BeastVim reaches into (`messages/init.lua:70,82`); renamed internals in 0.13 are the most likely source of an actual failure. Health check already degrades to the legacy UI.
- Decision for coordinator: rename the BeastVim `Key` public spec field `buffer` -> `buf` (API change for any user config) or only translate at the `vim.keymap.*` boundary.
