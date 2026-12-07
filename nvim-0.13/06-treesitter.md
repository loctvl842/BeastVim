# Treesitter in 0.13

## TL;DR
- 0.13 adds `vim.treesitter.select()` + default Visual maps `an`/`in`/`]n`/`[n`/`]N`/`[N`, `get_captures()` (replaces `get_captures_at_pos`), `@noconceal`, conceal-aware 'wrap', bundled `diff` parser, `register_cbs()` unregister fn, 50-100% faster injection-heavy highlighting.
- Only one real code hit: `lua/beast/libs/autopairs/skip.lua:48` calls the now-deprecated `get_captures_at_pos` (still works, removal targeted 0.15). No breaking change found.
- Action: migrate that one call with a 0.12-compatible shim; everything else is free perf or opportunity (incremental selection for free, no lib needed).
- Priority P2 (nothing breaks), effort S.

## Upstream status
All merged on master (nightly 3811b8440); news.txt TREESITTER section lists them. Stable APIs unless noted.
| Item | PR | Date | Notes |
|---|---|---|---|
| `vim.treesitter.select()` + default maps | #39069 (feat: public method for incremental selection), #41106 (lsp/ts selection merge + fixes), #41016/#41026 (select reset to `v` visualmode, backport) | 2026-05..07 | `@since` not stated in code; defaults documented under `*treesitter-incremental-selection*` |
| `get_captures()` | #42132 | 2026-09-28 | `get_captures_at_pos` deprecated, `vim.deprecate(..., '0.15')`, so no warning-removal before 0.15 |
| `@noconceal` | #35087 | 2026-04-25 | |
| Conceal-aware 'wrap' | #42370 (refactor), #42642, #42621 (edge-case fixes) | Oct-Nov 2026 | still receiving fixes |
| Bundled `diff` parser | #40778, #40866 (queries), #41312 (bump to v0.2.0) | Jul-Aug 2026 | |
| `register_cbs()` returns unregister fn | #42680 (weak refs, release replaced parsers), #43012 (callbacks outlive highlighter/fold state) | Nov 2026 | very recent, still moving |
| Injection perf 50-100% | not located by title search; news.txt PERFORMANCE section. Related: #42735 (don't touch finished trees every redraw), #42512 (empty injection region parsed whole buffer) | Oct-Nov 2026 | PR for "reuse edited child-tree ranges" UNVERIFIED by number |
| Markdown backslash conceal / no `@string.escape` | markdown queries change, PR number UNVERIFIED | | |
| `:helptags` via vimdoc parser | PR UNVERIFIED | | news.txt line ~680 |

Merged but not in news.txt: #41734 conceal_lines applied to injected trees, #41735 `#has-parent?` nil-parent fix, #41090 `TSHighlighter.new()` idempotent, #41021 fold ranges clamped, #42301 foldminlines error after wipe, #41639 `inspect_tree()` accepts string title, #43023 fold test flake. All fixes, no API change.

## What it is
```lua
-- docs: treesitter.txt *treesitter-incremental-selection*
vim.treesitter.select('parent'|'child'|'next'|'prev'|'extend_next'|'extend_prev', count?)
```
Default Visual-mode maps: `an` parent (falls back to `vim.lsp.buf.selection_range()` without a parser), `in` previous/first child (same fallback), `]n`/`[n` next/prev sibling, `]N`/`[N` extend selection to next/prev sibling.

```lua
vim.treesitter.get_captures(buf, start, stop?)
-- start/stop: row (whole line / excluded row) or {row, col} (0-based, bytes). stop is exclusive.
-- returns vim.treesitter.CaptureInfo[]: { capture, metadata, lang, id, pattern_id, row, col, end_row, end_col }
-- returns {} when TS highlighting is not active in buf
vim.treesitter.get_captures(0, { row, col })  -- replacement for get_captures_at_pos(0, row, col)
```
Differences from old: parses the requested range first (`tree:parse(range)`) so offscreen injections are not missed; adds line/range queries. `get_captures_at_cursor(win)` is kept and now delegates to it. Result entries carry `capture` (name without `@`), same field the old API used.

`@noconceal`: `((identifier) @noconceal)` overrides any conceal set on that range.
`LanguageTree:register_cbs(cbs, recursive)` now returns an unregister function. Replaced parsers are now collectable (callbacks hold weak refs, `on_bytes` returns true to detach).
Markdown inline: backslash in escapes is concealed; escapes and hard line breaks no longer use `@string.escape`.

## Impact on BeastVim
| File | Current | Change | Type |
|---|---|---|---|
| `lua/beast/libs/autopairs/skip.lua:48` | `pcall(vim.treesitter.get_captures_at_pos, 0, ctx.row - 1, lookup_col)` then iterates `cap.capture` | Use `get_captures(0, {row, col})` on 0.13; same fields. Deprecation warning appears once on 0.13 (removal 0.15) | Deprecation (non-breaking) |
| `lua/beast/libs/autopairs/health.lua:16` | error string mentions `get_captures_at_pos`, checks `has("nvim-0.10")` | Update message/check to feature-detect `vim.treesitter.get_captures` or keep 0.10 gate | Cosmetic |
| `lua/beast/libs/treesitter/init.lua:151-180` | `pcall(vim.treesitter.start/stop)` restart loop after query install; sets `foldexpr=v:lua.vim.treesitter.foldexpr()` | No API change. Benefit from #42680/#43012 (fewer leaked parsers/callbacks on stop/start cycles) and #41021/#42301 fold fixes | Free win |
| `lua/beast/libs/treesitter/parsers.lua:184` (`diff`) | pinned tree-sitter-diff rev 2520c3f, installed by lib | 0.13 bundles `diff` (v0.2.0, with queries from #40866). Lib's `has_parser` will see the bundled one; `ensure_queries` still overlays richer queries. Decide whether to keep pin | Overlap |
| `parsers.lua:114` (`vimdoc`) | installed via lib | `:helptags` now requires vimdoc parser: keep it in `ensure_installed`/always installed, else `:helptags` (e.g. packer/plugin doc generation) fails. Verify | Dependency |
| `lua/beast/libs/treesitter/indent.lua` | custom indentexpr using its own query captures (`get_captures` local fn, unrelated to the API) | None | None |
| `lua/beast/libs/treesitter/context/*` | own query on parser trees | None expected; check no use of `register_cbs` (grep: none) | None |
| `lua/beast/libs/indent/scope/treesitter.lua`, `breadcrumb/symbols/treesitter.lua` | `get_node`, `get_parser(bufnr, lang, {error=false})`, `get_node_text` | None; non-deprecated APIs | None |
| `lua/beast/libs/statuscolumn/*` | foldexpr handling, virtnum blanks | 0.13 adds `v:virtnum`/`v:lnum` in click callbacks and per-row click labels (non-TS); no TS impact | None |
| `lua/beast/libs/packer/ui.lua:262` | window `conceallevel=3` | Window sets `wrap=false` (ui.lua:258), so conceal-aware 'wrap' does not apply | None |
| `lua/beast/option.lua:74` | global `conceallevel=0` | Conceal changes (markdown backslash conceal, `@noconceal`) are invisible globally; only matter in windows that set conceallevel>0 | None |
| Visual maps `an`/`in`/`]n`/`[n`/`]N`/`[N` | grep finds no BeastVim mapping of these in `lua/` | New defaults appear. Registered via packer.lazy would be needed only to override. Check `lua/beast/libs/key/vim_builtins.lua` vocabulary and which-key-style hint lib so `an`/`in` are not shown as unknown | Opportunity |
| Textobjects / incremental selection | none implemented in repo (no nvim-treesitter-textobjects equivalent) | Provided natively now | Opportunity |
| `finder/ui/diff.lua:134`, `git/preview.lua:278` | `query.get(lang,"highlights")`, `get_string_parser`, `treesitter.start` for diff previews | `diff` parser bundled makes `diff` filetype highlighting available out of the box (git preview) | Opportunity |

## Migration / adoption plan
1. Autopairs: in `skip.lua` pick the function once at load:
   `local get_caps = vim.treesitter.get_captures or function(b, p) return vim.treesitter.get_captures_at_pos(b, p[1], p[2]) end` and call `get_caps(0, { row, col })`. Verify: `make test` autopairs specs pass on 0.12.6 and on nightly, no `vim.deprecate` message on nightly (`:checkhealth vim.deprecated`).
2. Update autopairs health message (`health.lua:16`). Verify `:checkhealth beast.libs.autopairs`.
3. Verify `vimdoc` always installed: nightly, `:helptags ALL` on a plugin doc dir with the lib's parser removed vs present. Verify no E152/parser error.
4. Decide on `diff`: with nightly, `:echo nvim_get_runtime_file('parser/diff.*', v:true)` and run `:checkhealth beast.libs.treesitter`; if bundled parser suffices, drop the pin from `parsers.lua` once 0.13 is the minimum (keep until then for 0.12).
5. Incremental selection: try defaults (`van`, `an`, `in`, `]n`) in lua/markdown buffers. Optional: add which-key-hint labels through packer.lazy keys, not lib config. Verify no clash with `key/hint` operator-pending feed logic (`hint/init.lua:208,369` feed `in` flags only, unrelated to the `in` textobject text).
6. Run perf: `./scripts/bench-ux.sh all` with markdown-with-codeblocks fixture on 0.12.6 vs nightly to confirm the injection speedup; `scripts/bench-*.lua` components. Verify no regression in `scripts/bench-startup.sh`.
7. Visual check of any markdown float with wrap on and conceallevel>0 (packer UI has wrap off).
8. Feature detection for 0.12 compat: `vim.treesitter.get_captures ~= nil`, `vim.fn.has('nvim-0.13') == 1`.

## Risks and open questions
- `register_cbs` unregister and parser-release PRs (#42680, #43012) landed in the last 5 weeks; fold/highlight stop-start loops in `treesitter/init.lua` should be soak-tested (open/close many buffers, reinstall query files).
- `get_captures` returns `{}` unless the buffer has an active `TSHighlighter`; same as before but make sure autopairs `skip_ts` is only expected to work with `vim.treesitter.start()` (health already says so).
- `get_captures` now parses the requested range per keystroke; in autopairs on every char typed. Measure latency on a large injection-heavy markdown buffer (UNVERIFIED cost).
- New default `in`/`an` Visual maps may shadow user/ plugin maps with same lhs; none found in repo.
- Conceal-aware 'wrap' still receiving fixes (#42642); not supported for `:syn` conceal, matchadd, ephemeral conceal.
- Unlocated PR numbers: injection perf, markdown escape conceal, `:helptags` vimdoc. Do not cite until confirmed.
