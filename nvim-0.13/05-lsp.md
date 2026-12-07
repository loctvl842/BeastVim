# LSP changes in Neovim 0.13

## TL;DR
- 0.13 is mostly additive for LSP; only one real removal affecting us class (`reuse_win`, unused here) and one type change (`attached_buffers[buf]` boolean -> languageId string, we only use keys).
- BeastVim impact is low: no use of `reuse_win`, `reuse_client`, `character_offset`, `apply_text_edits`, `vim.lsp.completion` (completion is blink.cmp, formatting is conform.nvim).
- Opportunities: `vim.lsp.foldtext()` (we set `foldtext=""`), `cmd` cwd = `root_dir` (behavior change for servers, verify), `workspace/foldingRange/refresh`, shared watchers + semantic token overscan (free perf).
- Priority P2 (nothing breaks), effort S. One thing to smoke-test: `client/registerCapability` handler override in attach.lua vs new dynamic completion registration.

## Upstream status
All items below are merged on master (nightly 3811b8440), news.txt entries confirmed. No LSP item looks experimental. Open/moving: none identified; milestone due 2026-12-01. Some fixes are also backported to release-0.12 (e.g. #41163 reuse_client, #40198 overscan, #40036/#40254 semantic tokens, #42962 diagnostic refresh), so a few of these already apply on 0.12.6.

Merged PRs (label lsp, 0.12 branch onward):
| PR | Change |
|---|---|
| #41748 | feat: dynamic registration of `completionProvider` (not advertised by default) |
| #41771, #41762 | fixes: dynamicRegistration breaks capability readers; announce typeHierarchy/executeCommand |
| #40769 | feat(completion): `CompletionList.applyKind` |
| #41019 | commit chars: only whole characters (commitCharacters support itself in news) |
| #42189 | `vim.lsp.completion.get({ client_id })` |
| #41850 | `buf.format` `timeout_ms` with `async=true` (per client) |
| #40079 | `vim.lsp.formatexpr()` falls back to `textDocument/formatting` |
| #41163 (+#41221 backport) | `reuse_client(client, config, bufnr)`-style: predicate receives target buffer |
| #39446 | `vim.lsp.buf.{declaration,definition,type_definition,implementation}` take arbitrary positions; switchbuf; `reuse_win` removed (in "removed" section of news) |
| #41780 | `workspace/foldingRange/refresh` |
| #41778 | perf: share compatible file watchers |
| #40036 | perf: overscan semantic_token range requests (backported to 0.12) |
| #40331 | `cmd` cwd defaults to `root_dir` |
| #39499 | languageId change sends didClose/didOpen (related to `attached_buffers` string) |
| #40770 | open_floating_preview windows converted to normal windows no longer auto-closed |
| #40569, #40691 | refactor: inlay_hint into capability framework; unify LspNotify + decoration provider |
| #41126 | didSave only sent to clients attached to the buffer |
| #39222 | `table.clear` for internal data (perf) |
| #42453 | advertise `workspaceEdit.documentChanges` |
| #42790 | settings replaced in `before_init` were ignored (fixed) |
| (news) | nested snippets; `:checkhealth vim.lsp` marks current buffer; `apply_text_edits` `keep_cursor`; `foldtext` highlights; `preselect` support |
Deprecated: `vim.lsp.util.character_offset()` -> `vim.str_utfindex()` (deprecated.txt line 59).

## What it is
```lua
-- completion
vim.lsp.completion.get({ client_id = id })        -- request from one client only
-- commitCharacters now work, preselect honored if 'completeopt' has "preselect"
-- capability opt-in for dynamic completion registration:
capabilities = { textDocument = { completion = { dynamicRegistration = true } } }
-- go-to
vim.lsp.buf.definition({ loclist = false, on_list = ..., })  -- reuse_win REMOVED; follows 'switchbuf'; accepts arbitrary position
-- folding
vim.opt.foldtext = "v:lua.vim.lsp.foldtext()"    -- highlights collapsed text
-- format
vim.lsp.buf.format({ async = true, timeout_ms = 2000 })  -- timeout now per client
vim.lsp.util.apply_text_edits(edits, bufnr, enc, { keep_cursor = true })
-- client config
vim.lsp.config("x", { cmd = {"x"}, reuse_client = function(client, config, bufnr) ... end })
client.attached_buffers[bufnr] --> "lua" (languageId string) instead of true
```

## Impact on BeastVim
Verified by grep of `lua/`.
| File / lib | Current code | 0.13 effect | Type |
|---|---|---|---|
| `lua/beast/libs/lsp/attach.lua:213` | `for buf in pairs(client.attached_buffers)` | keys only, unaffected by boolean -> string | none |
| `lua/beast/libs/breadcrumb/init.lua:226` | `for bufnr in pairs(client and client.attached_buffers or {})` | same, unaffected | none |
| `lua/beast/libs/lsp/attach.lua:36-55` | `foldmethod=expr`, `foldexpr=v:lua.vim.lsp.foldexpr()` per window | still works; now also reacts to `workspace/foldingRange/refresh` automatically; `foldtext` option unused | opportunity |
| `lua/beast/libs/statuscolumn/config.lua:120,136` | `foldtext=""` global and per-window | `vim.lsp.foldtext()` only helps if foldtext is set; current empty string (shows first line with its own highlighting) overrides it. Adopting it would mean conditionally setting `foldtext=v:lua.vim.lsp.foldtext()` in `apply_fold` | opportunity (optional; check how it renders vs current look) |
| `lua/beast/libs/lsp/attach.lua:207-219` | overrides `vim.lsp.handlers["client/registerCapability"]`, calls default then re-applies capability side effects | Handler contract unchanged, but 0.13 adds completionProvider dynamic registration and refactors capabilities (#40569, #40691). Wrapper calls the default, so should keep working; re-run `apply_capabilities` is idempotent per comments | smoke test |
| `lua/beast/libs/lsp/init.lua:170-196` | builds capabilities via `M.capabilities()` (base + blink contribs); sets `before_init` to re-resolve and assign `conf.capabilities` | #42790 fixed settings-replaced-in-before_init; capabilities path not affected. We do not set `completion.dynamicRegistration`, so unchanged default | none |
| `lua/beast/libs/lsp/init.lua:43-90` | `root_dir` function wrappers, `root_markers` scoring | `cmd` string-array servers now spawn with cwd = `root_dir` (was nvim cwd). Servers launched via Mason binaries are unaffected by relative-path behavior unless `cmd` uses relative paths; `util/lsp.lua:116` `get_typescript_server_path(root_dir)` is path-based on root_dir, fine | behavior change, verify |
| `lua/beast/libs/lsp/health.lua:16` | warns on 0.11, "0.12 recommended" | could update the message once 0.13 target decided | cosmetic |
| `lua/beast/libs/finder/source/lsp.lua:50-93` | own `get_clients`, `make_position_params`, `locations_to_items` for definitions/references; not `vim.lsp.buf.*` | not affected by switchbuf/reuse_win changes. `gd` etc. in `lua/beast/init.lua:524` goes through the finder (`bind("gd", ...)`). No `reuse_win` anywhere | none |
| `lua/beast/init.lua:531-532` | `vim.lsp.buf.rename`, `vim.lsp.buf.code_action` | unchanged API | none |
| `lua/beast/libs/packer/builtin.lua:244` | `formatexpr = conform.formatexpr()` | LSP formatexpr fallback (#40079) irrelevant since conform owns it; conform itself falls back to LSP formatting | none |
| `lua/beast/libs/packer/builtin.lua:193-216` | conform `format()` | not `vim.lsp.buf.format`; `timeout_ms` change irrelevant | none |
| Completion (blink.cmp, `plugins/coding.lua`, `libs/statusline/components/blink.lua`) | blink.cmp, not `vim.lsp.completion` | commitCharacters/preselect/applyKind/nested snippets in core only matter for native completion. blink has its own handling. Nothing to do unless native completion is adopted | none |
| `lua/beast/libs/mason/init.lua` | registration gating before `vim.lsp.enable` | no API in scope changed | none |
| Semantic tokens | not used directly; `treesitter/highlights.lua:160`, `treesitter/context/render.lua:288` mention LSP tokens/extmarks | overscan (#40036) reduces flicker; no API change | free perf |
| `vim.lsp.util.character_offset` / `apply_text_edits` / `open_floating_preview` / `reuse_client` | grep found no usage | n/a | none |
| `lua/beast/util/lsp.lua:222,328-331` | already guards deprecated `get_active_clients` (`nvim_eleven`) | `get_active_clients` removed earlier; guarded path ok. Note deprecated.txt list still shows removal of older APIs, none used | verify only |

## Migration / adoption plan
1. Install 0.13, run `NVIM_APPNAME=BeastVim nvim` with a Lua and a TS file; `:checkhealth vim.lsp` (now marks current buffer). Verify no errors from `libs/lsp/health.lua`.
2. Smoke test `client/registerCapability` wrapper (attach.lua:207): open a TS project (vtsls/denols emit late registration); confirm inlay hints and codelens still enable after handshake. Also check no double-wrapping on `:Beast reload` style flows.
3. Verify `cmd` cwd change: for each registered server in `plugins/lang*` check `cmd` is absolute/binary name. Run a server that resolves relative config files (e.g. lua_ls with `.luarc.json`, tsserver). `vim.print(vim.lsp.get_clients()[1].config.cmd)` and check process cwd with `lsof -p <pid> | grep cwd`.
4. Folding: confirm `foldexpr` LSP still applies; edit a file and watch folds update after server refresh. Decide whether to set `foldtext=v:lua.vim.lsp.foldtext()` in `apply_fold` (attach.lua:44-55) guarded by `vim.fn.exists("*vim.lsp.foldtext")` or `vim.fn.has("nvim-0.13")`; must override statuscolumn's `foldtext=""` per window (View.win.wo, same pattern as foldexpr). Verify visual match with current fold line look.
5. (Optional) Bump `libs/lsp/health.lua` version text. Keep 0.12 compat via `vim.fn.has("nvim-0.13")`.
6. Perf: rerun `./scripts/bench-startup.sh` and `bench-ux.sh` before/after to capture watcher sharing and semantic token overscan gains (no code changes).
7. Do not adopt native `vim.lsp.completion` unless replacing blink.cmp; if later tried, set `completion.dynamicRegistration` consciously.

## Risks and open questions
- `cmd` cwd default: biggest behavioral change; low probability but could break servers relying on nvim cwd (e.g. relative `--config`). UNVERIFIED which of our registered servers do this; grep for `cmd` in lang plugins found only generic wrappers in `libs/lsp`, individual servers live in language plugins outside this repo tree (BeastVim/<Lang> plugins).
- `foldtext` adoption conflicts with statuscolumn's explicit empty `foldtext` (global + per-window); needs a deliberate ordering decision.
- The `reuse_client` signature is described as "passes the target buffer"; exact arg order should be confirmed in `runtime/doc/lsp.txt` before using (we do not use it now).
- Language plugins (new-lang skill scaffolds, external BeastVim/<Lang> repos) may use `reuse_client`, `buf.definition{reuse_win}`; not searchable from this repo (UNVERIFIED).
- Decision for coordinator: whether to treat `vim.lsp.foldtext()` adoption as in scope.
