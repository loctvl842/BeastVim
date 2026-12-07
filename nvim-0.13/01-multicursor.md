# Multicursor (|multicursor|, |mcursor-api|)

## TL;DR
- 0.13 adds native multiple cursors: `Q` / `<C-LeftMouse>` toggle, `zq{motion}` place at all targets, `q=` / `'follow'` follow-mode, `CTRL-L` clear, `gQ` restore, `]C`/`[C`, `g CTRL-A` counter. Semantic replay (`CmdAtom`-based), not a macro; undo is atomic.
- Breaking: `Q` (was Ex-mode-ish "replay last recorded register") now toggles a cursor. BeastVim has NO `Q` mapping, so nothing breaks; only muscle memory. Real conflict: BeastVim maps `<C-l>` to `<C-w>l`, shadowing the new `CTRL-L` clear-cursors default.
- Action: adopt as a headline 0.13 feature. Add 4-6 keymaps via packer.lazy, a statusline cursor-count component, and fix the `<C-l>` clash. No lib rewrite needed. No compat shim recommended (see "Q shim question").
- Priority P1 (feature the user loves, zero breakage). Effort S (keymaps + one component), M if we add a `libs/multicursor` wrapper.
- Caveat: nvim 0.12.6 is installed locally, so every behavior below is from upstream docs/source, not from running it. Needs an E2E pass on 0.13 nightly.

## Upstream status
- Umbrella: PR #41587 "feat(multicursor): MC HAMMER" merged 2026-09-01 (fixes #7257, #21334, #37109). Followed by ~40 merged fixes/features through Nov 2026.
- Feature PRs (merged): #42052 jump vs motion; #42071 gQ restores primary position; #42095 `'follow'` option; #42148 `zq` operator + cursor-local marks; #42267 `]C` `[C` after clearing; #42054 `cgn`; #41935 colored extra cursors via Kitty protocol shapes 30/40; #41900 `MCursor` links to `CurSearch`; #42289 `v:cascading`.
- API change: #42156 "refactor(multicursor)!: drop nvim_mcursor" (merged 2026-09-30). There is NO `nvim_mcursor_*` and NO public `vim.multicursor` module. The only public API is extmarks in namespace `nvim.multicursor`, the `CmdAtom` event and `v:cascading`. `runtime/lua/vim/_core/mcursor.lua` is internal (`M.active()`, `M.jump`, `M.restore`, `M.number`) and not for plugin use.
- Recent merged fixes (Nov 2026): #42935 mapping that places cursors self-cascades; #42934/#42944 insert-mode Lua/autocmd edits + preview on ESC; #42907 `o` after `gv`; #43036 news note on restoring old `v_Q`.
- Still open: #42639 (`zq{backward search}` direction), #41818 (render cursors above search/visual highlight), #42040 (feat(redo)!: dot-repeat input payload of 'opfunc'/:omap, touches repeat semantics). Expect more cursor fixes in 0.13.x. Stability: not flagged experimental in docs, but churn is high. Treat as "usable, rough edges".
- Docs location: NOT `multicursor.txt`. Section lives in `runtime/doc/repeat.txt` (tags `*mcursor*` `*multicursor*` `*Q*` `*zq*` `*q=*` `*mcursor-api*`). Also `options.txt` `'follow'` (buffer-local boolean), `vvars.txt` `v:cascading`, `autocmd.txt` `CmdAtom`, `motion.txt` (`:marks nvim.multicursor`), `news.txt` L151 and L310.

## What it is
Extra cursors replay actions "semantically" at each cursor as you type.
- Replays: Normal commands, mappings, macros (`@`), Insert-mode edits (live mirror), Visual sequences (`viweex` re-selects per cursor).
- Undo `u` reverts all cursors at once. Registers are cursor-local, yanks joined (linewise) at session end. Marks `'<` `'>` `'[` `']` `'.` `'^` cursor-local. Folds ignored during replay.
- Cursors are per-buffer, cascade only while their buffer is current. CTRL-C interrupts cascade.
- Display: `hl-MCursor` (default link `CurSearch`), or real terminal cursors if the host supports the Kitty multiple-cursors protocol (shape 29; auto-detected, `vim.tty.request('\027[> q')`).

Commands (from repeat.txt):
| Key | Behavior |
|---|---|
| `Q` | Toggle cursor at current position; disables 'follow'. `1Q` force add, `2Q` force remove |
| `{Visual}Q` | cursor on each selected line at cursor column (= `{Visual}zqj`), enables 'follow' |
| `<C-LeftMouse>` | toggle cursor at click, primary and window unchanged; no-op in Insert |
| `zq{motion}` | cursor at every target of motion from here to EOF; `zqgn`/`zq*`/`zqn` = every match (wraps per 'wrapscan'); sets per-cursor `gv` area; e.g. `zq*gvc` change every match |
| `{Visual}zq{motion}` | same, limited to selection; blockwise acts per line |
| `q=` | toggle `'follow'` (cursor-relative motions replay per cursor, merged on collision); `1q=` on, `2q=` off |
| `CTRL-L` | clear cursors in buffer (`CTRL-L-default`, listed in vim_diff.txt L151) |
| `gQ` | restore previous cursors + primary position (no-op during session) |
| `]C` `[C` | jump to next/prev cursor; after clear, to previous session's cursors, exclusive motion (`d]C`) |
| `g CTRL-A` | during session, insert ascending number at each cursor (count = start) |

Not allowed while recording/executing a macro: `Q`, `zq`, `gQ`. `zq` does not support text objects or Lua/`<Cmd>`/`:` mappings (except `<expr>`).

API (mcursor-api), all from docs:
```lua
local ns = vim.api.nvim_create_namespace('nvim.multicursor')
-- add a cursor = set an extmark; remove = delete it; query = get_extmarks
vim.api.nvim_buf_set_extmark(0, ns, row, col, {})
vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})
vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)          -- clear (documented)
for _, m in ipairs(vim.fn.matchbufline('%', [[pattern]], 1, '$')) do
  vim.api.nvim_buf_set_extmark(0, ns, m.lnum - 1, m.byteidx, {})
end
-- "follow once": CmdAtom autocmd, ev.data.lhs identifies the mapping
vim.api.nvim_create_autocmd('CmdAtom', { callback = function(ev) ... return true end })
-- v:cascading is true while a cascade replays (discouraged to branch on)
```
Active check (public way): `#vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {limit=1}) > 0`. Ex recipes: `:g/pat/normal! nQ`, `:cdo normal! Q`, `zq]\`` (every named mark).

Limitations worth knowing (docs): Insert-mode edits by `<Cmd>`/Lua/API/autocmd do not cascade (primary text mirrored as-is); completion mirroring pauses in some layouts; same-line cursors may shift on column-shifting edits; `g-`/`g+`/`:earlier` clear cursors; `:edit!`/'autoread' reload clears cursors; "a mapping or function that does not re-read its input will not cascade correctly".

## Impact on BeastVim
Verified by grep of `lua/`: no multicursor plugin, no `Q`/`zq`/`gQ`/`q=`/`]C`/`[C` mappings, no `<C-LeftMouse>`, no `reg_recorded`, no CmdAtom, no `vim.snippet`. `mouse = "a"` is set (`lua/beast/option.lua:82`).

| File / lib | Current code | What changes | Type |
|---|---|---|---|
| `lua/beast/libs/key/builtin.lua:12` | `<C-l>` -> `<C-w>l` (remap) in Normal | Shadows default `CTRL-L` = clear multicursors. Cursors can then only be cleared via `<Esc>`-style custom map, `:lua` or the `;` map. Must decide a clear key | Breaking-ish (functional conflict) |
| `lua/beast/libs/key/builtin.lua:~46` | `;` -> `:noh<CR>` | Natural place to also clear cursors (see design) | Opportunity |
| `lua/beast/libs/key/vim_builtins.lua:185` | `q` labelled "+record macro" | Add labels for `Q`, `zq`, `gQ`, `q=`, `]C`, `[C`, `g<C-a>` so the key popup describes them | Opportunity |
| `lua/beast/init.lua:~282` (packer.lazy keys style) | e.g. git `]c` `[c` keys | Template for new multicursor keys (project rule: keys via packer.lazy, not lib config). `]C`/`[C` do not clash with git `]c`/`[c` (case differs) but sit adjacent; document | Opportunity |
| `lua/beast/libs/statusline/components/macro.lua` | REC pill via `RecordingEnter/Leave` | Template for a new `multicursor.lua` component (count pill). No update event exists for cursors; see statusline section | Opportunity |
| `lua/beast/libs/statusline/components/search_count.lua`, `libs/searchcount/init.lua` | Debounced cache, refresh on CursorMoved/TextChanged, `vim.on_key` for ESC | Neutral: `zqgn`/`zq*` use search state. Cascades do not fire CmdAtom/typed keys, but text/cursor events still fire, so pill stays current. UNVERIFIED perf with 100s of cursors (each cascaded edit triggers TextChanged) | Watch |
| `lua/beast/libs/autopairs/{keymap,actions}.lua` | Insert `<expr>` mappings built from `getline`/`nvim_win_get_cursor` | Insert-mode is live-mirrored: the primary's resulting text is replayed, so pairs typed at primary should appear at all cursors. Per docs mappings "must re-read input"; `<expr>` is supported. Skip logic (`skip.lua`) evaluates only at primary, so a cursor in a different context (e.g. before a closing quote) may get a different result than a native replay would. UNVERIFIED, E2E needed | Risk |
| `lua/beast/libs/autopairs` cmdline/terminal modes | `c`/`t` mappings | Not affected (cursors are buffer-only) | None |
| `lua/beast/libs/explorer`, `finder`, `select`, `input`, `confirm`, `view` buffers | Own scratch buffers, buffer-local `q`/`<C-l>`/`<C-h>` maps, `nowait` | Cursors are per-buffer; `Q`/`zq` would work in explorer buffers, which is meaningless and harmful (cascading `dd`-style actions in a tree buffer). Finder input buffer is a prompt where insert mirrored edits would be wrong. Consider no-op'ing `Q`/`zq`/`<C-LeftMouse>` in these ft/buftypes (buffer-local `<Nop>`), or accept as user-driven | Opportunity / cleanup |
| `lua/beast/libs/lsp`, `lsp.buf.rename` (`init.lua:531`) | LSP rename via server | No interaction. Rename is workspace-wide, multicursor is buffer-local. Complementary: multicursor for local multi-edit, rename for symbol semantics. `zq*` on identifier then `c` is a no-LSP fallback | None |
| Snippets | no `vim.snippet` usage in `lua/` | Stock snippet expansion is a `<Cmd>`/Lua edit in insert mode = does NOT cascade. Do not expand snippets with live cursors. Completion (blink) with multicursor: documented partial limitation | Limitation |
| `lua/beast/libs/git` (extmarks, hunks) | Own extmark namespaces, `]c`/`[c` | No namespace overlap. Git signs rendering unaffected. `]C`/`[C` visual-adjacent keys, fine | None |
| `lua/beast/libs/scroll` (smooth scroll) | Own scroll engine, mouse-wheel passthrough | Absolute scrolls not replayed in follow mode (docs). Likely fine. `<C-d>/<C-u>` animated scroll with follow mode UNVERIFIED | Watch |
| `lua/beast/libs/session` | Session save/restore | Cursors are extmarks, not persisted; session restore will not bring them back. `gQ` is in-memory only | Info |
| undo | Stock `u` | Atomic across cursors per docs; `g-`/`g+`/`:earlier` clear all cursors. If BeastVim has an undotree/undo lib, time-travel clears cursors (grep found no such lib) | Info |

## Keymap design (proposal)
Principle: keep upstream defaults (`Q`, `<C-LeftMouse>`, `zq`, `q=`, `gQ`, `]C`, `[C`) untouched so docs/muscle memory transfer; only add what is missing, and resolve the `<C-l>` clash. All keys via `packer.lazy` keys, group "Multicursor" (matches the `group = "Git"` pattern). Because these are builtin keys, no `keys` entries are strictly needed for function; entries are only for the which-key-style popup labels (`vim_builtins.lua`, add entries with `desc`, same file/pattern as `q` at L185).

1. Clear: the default `CTRL-L` cannot work while `<C-l>` is `<C-w>l`. Options:
   - A (recommended): extend `;` (already "Clear search highlight", `builtin.lua`) to also clear cursors in the current buffer: `;` -> `:noh<CR>` plus `vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)`. One "reset the screen" key, one hand position, and `gQ` recovers an accidental clear.
   - B: `<Esc>` in Normal clears cursors when a session is active (check extmark count, else fall through). Most ergonomic (Esc-to-exit is what VSCode/helix users expect) but risks interfering with Esc handlers in searchcount (`vim.on_key` ESC hook) and floats. Use `<expr>` mapping returning `<Esc>` fallthrough.
   - C: keep `<C-l>` window nav and add `<leader>mc` clear. Weakest (extra chord for a hot action).
   Note: removing the stock `CTRL-L` redraw/nohl is already BeastVim's status quo, so no loss.
2. Add-next-match (VSCode `Ctrl-D` / vim-visual-multi `C-n` style) is NOT provided natively. Cheapest equivalent using upstream pieces: `*` on a word then `Q` repeatedly with `n`: `Q` places cursor, `n` moves. A single key `<C-n>` in Normal/Visual: place cursor at current match then `n`. Proposed mapping (Lua, `Q` + `n`): `n` mode `<C-n>`: `1Q` (force add) then `*`-style search of word under cursor if no search active, then jump to next match. Needs a small function; 10-15 lines. Do this in `libs/key` or a tiny `libs/multicursor` helper, not inline.
3. Select-all-matches: `<leader>ma` (Normal/Visual) -> `zq*` for word under cursor (Normal), `zqgn` after `/` search. Pure wrappers around `zq`. Leave `zq*` raw too. For the word under cursor in Normal mode, `zq*` starts from the cursor to EOF, so combine with `gg` (`:normal! ggzq*`) to cover the whole buffer; docs state "from current position until EOF" so this matters. UNVERIFIED: whether the `*` target includes the word at cursor.
4. Add cursor on line above/below (IDE-style): `<C-Up>`/`<C-Down>` are currently resize maps (`builtin.lua`), so use `<A-S-j>/<A-S-k>`? Those are move-line. Avoid; use `]C`-style: `Q` then `j` with follow mode (`q=` then `j`) is the native idiom; only add `<leader>mj`/`<leader>mk` if the user wants them. Recommend no extra keys here.
5. Mouse: `<C-LeftMouse>` is default. On macOS terminals `Ctrl+Click` is often "right click" (context menu in Terminal.app/iTerm2/wezterm default). UNVERIFIED which of the user's terminals intercepts it; wezterm config may need `mouse_bindings` for CTRL+Down to pass through, or alias `<A-LeftMouse>` (in wezterm Alt-click forwards). Proposal: add `<M-LeftMouse>` -> `<C-LeftMouse>` remap if Ctrl-click is eaten.
6. Follow mode toggle `q=` as is. Statusline pill shows "FOLLOW" when `vim.bo.follow`.
7. Counter: `g<C-a>` default; label it.
8. Reserved/unchanged: `]C` `[C` rotate. Add label "next/prev cursor".
9. Visual: `Q` in x-mode places cursors per line at cursor column (+ follow). Good replacement for `<C-v>` block `I`/`A` workflows; keep.

## Statusline cursor count
- No event fires when cursors change (no `MCursor*` autocmd; only `CmdAtom`, deferred, user-input only, and cascade does not emit it). So the component must pull, not push.
- Plan: new `lua/beast/libs/statusline/components/multicursor.lua`, `scope = "buffer"`? (check `ComponentSpec` for allowed scopes), provider counts `nvim_buf_get_extmarks(ctx.bufnr, ns, 0, -1, {})` (cheap, extmark-tree range query; for a few hundred cursors fine) plus the primary: text `" 7 MC "` and a `FOLLOW` suffix if `vim.bo[ctx.bufnr].follow`. Return `{}` when none (zero cost: `{limit=1}` first).
- Refresh trigger: use `update = { "CmdAtom", "ModeChanged", "CursorMoved", "TextChanged" }` if statusline `update` accepts arbitrary events (macro.lua uses `RecordingEnter/Leave` that way). CmdAtom is deferred and fires after `Q`/`CTRL-L` typed input, which is exactly when the count changes. Guard against a missing event name on 0.12 (autocmd creation errors on unknown event `CmdAtom`); gate with `vim.fn.exists('##CmdAtom') == 1`.
- Alternative: no new lib state at all, piggyback on mode component color (ModeChanged) - not recommended, count is the useful part.
- searchcount pill co-exists; maybe hide it when cursors active? Not necessary.

## Migration / adoption plan
1. Install nightly, run `NVIM_APPNAME=BeastVim nvim` and E2E `Q`, `zqgn`, `q=`, `<C-LeftMouse>` in a scratch buffer. Check: Q toggles, `:marks nvim.multicursor` lists cursors, undo is atomic.
2. Resolve `<C-l>` conflict (design item 1A). Verify: with cursors present, `;` clears them and `gQ` brings them back; `<C-l>` still moves windows.
3. Add labels in `lua/beast/libs/key/vim_builtins.lua` for Q, zq, gQ, q=, ]C, [C, g<C-a>, `v_Q`. Verify: key popup shows them (check popup behavior with `q` prefix group "+record macro": `q=` is a child of that group, so add `{ "q=", "toggle follow mode", mode = NORMAL }`).
4. Add statusline component (count + FOLLOW) guarded by `has('nvim-0.13')` and `exists('##CmdAtom')`. Verify: 0.12 starts with no errors (no `CmdAtom` autocmd creation), 0.13 shows count after `Q`.
5. E2E insert mode: type with autopairs (`(`, `"`, `<BS>`, `<CR>`) at 3 cursors on different lines and in different contexts (before `)`, in empty line, inside string). Verify all cursors match what the primary got; if pairs diverge, add `v:cascading` special-casing in `autopairs/skip.lua` (docs say discouraged but allowed) or, preferably, temporarily disable autopairs when cursors exist (buffer-extmark check in the `<expr>` mapping returns raw key).
6. E2E with completion (blink), snippet expansion, LSP code action while cursors exist. Document that snippets do not cascade.
7. Terminal check: the user's terminal protocol support (wezterm: UNVERIFIED supports Kitty multiple-cursors protocol; kitty itself does). If unsupported, `MCursor` highlight fallback (colors via `CurSearch` link; BeastVim colorscheme in `plugins/colorscheme.lua` should define `MCursor` explicitly for consistent contrast; check `libs/statusline/hlgroup` conventions).
8. Make `Q`/`zq`/`<C-LeftMouse>` inert in float/UI buffers (explorer, finder, select, input, confirm, view). Check ft list then buffer-local `<Nop>` in each lib's buffer setup (they already do buffer-local keymaps; follow their pattern, no duplication: one shared helper, e.g. in `libs/key`).
9. Run `make test` and benches (`scripts/bench-ux.sh`) once with 50 cursors to see key-to-paint regressions; searchcount/statusline hooks are the likely cost.
10. Docs: add a short section in `docs/` (not CHANGELOG) and codemap entry via `update-codemap`.

## `Q` compat shim question
News (L151-163) gives a restore snippet: `Q` -> `@<reg_recorded>`, and Visual `Q` -> `:normal! @<reg>`.
- BeastVim has no existing `Q` mapping, no `reg_recorded` usage, and the global instruction set shows no use of "replay last macro" (the user's macro workflow, if any, uses `@q`/`@@`). So a shim is NOT needed for breakage.
- Recommendation: do not add a shim. Take the new `Q`. If the user does miss replay-last-macro, provide it on a leader key (`<leader>m.` -> `@<reg_recorded>`; keep `@@`, `@:` as is) rather than shadowing a headline feature.
- Decision for the user: confirm they do not rely on old `Q` (vim's `gQ`-ish Ex mode is unrelated and stays on `gQ`... NOTE: in 0.13 `gQ` is repurposed as "restore multicursors"; old `gQ` (Ex-mode) is gone, nothing in `lua/` uses it).
- Watch: `Q`/`zq`/`gQ` error while recording a macro (docs). With the REC pill present, this is visible.

## Risks and open questions
- Not run locally (0.12.6 only): all behavior is from upstream docs/source at master 3811b8440 and `news.txt`. Verify on nightly.
- Churn: ~40 multicursor fixes in 3 months, open PRs #42639 #41818 #42040. Pin an E2E smoke test; expect 0.13.x patch fixes. #42040 (`feat(redo)!`) could alter dot-repeat semantics that interact with cursors; re-check `.` behavior before release.
- `nvim_mcursor` API was removed (#42156). Do not write plugin code against it or against `vim._core.mcursor`; only the `nvim.multicursor` extmark namespace, `CmdAtom`, and `v:cascading` are public. Extmark namespace name is documented contract, so a thin `libs/multicursor` wrapper (add/clear/count/active) is safe, but only add it if 2+ call sites need it (project rule: no abstractions for single use). Currently statusline + clear map = 2 sites, borderline; a shared `active_count(buf)` helper in one place avoids duplicating the namespace lookup.
- Autopairs, snippets, blink completion interplay is the main functional risk (insert-mode Lua/API edits don't cascade). Autopairs `<expr>` mappings return keys, which does cascade; but state-dependent decisions (skip over closer) are decided once at primary.
- Terminal: Ctrl-click may be consumed by terminal; wezterm Kitty-protocol support unverified.
- Performance with hundreds of cursors on BeastVim's per-keystroke hooks (searchcount `on_key`, `CursorMoved` debounce, git, indent, scroll decoration providers): needs bench. `lib/indent`, `scroll` decoration providers run per redraw anyway.
- Config check: `'follow'` is buffer-local, so `vim.bo.follow` works for the statusline; `q=` message removed (#41599) so there is no feedback unless the pill exists. Another argument for the pill.
- Session/restore and `:edit!`/autoread clear cursors silently (limitation).
- Decision needed from user: (a) clear key (`;` vs `<Esc>` vs `<leader>`), (b) wanted "add next match" key (`<C-n>`?), (c) shim or no shim for `Q`, (d) inert `Q` in UI buffers.
