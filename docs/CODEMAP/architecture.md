<!-- Generated: 2027-01-01 | Files scanned: 395 | Token estimate: ~3380 -->

# Architecture

## Entry Point

```
init.lua → require("beast").setup()
```

## Module Tree

```
lua/beast/
├── init.lua              ← top-level setup; registers globals + wires every
│                           lib through packer.lazy()
├── option.lua            ← vim options
├── icon.lua              ← icon definitions (Beast.Icon)
├── visibility.lua        ← global hidden/gitignored state; fires User
│                           BeastVisibilityChanged on toggle (consumed by
│                           explorer, finder, tabline)
├── command.lua           ← core: the one `:Beast <lib> <action>` command; `register(lib, spec)` from a lib's own setup, completion, load-on-demand for lazy libs
├── profile.lua           ← lightweight profiler (per-fn count/total/self stats)
├── log/                  ← core, not a lib: `Log` global, set up FIRST in beast.setup. Shared beast.log
│   │                       (UTC, pid, per-lib levels), BEAST_LOG, async gzip rotation, :Beast log
│   ├── init.lua          ← setup, get(name), set_level(name|"*", lvl), enabled(logger, lvl), names(), is_disabled()
│   ├── config.lua        ← defaults, BEAST_LOG parsing, level_for(name); read-only proxy
│   ├── format.lua        ← per-lib format_func: every entry written whole via one uv.fs_write (O_APPEND); spam control per call site
│   ├── rotate.lua        ← deferred: lock dir, prune, copy-then-truncate beast.log -> beast.log-1, async gzip, archives()
│   ├── cmd.lua           ← :Beast log (filters lib/level=/pid=, archives, set), completion; lazy
│   ├── highlight.lua     ← spans(line) + decoration provider for filetype "beastlog" (on the first such buffer)
│   ├── highlights.lua    ← BeastLog* groups (palette tiers); in hl_reload.highlight_modules
│   └── health.lua        ← :checkhealth beast.log
│   Level order: runtime > BEAST_LOG lib > BEAST_LOG * > levels[lib] > level. DEVELOPMENT.md "Logging message convention".
├── hl_reload.lua         ← M.highlight_modules registry + apply_highlights /
│                           reload_highlights + ColorScheme autocmd dispatcher
├── theme/
│   ├── init.lua          ← Theme.get / Theme.refresh / Theme.kind() ("beastvim"|"nvim"|"plugin")
│   ├── palette.lua       ← Beast.Theme.Palette defaults + from_groups / extract helpers
│   ├── sources/          ← per-kind palette extraction; first match wins, plugin is fallback
│   │   ├── init.lua      ← ordered list + detect() by vim.g.colors_name
│   │   ├── beastvim.lua  ← repo `colors/*` (palette in BeastVim* carrier groups)
│   │   ├── nvim.lua      ← $VIMRUNTIME/colors (NvimDark*/NvimLight* named colors)
│   │   └── plugin.lua    ← third-party schemes (samples well-known groups)
│   ├── highlights.lua    ← BeastTheme* base groups (skipped for plugin schemes)
│   └── blink.lua         ← blink.cmp highlight overrides (skipped for plugin schemes)
├── util/
│   ├── init.lua          ← Util.wo, Util.mod, Util.hrtime, find_normal_win, ...
│   ├── colors.lua        ← Util.colors.{set_hl, blend, lighten, inspect}
│   ├── debounce.lua      ← Util.debounce / Beast.Util.Debouncer
│   ├── gitdir.lua        ← Util.gitdir.find(dir) → {root, git_dir} (follows the `gitdir:` file of worktrees and submodules); Util.gitdir.watch(git_dir, fn(name)) → unsubscribe (one shared fs_event per git dir, `*.lock` filtered)
│   ├── lsp.lua           ← copy of nvim-lspconfig util (root_pattern, path helpers)
│   └── root.lua          ← project root detection (lang, lsp, markers, file, cwd), cache cleared by setup(); setup() also gives every file buffer its root as `:bcd`
├── libs/
│   ├── _meta.lua         ← ---@meta-only: Beast.Lib.Meta type contract
│   ├── view/             ← Beast.View instance + Beast.View.Module
│   │   ├── init.lua      ← View(buf, win), View:extend(init)
│   │   ├── buf.lua       ← View.buf.new / View.buf.delete
│   │   └── win.lua       ← View.win.wo / View.win.find_normal()
│   ├── animate.lua       ← shared animation engine (pure math, M.tween)
│   ├── autopairs/        ← native insert-mode autopairs (no plugin)
│   ├── breadcrumb/       ← winbar breadcrumb (filepath + symbol trail from LSP or treesitter)
│   ├── confirm/          ← vim.fn.confirm drop-in (lazy via module trigger)
│   ├── explorer/         ← file explorer (split panel + sticky headers + git)
│   ├── finder/           ← fuzzy finder (files, buffers, grep, help, …)
│   ├── git/              ← native git signs / preview (word-level emphasis) / stage / blame / conflicts
│   ├── image/            ← terminal inline-image protocol helpers + viewer
│   ├── indent/           ← indent guides + scope (decoration provider)
│   ├── input/            ← vim.ui.input replacement (cursor-anchored / centered)
│   ├── key/              ← keybinding registry, cheatsheet, press-and-wait hint
│   ├── lsp/              ← Lsp.register / capabilities / on_attach dispatcher
│   ├── markdown/         ← draws markdown files in normal mode (extmarks, no plugin)
│   ├── mason/            ← Mason.bin / Mason.ensure_package (install helper)
│   ├── notify/           ← floating notification stack
│   ├── packer/           ← plugin loader + packer.lazy() (event/keys/
│   │                       filetype/module/cmd/path triggers)
│   ├── review/           ← inline diff review of changes proposed by Claude Code (IDE WS server)
│   ├── scroll/           ← smooth viewport scrolling
│   ├── messages/         ← ui2 message UI + toast routing for errors/warnings
│   ├── searchcount/      ← search match counter (eol label + statusline pill + toasts)
│   ├── select/           ← vim.ui.select replacement (themed search-filter picker)
│   ├── session/          ← save/restore session per project dir + git branch
│   ├── starter/          ← native intro screen extensions (key hint rows)
│   ├── statuscolumn/     ← native %! statuscolumn
│   ├── statusline/       ← native %! statusline + per-lib health.lua
│   ├── tabline/          ← native %! tabline
│   ├── toast/            ← toast notification stack
│   ├── treesitter/       ← parser install + scope queries
│   └── window/           ← auto-width + maximize/restore splits
└── plugins/
    ├── init.lua           ← plugin spec imports
    ├── coding.lua         ← coding plugin specs (e.g. supermaven)
    ├── colorscheme.lua    ← colorscheme plugin spec
    ├── development.lua    ← dev-only plugin specs
    └── lang.lua           ← BeastVim/<Lang> language plugin specs (lua_ls, typescript, ...)
```

## Globals Registered at Setup

| Global | Module | Purpose |
|--------|--------|---------|
| `Util` | beast.util | Window opts, scratch buf, colors, `mod()` fast loader |
| `Theme` | beast.theme | Theme palette (accent1…, dimmed1…); replaces old `Palette` |
| `Key` | beast.libs.key | Keymap registration + viewer |
| `View` | beast.libs.view | View instance constructor + `.buf`/`.win` submodules |
| `Git` | beast.libs.git | Remote providers: `providers()`, `has_provider(name)`, `remote(provider)` (module only; `setup` stays lazy) |
| `Icon` | beast.icon | Icon lookup |
| `Treesitter` | beast.libs.treesitter | `ensure_parser` for `BeastVim/<Lang>` extensions (module only; `setup`/`enable` stay lazy) |
| `Mason` | beast.libs.mason | `bin` / `ensure_package` for `BeastVim/<Lang>` extensions |
| `Log` | beast.log | Shared log file: `Log.get(lib)` loggers, `:Beast log` (set up first, before notify/toast, so every lib can log) |
| `Toast` | beast.libs.toast | Toast notifications (registered eagerly in setup) |
| `Bigfile` | beast.libs.bigfile | `is(buf)` / `disabled(buf, feature)`: big-file verdict libs consult (set up eagerly, after Toast) |
| `Lsp` | beast.libs.lsp | LSP infra: register, capabilities, on_attach |
| `gh` | (closure) | `gh("user/repo") → "https://github.com/user/repo"` for plugin specs |

Note: legacy `Buffer` global removed — use `View.buf.delete` instead.

## Setup Flow

```
beast.setup(opts)
  0.  Log.setup(cfg.log) - FIRST (_G.Log set; no guard: a module loaded before it fails on nil Log)
  1.  require beast.libs.packer + beast.option + beast.visibility.setup()
  2.  Register globals: Util, Theme, Key, View, Icon, Treesitter, Mason
        (Util.mod loads the file only; Treesitter/Mason setup stay lazy)
  3.  packer.lazy("beast.theme", VimEnter+defer) → Theme.setup() +
        hl_reload.setup() + Theme.refresh() + reload_highlights()
  4.  notify.setup(cfg.notify) + toast.setup(cfg.toast) — EAGER (_G.Toast set)
  4a. Bigfile.setup(cfg.bigfile) - EAGER (`nvim file` fires FileType before any deferred trigger)
  4b. messages.setup(cfg.messages) - EAGER (ui2 + toast routing; messages
        must never prompt, even at startup)
  5.  packer.lazy confirm (module trigger: beast.libs.confirm)
  6.  image.viewer.setup(cfg.image) — EAGER (terminal inline-image support)
  6b. input.setup() — EAGER (monkey-patches vim.ui.input directly; no
        require() call site exists to hang packer.lazy's module trigger off,
        since Neovim/LSP call the global vim.ui.input themselves)
  6c. select.setup() - EAGER (same rationale, for vim.ui.select)
  6d. confirm.setup() - EAGER
  7.  packer.lazy statusline (VimEnter+defer) - components registry
  7b. packer.lazy searchcount (VimEnter+defer) - redraw hooks only
  8.  packer.lazy breadcrumb (BufWinEnter/BufWritePost+defer)
  8b. packer.lazy review (cmd: Review; keys: <leader>r{a,r,A,R}, ]r/[r;
        VimEnter+defer only when cfg.review.enabled)
  9.  packer.lazy session (VimEnter+defer) - registers VimLeavePre autosave;
        a second spec adds <leader>s (once) when a saved session exists
  10. packer.lazy tabline / statuscolumn (BufWinEnter/BufWritePost+defer)
  11. packer.lazy git (BufReadPost+defer) - ]c/[c/<leader>g* keymaps
  12. packer.lazy explorer (VimEnter+defer when argv is a dir + <leader>e +
        module trigger - session.load() calls explorer.open() directly)
  13. packer.lazy indent (BufReadPost/BufWritePost+defer)
  14. packer.lazy treesitter (FileType+defer)
  15. packer.lazy finder (keys: <leader>f/b/F/h/c)
  15b. packer.lazy markdown (filetype=markdown, sync: owns conceal before
      treesitter highlights the buffer)
  16. packer.lazy scroll (BufReadPost+defer)
  17. packer.lazy window (WinNew+defer, keys: <leader>zz/<leader>z=)
  18. packer.lazy autopairs (InsertEnter/CmdlineEnter; key: <leader>up)
  19. packer.lazy key (VimEnter) - Key.setup + defaults (<leader>d/n/p/uh/ug)
  20. _G.Lsp + Lsp.setup(cfg.lsp) - EAGER (before first FileType)
        + Lsp.on_attach binds gd/gr/gD/gi (finder sources) + gl/<leader>lr/<leader>la
  21. _G.gh helper closure for plugin specs
  22. packer.setup(cfg.packer) - git-clone + lazy-load plugins
  23. starter.setup(cfg.starter) - EAGER (registers VimEnter autocmd)
```

## Lazy Lib Loading (`packer.lazy`)

Every lib above (except theme/notify/toast/messages/image/input/select/confirm
eager setup paths, plus `lsp` and `starter`)
loads via `packer.lazy(mod, opts)`. Trigger types:

| Trigger | Field | Sync? | Use case |
|---------|-------|-------|----------|
| event | `event` | per-event `defer` flag | VimEnter, InsertEnter, FileType |
| keys | `keys` | always sync | user-initiated, must load before keystroke |
| filetype | `filetype` | always sync | render-critical |
| module | `module` | always sync | direct `require("beast.libs.X")` from keymap bodies |
| cmd | `cmd` | always sync | lazy-load stub command for another plugin (a lib does not use it for its own commands: it registers them with `Command`, see `beast.command`) |
| path | `path` | always sync | load when the opened file lives under a directory/glob |

`module` was the most recent addition to the original set - closes the half-init hole where a keymap
body's `require()` could return the lib before `setup()` ran. See
`lua/beast/libs/packer/triggers/module.lua`.

## Shared Modules

```
Beast.View / Beast.View.Module (view/init.lua + buf.lua + win.lua)
  └── extended by: notify, toast, explorer, key, finder, select
                   (InputView, ListView, PreviewView, ...)

animate.lua  (M.tween primitive)
  └── used by: notify/ui.lua, toast/ui.lua, scroll, indent

Util.colors.set_hl
  └── used by: every lib with highlights.lua

Theme.get / Theme.refresh
  └── used by: statusline/hlgroup.lua, tabline/icons.lua,
               all libs' highlights.lua
```

## ColorScheme Refresh Pipeline

```
:colorscheme X
  → ColorScheme autocmd (registered by hl_reload.setup)
    → Theme.refresh()
      → M.reload_highlights()
        ├── for each module in M.highlight_modules:
        │     skip if parent lib not loaded
        │     skip overlay-only highlights (treesitter) on plugin schemes (Theme.kind())
        │     mod = Util.mod(m)               ← fast loader, bypasses package.loaded
        │     merge mod.get() into `merged`
        │     queue mod.post_apply (if defined)
        ├── apply: single nvim_set_hl batch pass
        └── post:  run queued post_apply hooks (redrawstatus, icon cache, …)
```

Each `<lib>/highlights.lua` exposes a pure `M.get(): table<string, hl>` and
optional `M.post_apply()`. See ADR-026 for the contract.

`M.highlight_modules` includes: `beast.theme.highlights`, `beast.theme.blink`,
plus `<lib>.highlights` for confirm, input, select, explorer, finder, key,
notify, packer, statusline, statuscolumn, git, breadcrumb, tabline, toast,
indent, treesitter (+ treesitter.context), lsp, review, searchcount, messages, markdown, view (shared diff groups).
Skipped for plugin schemes (gated by `Theme.kind() == "plugin"`): treesitter,
theme.highlights, theme.blink; lsp highlights branch on the same check.

Repo-root `colors/monokai-pro{,-classic,-light,-machine,-octagon,-ristretto,-spectrum}.lua`
are the "beastvim" kind: set `Normal` + 15 `BeastVim*` fg carriers read by
`theme/sources/beastvim.lua`.

## Patterns

- **State ownership**: only `init.lua` per library holds mutable state
- **Config**: readonly metatable with `setup(opts)` merge
- **Highlights**: `Beast<Lib>*` namespaced groups in `highlights.lua` (ADR-026)
- **Lib metadata**: every `lua/beast/libs/<lib>/init.lua` exposes `M.meta`
  matching `Beast.Lib.Meta` (`_meta.lua`)
- **Netrw replacement**: explorer auto-opens on directory BufEnter
- **Shared global state**: `beast.visibility` (hidden/gitignored) is read
  directly by explorer/finder/tabline and fires `User BeastVisibilityChanged`
  (`data = {key, value}`) on toggle — same one-signal-invalidation pattern as
  `BeastGitIndexChanged`/`BeastKeysChanged`/`BeastStatuslineGitChanged`/
  `BeastFinderStatusChanged` (the last is lib-owned, not global — finder is
  the sole writer, statusline's `finder_lsp` component the sole reader;
  fired both on change and on a throttled timer tick while a check is in
  flight, so the statusline's event-gated cache re-runs the spinner frame)
- **vim.notify override**: notify.setup() replaces `vim.notify`
- **Statusline / Tabline = `%!`**: native, no third-party framework (ADR-009)
- **Transient UI buffers**: `beast-*` filetype convention
- **Secure-mode safety**: deferred redraws via `vim.schedule` (avoids E12)
- **Per-lib health checks**: `:checkhealth beast.libs.<lib>`
- See AGENTS.md §§ *Shared Modules Registry*, *Type Naming*, *View Pattern*
  for the long form.
