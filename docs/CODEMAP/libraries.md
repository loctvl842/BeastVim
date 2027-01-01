<!-- Generated: 2027-01-01 | Files scanned: 395 | Token estimate: ~13964 -->

# Libraries

## explorer — File Explorer (split panel)

```
explorer/
├── init.lua       ← open/close/toggle, setup, replace_netrw
├── config.lua     ← style, width, side, icons, git, sticky, mappings
├── state.lua      ← tree, view, sticky, source_win, augroup, watchers, git_root/job/timer, mode/mode_state
├── mode.lua       ← mode registry: decorate() hook for render.build, leave() back to normal
├── search/        ← search mode (state.mode = "search"): state.tree swapped for a SearchTree
│   ├── init.lua   ← start/prompt/set_query/exit/stop; finder session, WinLeave/WinClosed end it
│   ├── tree.lua   ← SearchTree extends Tree: expand only prunes, from_matches(), positions/count
│   ├── prompt.lua ← getcharstr key loop for the top-line query
│   └── decorate.lua ← query line, count, empty row, matched letters (render hook)
├── ops.lua        ← one background fs operation at a time (vim.async task over vim.system): delayed progress Toast, cancel, quit cleanup; state.op
├── clipboard.lua  ← "+" register read/write/toggle for cross-session copy/cut/paste
├── tree.lua       ← filesystem tree with flat cache, unwatch_subtree()
├── git.lua        ← async git status engine (vim.system, porcelain v1, propagation)
├── ui.lua         ← create split window, focus_path, render, flush
├── render.lua     ← draw tree nodes to buffer (git name colors + virt_text badges)
├── watch.lua      ← fs_event watchers per expanded dir (100ms debounce) + live git: recursive tree-root watcher and a `Util.gitdir.watch` subscription on the real git dir (`index`/`HEAD`; also in worktrees and submodules) feed git.schedule_refresh
├── diagnostics.lua ← per-file/dir max severity map from DiagnosticChanged (node.diagnostic)
├── sticky.lua     ← floating ancestor headers (cursor-anchored, git colors)
├── prompt.lua     ← inline input prompt (create/rename)
├── keymaps.lua    ← mount action keymaps
├── autocmds.lua   ← BufEnter/WinClosed/WinScrolled/CursorMoved/BufWritePost/FocusGained + git refresh
├── highlights.lua ← BeastExplorer* groups (incl. Git{Added,Modified,Deleted,Untracked,Conflict,Renamed,Ignored})
└── actions/       ← one file per action
    ├── open.lua, split_open.lua, system_open.lua
    ├── create.lua, delete.lua, rename.lua   (delete/trash/paste run through ops.lua)
    ├── trash.lua, _trash_cmd.lua (OS-specific trash command resolver, awaits the process)
    ├── _remove.lua (shared by delete and trash: visual selection, background removal, buffer fallback)
    ├── set_root.lua, navigate_up.lua, show_hidden.lua
    ├── search.lua, search_exit.lua (`/` `?`; `<Esc><Esc>` cancels a running op first, else leaves search)
    ├── next_git_file.lua, prev_git_file.lua, next_diag_file.lua, prev_diag_file.lua
    │   (candidates from _git_jump.lua / _diag_jump.lua; DFS order + wrap in _jump.lua)
    ├── debug_node.lua (dump node metadata to a float)
    ├── copy_to_clipboard.lua, cut_to_clipboard.lua
    └── paste_from_clipboard.lua
```

API: `explorer.open(dir, opts)`, `explorer.close()`, `explorer.toggle(cwd)`
`opts.restore` (bool): skip the "re-root to whatever file is currently open"
heuristic — `dir` wins exactly. Used by `session.load()`'s restore path.
Config: `git = { enable = true, badges = true }` (backward-compat: `git = true/false`)
Loaded via: `packer.lazy()` on VimEnter (deferred) + `<leader>e` keymap +
`module` trigger (so `session.load()`'s direct `require()` still runs setup)

### Git Status Integration (`git.lua`)

Async `git status --porcelain=v1 --ignored` via `vim.system`. Parses output,
stamps `node.git_status` on tree nodes, propagates to parent dirs (highest-priority
child wins). Debounced refresh on BufWritePost + FocusGained + watch.lua (dir flush, tree root, git dir). Status runs with `--no-optional-locks` so it never rewrites `.git/index` (no self-trigger loop). Badges: M, A, D, U, R, C, !.

### Visibility (hidden/gitignored filtering)

`config.show_hidden` delegates to `beast.visibility.hidden` (read-only proxy,
zero call-site changes). `tree.lua:flat()` also filters `git_status.kind ==
"ignored"` unless `beast.visibility.gitignored`, and unconditionally excludes
`.git` regardless of either flag. Listed file buffers (plus their ancestor dirs)
are exempt from both filters, and the open-file set is part of the flat cache
key. `autocmds.lua` listens for `User BeastVisibilityChanged` to re-filter +
redraw live, and for `BufAdd`/`BufDelete` to redraw when the pinned set changes.

### Sticky ancestor headers (`sticky.lua`)

Floating overlay pinning ancestor directories above the visible region.
View subclass: `Beast.Explorer.StickyView : Beast.View`.
Pin rule iterates to fixed point; sets `scrolloff` to keep cursor below float.

### Cross-session clipboard (`clipboard.lua`)

`copy_to_clipboard`/`cut_to_clipboard`/`paste_from_clipboard` route through
the `"+"` register (write/clear/read/toggle) instead of pure in-process
state, so a paste in a different Neovim session sees what was marked
elsewhere. Payload: marked paths one per line + trailing `copy`/`cut`
marker line; anything else decodes to `nil` ("not ours"). `state.clipboard`
remains as a same-session render cache for the `(copy)`/`(cut)` suffix,
resynced from the register on `FocusGained` and `explorer.open()`. Falls
back to the session's own last local write when the active `g:clipboard`
provider can't honestly answer a query (SSH-without-display OSC52 case in
`option.lua`), avoiding both a stuck-empty clipboard and paste-warning spam.

---

## finder — Fuzzy Finder

```
finder/
├── init.lua       ← open(source, opts) — pre-flight gate for auto_select
│                     sources, then Session.open(); close(); setup()
├── session.lua    ← Session: the picker (windows, backdrop, keys, autocmds, picker opts) + stack of Levels;
│                     open/close_current/current, push(level)/pop() swap levels in the SAME windows (pop restores
│                     prompt, results, cursor, scroll without searching); one autocmd group per session; on_close runs last
├── level.lua      ← Level: one search (source, query, engine, prompt text, title, count, cursor, offset); start/run/reload/stop
├── chains.lua     ← the closed map of chains: one edge per row (id "from|to", key, crumb, hint(ctx), open(ctx)); files/buffers/help → live_grep, gh_pr and gl_mr → gh_pr_files (`<C-g>`) / gh_commits (`<C-t>`), gh_commits → gh_commit_files (`<C-g>`) / live_grep (`<C-f>`), gh_pr_files and gh_commit_files → live_grep, git_commits → git_commit_files → live_grep (local history, `<leader>gc`), git_branches → git_branch_files (`<C-g>`) / git_commits (`<C-t>`), git_branch_files → live_grep (local branches, `<leader>gb`), gh_issue and gl_issue → gh_issue_grep. `open` may return a function (waiting edge: a request first, see drill)
├── chain.lua      ← enabled()/from(source)/find(source,key)/keys(session) (edges after `config.chains`), drill(session,key) [push the level the edge opens; waiting edges show the spinner and are dropped on pop/close], back(session), edge(from,to) (raises for a pair not in chains.lua), validate(cfg) (raises at setup), hint_text(session)
├── host.lua       ← Host interface engines talk to (alive, render, busy, rewind, count, title, rows) + headless()
├── search.lua     ← headless file search session: Query + match pipeline through a headless host (explorer's client; no UI)
├── preflight.lua  ← run a source to completion with no picker UI (generation-
│                     guarded: a rapid re-trigger supersedes a pending check)
├── status.lua     ← "is a pre-flight check running, for what" — start()/stop(),
│                     fires User BeastFinderStatusChanged (statusline reads it)
├── config.lua     ← width, height, preview_ratio, debounce, matcher opts
├── query.lua      ← Query class: items, matched (best `limit`), total, loading, matching, filter; opts.preloaded_items
├── filter.lua     ← Filter class: pattern + cwd state; `files` (scoped grep), `ctx` (what a level needs from the one it was opened from)
├── matcher.lua    ← fuzzy matching (smartcase, scoring, positions); `run` scores in a detached `vim.async` task that sleeps 0 ms after each 1 ms of work, `close()` stops it
├── score.lua      ← scoring algorithm (bonus tables, gap penalties)
├── topk.lua       ← top-K min-heap for fast ranking
├── queue.lua      ← priority queue helper
├── format.lua     ← library of row formatters; file_row (icon, name, dim folder, `src` ranges) is shared by filename, buffers and the grep header; ratio (count label), help_tags, colorschemes, gh, gh_issue_grep_header; sources point at them
├── match_hl.lua   ← fuzzy match highlight extmarks (list + preview); maps positions through a row part's `src` range
├── action.lua     ← open(session,item) [asks source.open], open_default (url, else file), open_help/open_file/
│                     open_split/open_vsplit(win,item), copy_path(item)
├── keymaps.lua    ← one action table + per-pane binding tables (input/list/preview) + printable-char redirect
├── autocmds.lua   ← picker lifetime autocmds (BufEnter, WinEnter close, per-source `reload_on` User events)
├── render.lua     ← format items → list buffer, match highlights, debounced preview; places the cursor on `initial_text`
├── highlights.lua ← BeastFinder* groups; freeze() snapshots them into per-window namespaces (opts.freeze_colors, survives :colorscheme); swatch(hex) per-color groups
├── layout.lua     ← window layout calculations; calc(has_preview, "cards") = two separate narrow boxes
├── pipeline/
│   ├── match.lua  ← match engine: start/run/reload/abort/matches(query, host); UI-free, stale-callback guarded; query.total/matches() give the FULL match set (matched is only the best `limit`); items are taken in the source's callback (no loader task; redraws at most every 16 ms); a failed scorer is logged and Toasted
│   └── stream.lua ← stream engine (same API); opt-in per source: retain_results (old list stays until first new item), run_when_empty, count label, title refresh; drops callbacks of cancelled runs (run_id)
├── source/
│   ├── init.lua       ← lazy registry (__index → require source.<name> → normalize()); ASource contract: get + format/header/group/open/preview_highlight/reload_on (defaults filled here)
│   ├── files.lua      ← async (fd/rg/find via uv.spawn)
│   ├── buffers.lua    ← sync (getbufinfo)
│   ├── live_grep/     ← live async (rg/ug; opt-in bigram prefilter → survivor files)
│   │   ├── init.lua   ← query → prefilter survivors → parallel rg batches; cancel/limit
│   │   └── engine/    ← opt-in bigram prefilter (config.engine.enabled), used only by live_grep
│   │       ├── bigram.lua     ← FFI uint32 bitset matrix: add/query AND, load() from dump, capped 5000 cols
│   │       ├── extract.lua    ← literal-run bigram keys from rg regex (skips metachars/escapes)
│   │       ├── serialize.lua  ← binary index dump/load (header + col_for uint16 pairs + raw uint32 matrix + NUL paths)
│   │       ├── builder.lua    ← pure build routine (rg --files → read → serialize.write); runs in the child
│   │       └── index.lua      ← spawns headless builder subprocess, loads via ffi.copy, fs_event refresh, query→paths
│   ├── gh_commits.lua ← match source over `filter.ctx.pr`: the commits of a pull request (id, subject, author, age; newest first via `keep_order`), diff preview (`gh/commit_preview.lua`, per-commit cache), Enter opens the commit in a scratch buffer
│   ├── gh_commit_files.lua ← match source over `filter.ctx.commit`: the files one commit changes (rows/preview/Enter as gh_pr_files; the preview is `ui/diff.lua` drawing the file's diff); title "Commit <id> › Files Changed (N)"
│   ├── git_commits.lua ← match source: the latest 500 commits of the local repo (`git log`, newest first), or with `filter.ctx.branch` those the branch has over the default branch (its whole history on the default itself); reuses the gh commit row/preview/open
│   ├── git_commit_files.lua ← match source over `filter.ctx.commit`: the files a local commit changed (`list(filter, owner, cb)` is shared with git_branch_files); title "<id> <subject> › Files Changed (N)"
│   ├── git_branches.lua ← match source: local branches (`git for-each-ref`; the current one first, then newest), row `format.git_branch`, preview `git/branch_preview.lua` (commits ahead of main/master), Enter shows the tip commit (never checks out); items carry `default` (main, else master)
│   ├── git_branch_files.lua ← match source over `filter.ctx.branch` (an item with `base`, the merge-base): files a branch changed since it left the default branch; rows/preview/Enter from git_commit_files; title "<name> › Files Changed (N)"
│   ├── git/branch_preview.lua ← the branch preview pane: "<N> commits ahead of <default>" + the commits; per-branch cache keyed by tip
│   ├── git/log.lua ← `git` reads parsed into the GitHub commit/file shapes: commits(cwd,cb,rev?), show, diff(base,tip), branches, default_name, base (merge-base; nil when there is nothing of its own)
│   ├── gh_pr_files.lua ← match source over `filter.ctx.pr`: the files a pull request changes (paths), diff preview, Enter opens the diff in a scratch buffer; title "PR <title> › Files Changed (N)"
│   ├── gh_issue_grep.lua ← live source over `filter.ctx.issues`: plain smart-case search in their title and description, grouped by issue
│   ├── lsp.lua        ← factory: create(method, label) → async LSP source (auto_select)
│   ├── lsp_{definitions,references,declarations,implementations}.lua ← one-line instances of lsp.create
│   ├── colorschemes.lua ← sync (rtp-only globpath); grouped beastvim > nvim builtin > plugin, alphabetical within group; item.swatches from cache
│   ├── colorscheme_swatches.lua        ← JSON cache (stdpath cache, key = theme mtime + worker mtime); ensure() spawns worker, fires User BeastFinderSwatchesReady
│   ├── colorscheme_swatches_worker.lua ← headless child: applies each theme, prints 10 role colors (bg, fg, red…purple, grey)
│   ├── help_tags.lua  ← sync (rtp-only tag parsing)
│   ├── live.lua       ← factory create(spec): the live picker of a code host (stale-response guard, message rows incl. wrapped hints, count, title, check); spec = name/title/initial_query/debounce_ms/check/scope/search
│   ├── forge.lua      ← what differs per host, keyed by `item.provider` (nil = GitHub): api(item), name, ref ("#30"/"!412"), review ("PR"/"MR"), project ("Repo"/"Project"), exec(cmd, opts) (inside a task: run a command and wait for it, back on the main loop) and start(name, fn, cb, fail) (run `fn` as a `vim.async` task; returns a handle whose `close()` stops the process and everything it started, and does nothing once it answered; a closed request never calls `cb`; an error in `fn` is logged and handed over as `fail(message)`), wait_auth(cmd, name) (the blocking login check: 5 s limit, nil + no reason when Ctrl-C cancels it); the shared gh_* sources and the preview go through it
│   ├── pager.lua      ← collect(name, run, normalize, cb): the page loop of one request (3 pages of 100 + one probe page for "truncated") shared by the gh and gl apis; `run(page)` reads a page inside the task
│   ├── gh.lua         ← create(kind): GitHub spec for live.lua, prompt text = GitHub search query (`gh api search/issues`)
│   ├── gh_pr.lua, gh_issue.lua ← one-line instances (<leader>ghp / <leader>ghi)
│   ├── gl.lua         ← create(kind): GitLab spec for live.lua; prompt = `flag:value` pairs + free words (gl/query), an empty answer for a named user is checked with api.user_exists
│   ├── gl_mr.lua, gl_issue.lua ← one-line instances (<leader>gmr / <leader>gmi; keys only where `Git.has_provider("gitlab")`)
│   ├── gl/
│   │   ├── query.lua   ← pure: parse(text, kind) → params / project / words / users or error + wrapped hint; flags state author assignee reviewer label milestone draft source target sort project; scope()
│   │   └── api.lua     ← `glab api --hostname <host> --include` wrapper (30 s timeout): repo() = `Git.remote("gitlab")` (nested group paths), check() (glab, remote, `glab auth status` via `forge.wait_auth`), me() (@me, cached), search() (list + X-Total), user_exists(), files()/commits()/commit() via pager (commits reversed to oldest first), detail() (item + notes), normalize*, error classes (401/404/429 with reset time/network/timeout)
│   └── gh/
│       ├── query.lua   ← pure: build(text, repo) adds repo:/sort:created-desc unless present; scope(); default_text(kind)
│       ├── api.lua     ← `gh` CLI wrapper (items carry provider="github" and ref): repo() = `Git.remote("github")`, check() local pre-flight, search() (gh api search/issues), files() (pulls/{n}/files, 3 pages + truncation probe), detail() (gh pr|issue view), normalize*, error classes
│       ├── preview.lua ← preview pane (both hosts): build()/reltime() pure (offsets honored), show() draws header at once then detail; per-view cache, stale-fetch guard
│       └── commit_preview.lua ← a commit's pane: rows() (plain summary + each file via ui/diff) and build() (raw text, what Enter opens)
└── ui/
    ├── init.lua     ← barrel (input, list, preview, backdrop, hint)
    ├── hint.lua     ← one-line key hints under the picker, right-aligned, hidden when there is no room (and in the cards layout)
    ├── input.lua    ← prompt buffer + debounced TextChanged (set_debounce follows the shown level)
    ├── list.lua     ← rendered items + cursor + selection prefix; opt-in separator rows (create(..., separators)), multi-chunk right_align (Highlight.chunks)
    ├── preview.lua  ← file preview with filetype detection; show/clear/draw_image first call diff.leave
    ├── diff.lua     ← a changed file's diff: summary/raw_lines (the one place of the "diff too large or binary" text), parse(patch) → hunks, rows(file) → view/diff rows (header + bar, hunk bands, "N unchanged lines" gaps, numbers, changed words, per-side treesitter color), draw(view,rows,title)/leave(view) (wrap + gutter on/off in the shared preview window), plain(text,hl)
    └── backdrop.lua ← fullscreen dim overlay
```

API: `finder.open("files", opts)`, `finder.open("git_branches")`, `finder.open("live_grep")`, `finder.open("help_tags")`, `finder.open("gh_pr")`, `finder.open("gh_issue")`, `finder.open("gl_mr")`, `finder.open("gl_issue")`
View subclasses: `Beast.Finder.InputView`, `Beast.Finder.ListView`, `Beast.Finder.PreviewView`
Loaded via: `packer.lazy()` on keys (`<leader>f/b/g/c/h`)
Opts: `layout="cards"`, `separators`, `backdrop=false`, `freeze_colors`, `initial_text` (start on the item whose text matches), `on_preview(item)`, `on_close(confirmed)` (colorscheme picker; the selected theme is a thick tinted block with half-block edges)

### Chains

A key (default `<C-g>`; `<C-t>` for commits) follows the edge of `chains.lua` for the picker shown (`chain.drill`): the next level is pushed in the same windows
with the matching items as its scope (`filter.files` for a grep, `filter.ctx` for the GitHub sources); `<BS>` on an empty
prompt (or `<C-o>`) pops back without searching. Only the edges in `chains.lua` exist: any other pair raises in `chain.edge`. `config.chains` chooses among them: `edges["from|to"] = false` switches one off, `{ key = ... }` changes its key, `back` lists the keys that go back; an invalid choice raises in `finder.setup`.
The hint line under the picker shows the edge available from the level shown and `<BS> back to <crumb>`.

### Picker lifecycle

```
Session.open(source_name, opts)
  → Level.new(source_name)            -- source + Query + engine (match | stream)
  → create input/list/preview/backdrop windows
  → level.host = Host bound to this session (no-op unless it is the shown level)
  → level:start()                     -- engine.start(query, host): load, or run the initial query
  → keymaps.mount / autocmds.mount
typing → level:run(text) → engine.run → host.render() → render.render(session) → schedule_preview
session:push(level) / pop()          -- same windows; pop restores the parent without searching
session:close()                      -- aborts every level, closes windows, then on_close(confirmed)
```

Sources: `files` (async, fd/rg/find), `buffers` (sync), `live_grep` (live async),
`gh_pr`/`gh_issue` (live async, `gh api`; opt-in live features: `initial_query` prefills + searches on open, `retain_results`, `run_when_empty`, `debounce_ms`, `count`, `title`, `check` (false aborts open), `preview` (replaces file preview); message rows = `item.message`),
`git_commits`/`git_branches` (async, `git`; local history and branches), `colorschemes` (sync, rtp-only), `help_tags` (sync, rtp-only — loaded plugins only),
`lsp_definitions`/`lsp_references`/`lsp_declarations`/`lsp_implementations`
(async, `source/lsp.lua` factory; `auto_select = true`, `label` for the statusline).

### Pre-flight (`auto_select` sources — the 4 `lsp_*` sources)

```
finder.open(source_name)
  → source.auto_select?
      yes → status.start(label) → preflight.check(source, filter, cb)
              1 item  → action.open_file(main_win, item)      — no picker ever opens
              0 items → (source already notified "not found")
              >1 item → Session.open(source_name, { preloaded_items = items })
                          — pipeline/match.lua skips its own source.get() when
                            Query.items is already populated
            cb always calls status.stop() first
      no  → Session.open(source_name, opts)   — the normal picker path
```

Removes the old post-load "close picker and jump" branch (and the cursor-
column race it caused) for the single-result case entirely — the picker
window is only ever constructed once the result count is already known to
be > 1.

### Visibility (hidden/gitignored filtering)

`files.lua` and `live_grep/init.lua` build their fd/rg/ug/find args from
`beast.visibility` instead of hardcoding `--hidden`/ignore flags (`ug` has
inverted default ignore-polarity vs `rg` — opt-in `--ignore-files` vs opt-out
`--no-ignore`). The bigram prefilter (`engine/builder.lua`, `engine/index.lua`)
stamps each built index with the `gitignored` setting used; `index.M.get()`
treats a mismatch as stale (falls back to a full scan) and proactively
rebuilds on a `gitignored`-keyed `BeastVisibilityChanged` (registered once via
`index.M.setup()`, called from `finder/init.lua:M.setup()`) — `hidden` never
invalidates the index since it's always a safe superset there. An open
picker's `autocmds.lua` re-runs its active query live on the same event.

Messages and logging: problems for the user are `Toast` titled "Finder" (never `vim.notify`); the
finder's failures and background work go to the central log through `Log.get("finder")` (index build
started/ready/failed, forge request failed with exit code and kind, source check failed, LSP request
params failed). The index builder child has no `Log`. A `check()` that returns no reason means the
user cancelled (Ctrl-C), so nothing is shown. The input, list and preview windows are `winpinned`
(`:only` cannot close them), and a row without its own `cwd` takes `Util.root()` as its base folder.

Binary files are excluded from live grep: the bigram builder skips NUL-containing
files when indexing (rg searches explicitly named files even if binary) and `ug` gets
`--ignore-binary`.

---

## tabline — Native `%!` Tabline

```
tabline/
├── init.lua           ← setup(), render(), autocmds, click handlers, nav helpers
├── config.lua         ← max_name_width, min_cell_width, sidebar_filetypes, etc.
├── context.lua        ← build per-render ctx: buffers, names, icons (cached by name+filetype), diags (recounted on DiagnosticChanged), sidebar
├── buffers.lua        ← list(), remember_file, find_fallback_buffer, cleanup_stale (rm + same-dir mv)
├── name.lua           ← unique-name disambiguation (last result reused), truncate_text
├── truncate.lua       ← estimate_cell_width, fit_around_anchor (anchor-based)
├── icons.lua          ← lazy per-(color × state) highlight groups
├── highlights.lua     ← BeastTl* static groups (3-state: Selected/Visible/Normal)
└── sections/
    ├── cell.lua         ← single buffer cell (two click regions: body + close)
    ├── buffer_list.lua  ← truncation orchestrator with smart marker reserve
    ├── offset.lua       ← centered sidebar title
    ├── pid.lua          ← nvim PID label (show_pid; resolved once per process)
    ├── tabpages.lua     ← right-aligned tab indicators with %nT click regions
    ├── toggle_button.lua ← day/night background toggle (far right)
    └── visibility.lua   ← hidden/gitignored toggle buttons (beside toggle_button)
```

API: `tabline.setup(opts)`, `tabline.render()` (via `%!v:lua`),
`tabline.goto_buffer(n)`, `tabline.cycle_next/prev()`, `tabline.move_next/prev()`
Autocmds: `FocusGained`/`ShellCmdPost` and `FileChangedShell` (reason `deleted`, 0.13 `autoread` watchers, loaded buffers only)
→ `buffers.cleanup_stale()` (rewire same-dir mv, drop true deletes); every handler redraws through `request_redraw()`
(dirty flag + one scheduled `redrawtabline` per tick, incl. `TabMoved`, `OptionSet background`, `User BeastVisibilityChanged`)
Loaded via: `packer.lazy()` on VimEnter (deferred)

---

## breadcrumb - Native `%!` Winbar Breadcrumb + Symbol Trail

```
breadcrumb/
├── init.lua       ← setup(), render(), cache invalidation, winbar registration, cursor/refresh debounce, LSP/edit autocmds
├── config.lua     ← separator, ignored filetypes/buftypes, modified marker, symbols toggle
├── context.lua    ← per-render window context from g:statusline_winid
├── filepath.lua   ← path + icon + symbol trail assembly; truncation (dirs, then outer symbols); marker last
├── highlights.lua ← BeastBc* groups (Dir/Sep/File/Modified/Symbol/Sym{Callable,Type,Module,Value})
├── health.lua     ← :checkhealth beast.libs.breadcrumb (incl. symbol source per window)
└── symbols/
    ├── init.lua       ← trail(bufnr, winid): LSP first, else treesitter, else {} (never mixed); refresh/clear/on_change
    ├── lsp.lua        ← per-buffer documentSymbol tree (seq-guarded, both response shapes), binary-search find, byte->server column
    ├── treesitter.lua ← ancestor walk + per-language node table (lua, python, js/ts/tsx, c, cpp, markdown, xml)
    └── kinds.lua      ← SymbolKind number -> Icon.kinds key, key -> colour family
```

API: `breadcrumb.setup(opts)`, `breadcrumb.render()`, `breadcrumb._invalidate()`
Loaded via: `packer.lazy()` on `BufWinEnter` / `BufWritePost` (deferred)
Type: native `%!` winbar; per-window cache; no View subclass
Symbol trail: cursor settles 60 ms -> window cache entry invalidated; refresh requests debounced 300 ms (BufEnter, LspAttach/Detach/Progress end, TextChanged(I), InsertLeave, FileType). Config `symbols = false` registers none of it. No nvim-navic.
Tests/bench: `tests/test-breadcrumb-symbols.lua`, `scripts/bench-breadcrumb.lua` (cold/hot/find/trail render)

### Dependencies
- Internal: beast.libs.statusline.hlgroup, beast.libs.view (indirect via shared lib patterns), beast.util, beast.theme, beast.icon (`Icon.kinds`)
- Plugin: `nvim-web-devicons` (optional icon lookup)

### Highlights / Namespace
- Namespace: `beast.bc.*`
- Reset on ColorScheme: yes

---

## session — Per-Directory + Git-Branch Session Save/Restore

```
session/
├── init.lua   ← setup() (VimLeavePre autocmd), load(), exists(); private
│                identity/path encoding, save guard, explorer state capture/restore
└── config.lua ← readonly singleton (dir)
```

API: `session.setup(opts)`, `session.load()`, `session.exists()`.
Identity = cwd (`%%`-escaped) + git branch, except `main`/`master`/non-git
dirs share the plain no-suffix identity. `load()`/`exists()` fall back to
the plain identity when no branch-specific session exists. Save (on
`VimLeavePre`) is skipped when 0 real file buffers are open, so an empty
quit never clobbers a prior session.

`load()` is a thin `:source` of the `:mksession`-written file, plus an
explorer-state restore step. Deliberately minimal: two fold-restore
mechanisms (a timing-based retry replay, then a synchronous snapshot-based
rewrite) were tried to fix `zc` silently no-op'ing under `foldmethod=expr`
(treesitter/LSP fold structure not ready yet when the session sources), and
both were removed after neither worked reliably in practice.

### Explorer state sidecar

`save()` closes the explorer window (if open) *before* `mksession!` runs —
`:mksession` can't reconstruct the explorer's `buftype=nofile` scratch
buffer, so it's excluded from the captured window layout entirely and
rebuilt from scratch on load instead. The snapshot (`root`, `open_dirs`
list, `focus` = `"explorer"`|`"main"`) is written to a
`<identity>.explorer.json` sidecar next to the `.vim` file (same
plain/branch identity, via `vim.json.encode`); a stale sidecar is deleted
when the explorer was closed at save time. `load()` reads the sidecar (if
its `root` still exists on disk) and calls
`explorer.open(root, { restore = true })`, re-expands each remembered dir
via `tree:open()`, then restores focus. Missing sidecar / bad JSON / a
deleted root are all silent no-ops — the rest of the session still restores.

Loaded via: `packer.lazy()` on `VimEnter` (deferred), no keys/module trigger
— must be active without any user action.
Tests: `tests/test-session.lua` (32 assertions, incl. 4 explorer-state scenarios).

---

## notify — Floating Notification Stack

```
notify/
├── init.lua     ← notify(msg, level, opts), dismiss(), setup()
├── config.lua   ← level, timeout, width, position
├── state.lua    ← State class (views[], next_id)
├── stack.lua    ← push/dismiss, layout management
├── record.lua   ← Record factory (count/key/mergeable, count_label "x2".."x99+") (id, message, level, timeout)
├── highlights.lua ← BeastNotify* groups
└── ui.lua       ← create/render/close/fade views
```

API: `notify(message, level, opts)` — also `vim.notify` override

---

## toast — Toast Notification Stack

```
toast/
├── init.lua     ← toast(msg, level, opts), update(record), dismiss/dismiss_id, setup()
├── config.lua   ← level, timeout, width, position, progress block
├── state.lua    ← State class (views[], next_id)
├── stack.lua    ← push/update/dismiss, layout management
├── record.lua   ← Record factory
├── progress.lua ← LspProgress → in-place toast adapter (bar + spinner)
├── highlights.lua ← BeastToast* groups (incl. BeastToastCount)
└── ui.lua       ← create/render/close views
```

API: `Toast(message, level, opts)` — identical auto-dismissing toasts (text+level+title, incl. queued/in-flight)
merge into the open one: `xN` badge (`BeastToastCount`), per-view restartable timer; `opts.merge = false`
opts out; sticky (`timeout = false`) and `segments` (progress) toasts never merge.

---

## key — Keybinding Cheatsheet, Manager & Press-and-Wait Hint

```
key/
├── init.lua             ← proxy to core, setup()
├── config.lua           ← readonly config, cheatsheet + hint dimensions
├── core.lua             ← safe_set, managed keymaps registry (+ BeastKeysChanged emit)
├── cond.lua             ← `cond` on a keymap spec: boolean / quick fn / slow fn(done) with a toast-only placeholder, swap or remove on answer or 10s timeout
├── api.lua              ← show/hide/query operations
├── highlights.lua       ← BeastKey* groups (incl. BeastKeyHint*)
├── builtin.lua          ← default keymaps (scroll, pin, etc.)
├── vim_builtins.lua     ← label-only registry entries for vim core motions/operators/textobjects (hint discoverability)
├── cheatsheet/          ← full-screen keymap browser
│   ├── init.lua         ← public M.open/M.refresh + controller + actions
│   ├── state.lua        ← active main/action views, lines, augroup
│   ├── main.lua         ← MainView (backdrop + main float) create/layout/render/close
│   └── action.lua       ← ActionView (top-right action overlay)
└── hint/                ← Helix-style press-and-wait hint (replaces which-key)
    ├── init.lua         ← M.setup/M.start, register_trigger, suspend_and_feed
    ├── index.lua        ← split_keys, prefix tree, walk, reachable, visible_children
    ├── window.lua       ← HintView, measure, open_or_update, close
    └── loop.lua         ← walk_state, render, modal getchar loop
```

API: `Key.safe_set(mode, lhs, rhs, opts)` (`opts.cond` = boolean | `function() return ok end` | `function(done) ... done(ok) end`; `packer.lazy` `keys` forward it to the lazy trigger), `Key.managed`. Hint is enabled by
default via `config.hint.enabled = true`; opt out with
`Key.setup({ hint = { enabled = false } })`.

---

## confirm — vim.fn.confirm Drop-In

```
confirm/
├── init.lua       ← run(msg, choices, default, type), setup()
├── config.lua     ← disabled flag
├── ui.lua         ← modal loop, button rendering
└── highlights.lua ← BeastConfirm* groups
```

API: `confirm(msg, "&Yes\n&No", 1)` → integer (0=dismissed, 1..N=choice)

---

## input — Cursor-Aware `vim.ui.input` Replacement

```
input/
├── init.lua       ← run(opts, on_confirm), setup() (assigns vim.ui.input)
├── config.lua     ← disabled flag
├── position.lua   ← pure resolve(box_height): cursor-anchored (above/below
│                     flip) vs. centered fallback
├── ui.lua         ← float creation, confirm/cancel, completion + highlight
│                     bridging
└── highlights.lua ← BeastInput* groups
```

API: none beyond `setup()` — assigns `vim.ui.input` directly, same opts
contract as native (`prompt`, `default`, `completion`, `highlight`).
Position: `relative="cursor"` with anchor `SW` (grows up, preferred) or `NW`
(grows down, `row=1` to clear the cursor's own line) when the current window
is a normal buffer; centered near-top `relative="editor"` overlay otherwise
(current window is floating/`beast-`-owned, or has a non-empty `buftype`).
`opts.completion` bridges to `vim.fn.getcompletion` / `completefunc`
(`custom`/`customlist`, incl. `v:lua.foo.bar` funcrefs) with `<Tab>` to
trigger; `opts.highlight` repaints extmarks on `TextChanged{,I}`.
Loaded **eagerly** from `beast/init.lua` (not `packer.lazy`'s `module`
trigger — nothing `require()`s it directly, unlike `confirm`, since
Neovim/LSP call the global `vim.ui.input` themselves). Headless/`disabled`
fallback delegates to the real native `vim.ui.input`, captured at
module-load time before `setup()` overwrites it.
Tests: `tests/test-input-position.lua` (12 assertions, position resolver).

---

## select — Themed `vim.ui.select` Replacement

```
select/
├── init.lua       ← run(items, opts, on_choice), setup() (assigns vim.ui.select)
├── config.lua     ← disabled flag, ui.backdrop blend
├── filter.lua     ← pure matches(text, query): case-insensitive literal substring
├── list.lua       ← Beast.Select.ListView : virtualized rows with a slot row above each
│                     option and below the last (dashed between; the selection is a thick
│                     tinted block with half-block edges, blue text + ◀ pointer), right-aligned tag extmark,
│                     dynamic resize-to-fit (2n+1 rows), label truncation, empty state
├── highlights.lua ← BeastSelect* groups (editor > prompt > list panel shading, framed selection)
├── ui.lua         ← backdrop + prompt panel (backing header window + overlaid input)
│                     + list window orchestration, keymaps, debounced filter wiring
└── health.lua     ← :checkhealth beast.libs.select
```

API: none beyond `setup()` — assigns `vim.ui.select` directly, same
`(items, opts, on_choice)` contract as native (`opts.prompt`,
`opts.format_item`, `opts.kind`). BeastVim-only extensions:
`opts.format_tag(item): string?` (right-aligned dim tag per row) and
`opts.footer_hints: {key,label}[]` (extra footer hints beside
Confirm/Cancel) — both silently absent for callers using only the native
contract.
Search box (prompt buffer) filters live via `filter.matches` against
`format_item(item)` output; list window height dynamically resizes to fit
the current match count (capped at 15 rows) via `nvim_win_set_config`.
Footer hint row uses Neovim's native floating-window `footer`/`footer_pos`
option on a blank bottom border row (no bespoke footer window). Filtering preserves each item's
*original* array index for `on_choice(item, idx)`, independent of the
filtered view's position.
Loaded **eagerly** from `beast/init.lua` (same rationale as `input`:
nothing `require()`s it directly, since Neovim/LSP/plugins call the global
`vim.ui.select` themselves). Headless/`disabled` fallback delegates to the
real native `vim.ui.select`, captured at module-load time before `setup()`
overwrites it.
Tests: `tests/test-select-filter.lua` (10 assertions, filter matcher), `tests/test-select-list.lua` (27, slot rows / frame / scroll / empty).

---

## autopairs — Insert-Mode Autopairs (native, no plugin)

```
autopairs/
├── init.lua       ← setup/enable/disable/toggle/is_installed; state owner (registry, installed)
├── config.lua     ← frozen-config metatable; default pair table () [] {} "" '' ``
├── pairs.lua      ← pure: neigh_matches, is_symmetric, iter_active
├── actions.lua    ← open/close/closeopen/bs/cr — return keystroke strings (pre-decoded termcodes)
├── skip.lua       ← skip_next / skip_ts / skip_unbalanced / markdown vetoes
├── keymap.lua     ← install/uninstall <expr> mappings via Key.safe_set; per-mode + per-keystroke ctx
└── health.lua     ← :checkhealth provider (API contract, mapping presence, config dump)
```

API: `autopairs.setup(opts)`, `autopairs.enable()`, `autopairs.disable()`,
`autopairs.toggle()` (flips `vim.g.beast_autopairs_disable`), `autopairs.is_installed()`.
Per-buffer opt-out: `vim.b.beast_autopairs_disable = true`.
Loaded via: `packer.lazy()` on `InsertEnter` + `<leader>up` toggle.

Tests: `tests/test-autopairs-engine.lua` (53), `tests/test-autopairs-skip.lua` (28).

---

## packer — Plugin Loader

```
packer/
├── init.lua         ← setup(specs), normalize, load pipeline, packer.lazy()
├── builtin.lua      ← full specs of plugins shipped with BeastVim by default (blink.cmp)
├── config.lua       ← auto_install, ui options, install.smoothing / install.logos (install_smoothing() clamps 0.05..1.0); plugin_dir(name) = the one owner of the vim.pack folder layout
├── state.lua        ← plugins registry, loaded status, prime_installed() (names only, vim.pack.get info=false)
├── notice.lua       ← notice(msg, level): Toast with title BeastVim, vim.notify fallback until the Toast global exists
├── probe.lua        ← cancellable background `git ls-remote` per plugin (vim.async task); start / cancel / cancel_all
├── import.lua       ← spec importer (handles { import = "..." })
├── operation.lua    ← git clone, pull, install operations
├── failures.lua     ← persisted install failures (stdpath state/beast/packer-failures.json), retry window
├── ui.lua           ← floating dashboard (loaded/not loaded/ops)
├── install.lua      ← first-start install page: logo window, 30 ms ticks, load_logos/choose, set_target/finish/close
├── logo.lua         ← pure: parse a text drawing, center, fill order, lit_count, pick by terminal size
├── ease.lua         ← pure: step(shown, target, smoothing), damped follower with a 0.5 floor
├── highlights.lua   ← BeastPacker* groups
├── profile.lua      ← per-plugin + per-phase timing
└── triggers/        ← lazy-load trigger handlers
    ├── event.lua, cmd.lua, keys.lua
    ├── module.lua, filetype.lua, path.lua
```

API: `packer.setup(opts)`, `packer.lazy(mod, opts)` — deferred lib loading
with `event` / `keys` / `filetype` / `module` triggers, highlight registration,
and `defer` (vim.schedule). The `module` trigger registers a `package.searchers`
hook so a direct `require("beast.libs.X")` from a keymap body triggers
`setup(lib)` before returning — closes the half-init hole when keys aren't
the only entry point.

Needs Neovim 0.13 (`vim.async`). Every message to the user goes through `notice.lua`
(Toast; `Toast` is published after the first `packer.lazy` init has run, hence the fallback).
The PackChanged `build` step runs in `ev.data.path`. A failing plugin or lib `init` is reported
(`profile.measure` returns `ok, err`; it does not raise).

### Update probe (`u` in the dashboard)

`vim.pack.update` fires no event when there is nothing to update, so `ui.lua` asks the remote itself
through `probe.start(name, src, on_done)`: an `async.await` of `vim.system` that returns the process (so
`Task:close()` stops git), then `await(vim.schedule)` because the process callback runs in a fast event.
One probe per plugin; `ui.M.close` calls `probe.cancel_all()`, so a probe never outlives the window.
Design: `docs/dev-specs/packer-nvim-013.md`.

### Install page (first start)

`init.lua` opens `install.lua` (not the dashboard) at the first `PackChangedPre` of an install while
`vim.v.vim_did_enter == 0`; the `Progress` event (pattern `vim.pack`) feeds `install.set_target(percent)`;
after `vim.pack.add` returns, `install.finish()` waits for the sweep (max 5 s), closes it and `ui.open()` runs.
The logo is data (`assets/logo.txt` exact, `assets/logo-compact.txt`, `assets/logo-small.txt` for 33-line terminals, `assets/logo-braille.txt` (braille dots, 14 rows) for 23-line ones, `assets/logo-tiny.txt` (11 rows) for 20-line ones, any non-space char is ink); the fill
starts at the middle of the ink and lights `round(N * shown / 100)` cells, nearest first (a row counts double).
Size is chosen by terminal (needs width+18 and height+12). Update and retry keep the dashboard path.
Design: `docs/dev-specs/packer-install-logo.md`.

### Logging

Every packer module takes `Log.get("packer")` at its top (`Log` is core, set up before packer is required).
INFO `setup done` (counts + ms) once per start; WARN/ERROR with the whole `err` at each caught failure,
next to the existing toast/notify (messages are unchanged); DEBUG `plugin loaded` / `lib loaded`
(`name trigger detail ms`) from `state.load` / `do_load`. Triggers, the module loader and `profile.lua` never log.
Design: `docs/dev-specs/packer-logging.md`.

### Install failures (unreachable plugins)

`setup()` prunes stale records, drops specs whose last install failed within
`install_retry_hours` (default 24) from the `vim.pack.add` call, and wraps the
call so a throw no longer aborts setup (Step 6 lazy triggers still register).
Specs still missing on disk afterwards are recorded in `failures.lua`, flagged
in `state.failed_plugins` (`state.load` skips them) and reported in one Toast.
`ui.lua` lists them in a "Failed" section and `r` retries the plugin under
the cursor (`vim.pack.add` for that spec); `health.lua` warns per record.
See `docs/pm-specs/packer-install-failure.md`.

### UI: delete a plugin (`x` in the dashboard)

`ui.lua`'s `x` action calls `vim.pack.del({name}, {force = true})` on the
plugin under the cursor — `force` is required because every spec was already
`vim.pack.add()`-ed (hence "active") at startup, loaded or not. The existing
`PackChanged` "delete" handler in `init.lua` records the name into
`state.deleted_plugins` (most-recent first) and clears it from `state.plugins`;
`ui.lua` renders a "Deleted" section from that list. Immediate, no confirmation
(product decision — see `docs/pm-specs/packer-delete-plugin.md`). Library rows
(`packer.lazy()` entries, not real `vim.pack` plugins) reject deletion with a toast.

### UI: builtin plugins (★ badge, delete-blocked)

`builtin.lua` returns full `Beast.Packer.PluginSpec[]` entries (not a name
list) — anything defined there is builtin by construction. `init.lua`'s
`setup()` merges them ahead of the user's own specs (before import expansion)
and stamps `spec.builtin = true` on each. `ui.lua` renders a `★` badge
(`config.ui.icons.builtin`) on builtin rows in Loaded/Not Loaded, same layout
as the `lib` badge. `x` (delete) is blocked with a toast for builtin plugins;
`u` (update) is unaffected. See `docs/pm-specs/packer-builtin-plugins.md`.

---

## treesitter — Treesitter Setup & Parser Management

```
treesitter/
├── init.lua             ← setup(opts), enable()/disable(), start_buf + auto-install trigger
├── config.lua           ← ensure_installed + fold/highlight/indent/context toggles
├── install.lua          ← async parser install + upstream query sync (incl. indents.scm); downloads through `vim.net.request`, folders through `vim.fs`, notices through Toast + Log (a failed install: short warning toast, whole error in the log)
├── parsers.lua          ← parser URL/revision registry + `get_lang(buf)` + status (unlisted langs fall back to tree-sitter/tree-sitter-<lang>, which does not exist for e.g. xml: list those with `location`; parsers Neovim bundles, such as `diff`, need no entry)
├── indent.lua           ← indentexpr(): indents.scm capture-walking algorithm (no core equivalent); scans only the rows a line depends on (the whole top-level node in a tree with errors), logs the errors it swallows
├── query_predicates.lua ← registers `kind-eq?` (needed by ecma indents.scm's #not-kind-eq?)
├── highlights.lua       ← BeastTreesitter* groups
├── health.lua           ← :checkhealth beast.libs.treesitter
└── context/             ← sticky symbol context view
    └── init.lua, context.lua, query.lua, render.lua (float colors via `vim.treesitter.get_captures`, `#offset!` ranges honored), highlights.lua
```

API: `treesitter.setup(opts)`, `treesitter.enable()`, `treesitter.disable()`
Loaded via: `packer.lazy()` on FileType (deferred)
Tests/bench: `test/libs/treesitter/` (`indent`, `indent_errors`, `install`, `options`, `context_fold`, `context_highlight` specs; the last pins the header's extmarks for Lua, Markdown inline and TSX), `scripts/bench-context.lua`
Indent: `start_buf` assigns `vim.bo[buf].indentexpr` (the Lua function itself, not a `v:lua` string; `foldexpr` is `vim.treesitter.foldexpr` the same way) only when `vim.treesitter.query.get(lang, "indents")` exists — buffers without one never have it touched, so filetypes without a parser/indents query keep Neovim's default indenting untouched

---

## lsp — LSP Infra over `vim.lsp.config` / `vim.lsp.enable` (no nvim-lspconfig)

```
lsp/
├── init.lua          ← setup, register(name, cfg), unregister(name), capabilities, add_capabilities, on_attach, :Beast lsp info; calls vim.diagnostic.config(cfg.diagnostics) directly
├── config.lua        ← diagnostics defaults (Icon.diagnostics.*), inlay_hints/codelens/fold toggles, read-only metatable
├── capabilities.lua  ← base() + contributors + get(); first_client_seen flag for late-add warning
├── attach.lua        ← single LspAttach autocmd on BeastVim-lsp augroup; servers map + subscribers list; inline keymap binding (method gated via client:supports_method, Key.safe_set, group defaults to "LSP"); apply_fold/inlay_hints/codelens (codelens via vim.lsp.codelens.enable); wraps client/registerCapability (reload-safe, identity-compared) to re-apply caps when servers announce them after handshake
├── highlights.lua    ← LspReference{Text,Read,Write} groups for document_highlight
└── health.lua        ← :checkhealth beast.libs.lsp (version, init, servers + cmd[1] PATH, contributors, attached clients, toggle status)
```

API: `Lsp.setup(opts)`, `Lsp.register(name, cfg)`, `Lsp.unregister(name)`, `Lsp.capabilities()`, `Lsp.add_capabilities(contrib)`, `Lsp.on_attach(fn)`
`cfg` is a `vim.lsp.Config` augmented with `keys` (with optional `method` LSP-method gating), `on_attach`, and `enabled` (preflight `fun(): boolean`; false skips `vim.lsp.config`/`vim.lsp.enable` but still records dispatcher extras).
`root_markers` are resolved with `vim.fs.root` (markers in priority order, a nested list is an equal group, nearest folder wins; an unnamed buffer has no root), inside the big-buffer wrapper. Capabilities are shared through `vim.lsp.config("*")`: `setup()` and `add_capabilities()` publish `M.capabilities()` there and Neovim deep-merges it with a server's own `capabilities` when a client starts, so a contributor added later (e.g. blink.cmp on InsertEnter) reaches every server that starts afterwards. `register()` assigns `vim.lsp.config[name] = cfg` (replaces, not merges) and leaves the caller's `before_init`/`capabilities` untouched. Contributors added after the first `LspAttach` emit a one-shot WARN Toast titled "LSP" (already-attached clients won't see the new contribution). Logs through `Log.get("lsp")` (registered, skipped, unregistered, big-buffer detach, late contributor); never on the attach or capabilities hot path.
Loaded **eagerly** from `beast/init.lua` between `confirm.setup()` and `packer.setup` — `vim.lsp.enable` must run before the first `FileType` autocmd. Global: `_G.Lsp`. Dispatch order: per-server keys → per-server on_attach → apply_fold/inlay_hints/codelens → global subscribers. Per-server configs live in external `BeastVim/<Lang>` repos (see ADR-030).
Bench: `scripts/bench-lsp.lua` measures capabilities resolution (50-contributor stress, 1 ms threshold). Tests: `test/libs/lsp/init_spec.lua` (register/unregister/replace, shared capabilities, toggles, warning, log).

---

## mason — Mason Package Install Helper

```
mason/
└── init.lua ← bin(name), ensure_package(names, callback)
```

API: `Mason.bin(name)` (absolute path to a Mason-managed binary shim under `stdpath("data")/mason/bin/`, whether or not it's installed yet), `Mason.ensure_package(names, callback)` (installs Mason packages not yet installed via `mason-registry`; idempotent, dedupes/queues concurrent installs of the same package; calls `callback` once every name is installed).
Global: `_G.Mason`, exposed eagerly from `beast/init.lua` next to `_G.Treesitter` so `BeastVim/<Lang>` extensions can call it from their own `setup()` regardless of load order.
`require("mason-registry")` is itself a module-loader trigger (`packer/builtin.lua`) — packadds + runs `require("mason").setup()` on first use, so `ensure_package` never has to load the plugin manually.
`callback` is where the caller must call `Lsp.register(...)` — not before. A `vim.lsp` client that fails to spawn once (binary not installed yet) is left broken by Neovim's LSP client and never retries, so registration is gated on the binary actually existing rather than racing it. `callback` runs synchronously when already installed and the registry cache is warm (the common case); only the first-ever install goes through the async path. Problems (unknown package, failed install) are Toasts titled "Mason" and the install lifecycle is logged through `Log.get("mason")`; tests in `test/libs/mason/init_spec.lua` use a stubbed registry. All mason-registry callbacks are `vim.schedule_wrap`-ed before touching `Lsp.register`/`vim.lsp.enable`, since mason-core's async internals sometimes resolve from a libuv fast-event context where nvim API calls are illegal.

---

## image — Inline Image Renderer + Viewer

```
image/
├── init.lua       ← render(win,path), clear(), invalidate(), overlaps(win); tmux offset and limit
├── protocol.lua   ← protocol detect, iTerm2 OSC1337 builder, erase sequence, tmux wrap
├── dimensions.lua ← image size probing + cell-fit calculations
└── viewer.lua     ← image-file buffer takeover + one debounced draw queue
```

Backends: Kitty and Ghostty use `vim.ui.img` (PNG only, moved without resending while
the file is the same); WezTerm and iTerm2 use OSC 1337 through `nvim_ui_send`. Under tmux
`vim.ui.img` output is wrapped by swapping `nvim_ui_send` during the call.

`render` keeps the image inside the window's text area and sends nothing when file and
place are unchanged; callers that know the cells were painted over call `invalidate()`.
It returns `false, reason` when an OSC 1337 image exceeds tmux's `input-buffer-size`.

API: `image.render(win, path, opts)`, `image.clear()`, `image.supported()`;
viewer setup via `require("beast.libs.image.viewer").setup(opts)`.
Loaded eagerly from `beast.setup()` (no packer.lazy) so image buffers can be
intercepted by `BufReadCmd` immediately.

---

## view — Buffer + Window Wrapper Toolkit

```
view/
├── init.lua    ← Beast.View instance class + Beast.View.Module
│                 View(buf, win), :is_valid, :close, View:extend(init)
├── buf.lua     ← View.buf.new(filetype), View.buf.delete({ buf, force })
├── win.lua     ← View.win.wo, View.win.find_normal()
├── diff.lua    ← shared diff renderer (git hunk float + finder preview): row {text, sign, old?, new?, spans?, plain?, hl?, marks?}; render(rows,{columns=1|2}) → body/tints/changed-word spans/gutter chunks; pair() + word_spans() (changed words); paint(buf)/clear(buf) extmarks, gutter kept in a module table; attach(win,width)/detach(win) set + restore the gutter window options; statuscol() (wrapped screen rows get a blank gutter)
└── highlights.lua ← BeastViewDiff* groups (Add/Delete, Word, Sign, Head, Hunk, Gap, StatAdd/StatDelete)
```

API: `View(buf, win)`, `View:extend(init)` for subclasses (every UI lib's
`*View`), `View.buf.new(filetype)`, `View.buf.delete({ buf, force })` —
smart delete with confirm prompt. `View.win.wo(win, k, v)` cross-version-
safe local opt setter. `View.win.find_normal()` finds the most recent
non-beast-UI window (used by explorer + finder to target file opens).

NOTE: legacy `Buffer` global removed — call `View.buf.delete(...)` directly.

---

## starter — Native Intro Screen Extensions

```
starter/
├── init.lua    ← setup(cfg), VimEnter autocmd, key-hint row renderer
└── config.lua  ← keys: { { verb, key, desc }, ... }
```

API: `starter.setup({ keys = { { verb = "press", key = "<leader>p", desc = "to manage plugins" }, ... } })`
Loaded **eagerly** from `beast/init.lua` (must register VimEnter autocmd before VimEnter fires).
Opt-in: only renders the BeastVim key rows when the user explicitly provides
`cfg.starter.keys` — otherwise falls through to the bare native intro.

---

## statusline — Native `%!` Statusline

```
statusline/
├── init.lua          ← setup(), render(), state owner, autocmd registration
├── config.lua        ← defaults (left/center/right, separator, priority, marker)
├── context.lua       ← build per-render ctx from g:statusline_winid
├── hlgroup.lua       ← deterministic BeastStl_<hash> groups, palette alias resolution, generation() (bumped by clear_all)
├── highlights.lua    ← ColorScheme refresh hook (clear_all + redrawstatus)
├── util.lua          ← fragment width (nvim_strwidth), assemble (escapes `%`; text of event-cached components is built once per cached table, regenerated after a colorscheme refresh), IGNORED_FILETYPES, file_bound
├── truncate.lua      ← cross-region priority drop until total fits width
└── components/
    ├── init.lua          ← barrel + types
    ├── mode.lua, git_branch.lua (git dir via Util.gitdir.find, HEAD via Util.gitdir.watch), git_commit.lua, macro.lua
    ├── diagnostics.lua, position.lua, filetype.lua
    ├── shiftwidth.lua, encoding.lua
    ├── claude.lua        ← Claude Code state (idle/running) from beast.libs.review
    ├── blink.lua         ← blink.cmp source provider status (idle/loading/completed); cpn.blink({names})
    ├── search_count.lua  ← "2/3" pill; reads beast.libs.searchcount.get
    └── finder_lsp.lua    ← finder pre-flight "checking" spinner, reads
                            beast.libs.finder.status (User BeastFinderStatusChanged)
```

API: `stl.setup({ left = {...}, right = {...} })` — components are tables.
Tests: `test/libs/statusline/{git_branch,diagnostics,engine}_spec.lua`. Bench: `scripts/bench-statusline.lua` (fair comparison with lualine, heirline, mini.statusline, windline).
`util.file_bound(compute)` — caches per real-file buffer, persists on transient UI buffers.

---

## messages — ui2 Message UI + Toast Routing

```
messages/
├── init.lua       ← setup(): gate (vim._core.ui2 loads; 0.13 is the floor), ui2.enable(), wraps
│                    ui2.messages.msg_show → router → Toast (scheduled; pending toasts can be cancelled)
├── config.lua     ← ui2 opts (target "msg", list_cmd → pager) + ordered `routes`
├── router.lua     ← pure resolve(routes, kind, text), flatten(content), first-line spill "[+n]"
├── highlights.lua ← MsgArea → Normal (ui2 windows follow the colorscheme); BeastMessagesMsg =
│                    toast-body look (dimmed fg, no float bg) applied to the ui2 msg window on FileType msg
└── health.lua     ← :checkhealth beast.libs.messages
```

API: `setup(opts)`, `available()`, `is_routing()`
Default routes: E486 → "Pattern not found" (warn); `search hit BOTTOM/TOP` → "Search wrapped"
(cancelled when E486 follows); `search_count` dropped; other `emsg/echoerr/lua_error/rpc_error` → error toast,
other `wmsg` → warn toast. Everything else (echo, `:ls`, …) stays in ui2 (msg window / pager). No hit-enter prompt.
Loaded: eagerly in `beast.setup()` after toast. Experimental API: falls back to native UI when ui2 is missing or fails to enable.

---

## bigfile — Big File Mode (switch costly features off per buffer)

```
bigfile/
├── init.lua       ← is(buf) lazy + memoized verdict (unnamed/special buffers ruled out first, never memoized), disabled(buf, feature),
│                    human(bytes) + describe(buf) ("name (size)", decimal MB), setup(): FileType/BufReadPost toast
│                    (once per open), BufWinEnter window opts, BufUnload clears verdict, BufDelete/Wipeout clears toast mark
├── config.lua     ← enabled, notify, size (1.5 MiB), line_length (1000), disable{feature=bool} (read-only proxy)
├── window.lua     ← apply(win, buf): foldmethod=manual + conceallevel=0 (window-local scope, original kept in w:beast_bigfile,
│                    restored when still ours), matchpairs="" (matchparen off)
└── health.lua     ← :checkhealth beast.libs.bigfile (limit in decimal MB, lists the open big buffers)
```

Big = real file buffer, loaded, `getfsize > size`, or `(size - lines) / lines > line_length`; undecided (not memoized) while unloaded
or still the BufReadPre placeholder. Filetype is never changed. Features: treesitter indent lsp git breadcrumb scroll matchparen fold conceal signs
(all `true` except `indent = false`). Guards (each one call to `disabled`): `treesitter/init.lua start_buf` + `context can_show`,
`indent/scope/init.lua find` (skips ts, caps walk at 1000 lines; `is_excluded` honors `disable.indent`), `scroll buf_disabled`,
`lsp/init.lua register` (wraps `root_dir`) + `lsp/attach.lua` (detach backstop), `git buffer_eligible`,
`breadcrumb/symbols` (trail `{}`, no refresh), `statuscolumn` (number slot only, no sign lookup).
Tests: `test/libs/bigfile/{bigfile,guards}_spec.lua`. Bench: `bench-ux.sh scroll|edit` with `FIXTURE_LANG=xml`.

---

## searchcount — Search Match Counter (`2/3`)

```
searchcount/
├── init.lua       ← get(win) cached count (never scans), refresh(win) recompute via searchcount(),
│                    format() (999+ cap), setup(): on_win decoration provider (eol label),
│                    Util.debounce'd refresh on cursor/text/window/cmdline/Esc
├── highlights.lua ← BeastSearchCountFloat
└── health.lua     ← :checkhealth beast.libs.searchcount (0.13, shortmess S set and s unset)
```

API: `get(winid) → { current, total, text }?` (nil unless `v:hlsearch` and cursor on a match),
`refresh(winid)`, `format(cur, total)`, `setup()` (also redraws the statusline after `Esc` / `:noh`)
Shown in: ephemeral eol virt_text on the cursor line (current window), set from `on_win`, + statusline `search_count`
Not-found / wrap toasts come from `messages` (router); `shortmess` carries `S` (native `[n/m]` silenced) and must not carry `s` (the wrap message feeds the toast)
Loaded via: `packer.lazy()` on VimEnter (deferred)

---

## statuscolumn — Native `%!` Statuscolumn

```
statuscolumn/
├── init.lua       ← setup(), render() (hot path, pcall-wrapped), producer dispatch, autocmds
├── config.lua     ← segments (slot lists), git, fold, ft_ignore, bt_ignore; window defaults keep foldmethod=expr (set by treesitter/LSP) instead of forcing indent; `CmdwinEnter` leaves the command-line window without a gutter
├── ffi.lua        ← cdef for display_tick, fold_info, find_window_by_handle (pcall-guarded)
├── cache.lua      ← per-window state for one redraw: window facts + lnum → signs
├── number.lua     ← format(state,lnum,relnum,virtnum) - hybrid &nu/&rnu support
├── signs.lua      ← row(buf,lnum) once per drawn line; classify by namespace then name pattern
├── fold.lua       ← icon(win,lnum,virtnum,show_open) via FFI fold_info; fillchars glyphs
├── highlights.lua ← BeastStc* groups (Number/Diag*/Git*/Fold) link to existing defaults
└── health.lua     ← :checkhealth — modules, FFI, wiring, segments, highlights, inline bench
```

API: `statuscolumn.setup(opts)`, `statuscolumn.render()` (via `%!v:lua`)
Slot syntax: `segments = { {"diagnostic"}, {"number"}, {"git"}, {"fold"} }`
  — each entry is a slot; each slot is a producer priority list.
  Producers: `number | diagnostic | git | fold` (fixed enum, ADR-019).
Per-buffer opt-out: `vim.b[buf].beast_statuscolumn_disabled = true`.
Loaded via: `packer.lazy()` on BufWinEnter (deferred)

### Performance
- State per `(win, display_tick, buf)`; no string cache (Neovim asks for each row once per redraw). Tick 0 (nothing drawn yet, or no FFI) rebuilds on every line.
- Signs are read with one extmark query per drawn line, so cost follows the rows on screen, not the marks in the file.
- Bench `scripts/bench-statuscolumn.lua` (whole redraws): ~3 µs per line, 45 rows ~155 µs, about the same with 5000 signs in the file.
- Zero plugin dependencies (ADR-020): gitsigns/mini.diff/vim.diagnostic detected by extmark namespace + name patterns.

---

## git — Native Git Hunk Signs / Navigation / Preview / Stage / Reset

```
git/
├── init.lua       ← state, attach/detach, debounced recompute, single-flight, autocmds, public surface
├── config.lua     ← debounce_ms, keymaps, icons, ft_ignore, bt_ignore, blame{ enabled, delay_ms, ... } (frozen, ADR-003)
├── remote.lua     ← remotes of a project: parse(url), provider_of(host), list/remote(provider)/providers/has_provider(name, root?) (sync, cached per root, dropped on FocusGained); config.remote.hosts maps custom hosts
├── repo.lua       ← resolve(buf) + get_base/get_head/get_path_data/intent_to_add/get_username via vim.system
├── diff.lua       ← compute_hunks(base, current) via vim.text.diff (fallback vim.diff), histogram + linematch; (word_spans moved to view/diff.lua)
├── hunks.lua      ← expand_signs / expand_staged_signs / find_at_buffer_line / index_to_buffer_delta
├── signs.lua      ← namespaces { unstaged, staged }; place_unstaged / place_staged (priority 6 vs 5)
├── patch.lua      ← pure: format(ref, target, hunks, path_data) → unified-zero patch lines (mini.diff pattern)
├── apply.lua      ← async: vim.system `git apply --cached --unidiff-zero [--reverse] -` on stdin
├── actions.lua    ← stage_hunk (toggle), unstage_hunk, reset_hunk; with_path_data covers untracked via intent-to-add
├── nav.lua        ← nav_hunk("next"|"prev", { wrap, foldopen, target }) — `''` mark + `zv`; target=unstaged|staged|all
├── preview.lua    ← Beast.View subclass; <leader>gp opens diff float, auto-close on CursorMoved; builds -/+ rows per hunk, draws them with view/diff (columns=1)
├── visual.lua     ← visual-mode helper: selected line span for hunk actions/preview
├── conflict.lua   ← merge-conflict highlighter: one coloured band per side + (Current/Incoming Change) labels
├── blame.lua      ← async `git blame --incremental` parser; run(ctx, { lnum?, contents?, ignore_whitespace?, revision?, untracked? }, cb)
├── current_line_blame.lua ← cursor-driven virt_text; namespace beast_git_blame; debounced via Util.debounce; cursor-race guard
├── blame_view.lua ← Beast.View subclass; <leader>gL opens left side window with full-file blame; scrollbind-synced; <CR>=show commit, r=reblame parent, R=reset
├── watch.lua      ← one Util.gitdir.watch subscription per git dir + the attached buffers of it; index/HEAD change → debounced schedule_diff(buf, true, true) (git add/commit/switch in a terminal refresh the signs live)
├── notice.lua     ← user messages: info/warn = Toast titled "Git"; fail(level, msg, event, ctx) = Toast + Log entry (every module takes `Log.get("git")`; diagnostic entries: repo resolved, attached, hunk staged, diff failed, ...)
├── highlights.lua ← BeastGit{Add,Change,Delete,TopDelete,Changedelete} + BeastGitStaged* + BeastGitPreview{Add,Delete}{,Word} + BeastGitCurrentLineBlame + BeastGitBlameView{Sha,Author,Date}
└── health.lua     ← :checkhealth — git bin, diff backend, namespaces, attached count, staged-tier hl groups, blame config + user.name
```

API: `git.setup(opts)`, `git.attach(buf)`, `git.get_hunks(buf)`, `git.get_staged_hunks(buf)`,
`git.nav_hunk(dir, opts)`, `git.preview_hunk()`, `git.stage_hunk(buf, lnum)`,
`git.unstage_hunk(buf, lnum)`, `git.reset_hunk(buf, lnum)`, `git.repeat_action()`,
`git.refresh(buf, { base?, head? })`, `git.remote(provider, root?)`, `git.providers(root?)`, `git.has_provider(name, root?)`, `git.blame_line(opts?)`, `git.blame(opts?)`, `git.toggle_current_line_blame()`.
Default buffer-local keymaps (when `config.keymaps=true`): `]c` / `[c` next/prev, `<leader>gp` preview, `<leader>gl` blame line, `<leader>gL` blame file, `<leader>gtb` toggle blame.
Statuscolumn integration: extmarks classified by namespace pattern `^beast_git_signs_(unstaged|staged)$` — staged tier rendered via `BeastStcGitStaged{Add,Change,Delete}` desaturated palette blends (ADR-020).
Loaded via: `packer.lazy()` on `BufReadPost` (deferred).

### Two-tier diff model
- `unstaged_hunks = diff(base=index, buffer)` — live edits, repaint per keystroke
- `staged_hunks   = diff(head, base=index)` — queued for next commit, repaint on stage/commit/FocusGained
- Staged signs translated INDEX→BUFFER via `index_to_buffer_delta` (end-exclusive arithmetic handles abutting hunks)
- Render priority: unstaged=6 > staged=5; live edits visually override staged regions

### Blame
- `current_line_blame.lua` paints virt_text in namespace `beast_git_blame` (extmark id=1, replaced on debounced `CursorMoved`/`CursorMovedI`/`BufEnter`/`WinResized`/`FocusGained`). Cleared on `InsertEnter`/`BufLeave`/`OptionSet{fileformat,bomb,eol}`.
- Cursor-race guard: captured `start_lnum` is re-checked after both the blame and `get_username` async hops; mismatch → recurse `update(buf)` for the new line.
- `blame.lua` is the shared engine; `M.blame_line()` (one-shot info notify) and `M.blame()` / `blame_view.lua` (full-file side window) both call only `blame.run(ctx, opts, cb)`.
- Full-file blame view (`blame_view.lua`): Beast.View subclass, singleton, opens a left vertical split with `<sha> <author> <relative-date>` per row; scrollbind-synced (prior source scrollbind captured + restored on close). Buffer-local keymaps: `<CR>` opens commit diff float (`git show --stat --patch <sha>`, filetype `git`), `r` reblames `<sha>^`, `R` resets to HEAD, `q`/`<Esc>` close. Per-instance augroup `BeastGitBlameView_<bufnr>` closes the view on either window's WinClosed or source-buf BufWipeout/BufUnload.
- Untracked buffers are skipped in cursor blame (would just paint NC on every line); explicit `blame_line` reports the unresolved state.
- Bench `scripts/bench-git-blame.lua`: single-line ~40ms, full-file ~60ms on a 624-line fixture (dominated by `vim.system` → git process startup; threshold 80ms).

### Performance
- 200ms debounce on `nvim_buf_attach.on_lines` (more precise than TextChanged*); single-flight per buffer (running/dirty bitset).
- Bench `scripts/bench-git-wezterm.sh`: 50ms debounce median 52.59ms, 1ms debounce median 2.82ms (5k-line fixture, real wezterm pane).
- Pure-Lua diff via `vim.text.diff` — no subprocess per recompute; `git show :file` / `git show HEAD:file` only on attach + stage + FocusGained.
- ADRs: 022 (native lib vs gitsigns.nvim), 023 (vim.text.diff backend), 024 (distinct namespace for coexistence).

---

## markdown — Draws Markdown Files in Normal Mode

```
markdown/
├── init.lua       ← setup(opts), attach/detach, raw vs drawn by mode, window options (wrap on; restored), screen row kept, decoration provider (rebuilds stale buffers in `on_start`)
├── queries.lua    ← rewrites the markdown highlight queries so treesitter conceals nothing (and paints no code background) in drawn buffers (`b:beast_markdown`)
├── build/         ← pure: parse trees → `{row, col, extmark_opts}` marks + per-window spots
│   ├── init, context, inline, block, code, table
│   ├── layout.lua   ← column widths (short whole, long by square root, at least 5) and wrapping of styled chunks
│   └── cells.lua, wrapped.lua ← a too wide table: each row hidden and drawn as virtual text, cells wrapped
├── paint.lua      ← ephemeral overlays that depend on window width: separator, code label, right margin
├── scroll.lua     ← a tall table row the cursor lands on is scrolled into view
├── config.lua     ← heading icons, task/bullet glyphs, code labels, callouts
├── highlights.lua ← BeastMarkdown* groups
└── health.lua     ← :checkhealth beast.libs.markdown
```

Drawn: files, plus scratch buffers with `b:beast_markdown_allow` (finder preview); hover floats are not. Raw in insert, replace, visual and select mode. Wrap positions are never computed: `breakindent` and `virt_text_repeat_linebreak` place indents and quote bars. A table wider than the narrowest wrapping window is wrapped (raw when a column would get under 5 cells). With no wrapping window, table rows hide nothing (blanks instead), so they stay under their borders when scrolled sideways.
API: `markdown.setup(opts)`
Loaded via: `packer.lazy()` on filetype `markdown` (sync)
Tests/bench: `test/libs/markdown/`, `scripts/bench-markdown.lua` (whole-file rebuild and a wide table, ≤ 30 ms)

---

## indent — Indent Guides & Scope Highlighting

```
indent/
├── init.lua       ← setup(opts), decoration provider: `on_win` (per window: sw, leftcol, the redraw's text; returns false when excluded) + `on_range` (draws only the lines the screen redraws)
├── config.lua     ← exclude_filetypes, colors, scope opts
├── guide.lua      ← indent guide rendering (extmarks); `indent_of` (tab-aware, 'tabstop'), `lines`/`indent` (indent of a redraw's lines from fetched text, blank lines from their neighbours), `get_indent` (asks the editor: fallback, 'vartabstop')
├── highlights.lua ← BeastIndent* groups
└── scope/
    ├── init.lua       ← scope detection dispatch (treesitter or indent)
    ├── indent.lua     ← indent-based scope detection
    └── treesitter.lua ← treesitter-based scope detection
```

Scope body (treesitter): starts after the node preceding the `body` field (comment siblings skipped, handles wrapped headers) and runs through the node's last line (python has no closing line; `end`/`}` dropped by indent filter). Underline starts at the vertical-line column (`scope.indent - sw`) on the header's last line.

Scope node types: `scope.treesitter.scope_types` applies to every language; `scope_types_by_lang` (`xml = { "element" }`) adds types for one language only, because grammars reuse names (html also has `element`). A single-line match of a per-language type is skipped (the enclosing node is marked); an xml `STag` ends the header, so wrapped attributes are not body. Uneven indentation gives one segment per run of lines at least as deep as the first body line.

API: `indent.setup(opts)` — registers decoration provider
Loaded via: `packer.lazy()` on VimEnter (deferred)
Each window is drawn in `nvim_win_call(win)` (its own `leftcol` and folds: the fold check in `scope.draw` runs in the window being drawn). A tab counts as 'tabstop' everywhere, including the treesitter scope. `nvim__redraw` (private, no public replacement in 0.13) redraws the old and new scope ranges.
Tests/bench: `test/libs/indent/` (`guide`, `provider` with Screen, `scope/{draw,init,tabs,treesitter}` specs), `scripts/bench-indent-scope.lua` (finding only; redraw cost is measured with a Screen spec)

---

## scroll — Smooth Viewport Scrolling

```
scroll/
├── init.lua    ← setup/enable/disable/toggle, autocmds, M.check (hot path), M._tick (timer)
├── config.lua  ← animate + animate_repeat profiles, filter
└── state.lua   ← Beast.Scroll.State class (per-window: view/current/target, timer, _wo)
```

API: `scroll.setup(opts)`, `scroll.enable()`, `scroll.disable()`, `scroll.toggle()`,
`scroll.is_enabled()`. Per-buffer opt-out: `vim.b[buf].beast_scroll_disabled = true`.
Per-session opt-out: `vim.g.beast_scroll_disabled = true`.

### Algorithm

`WinScrolled` → per-winid `State.get` → snap view back to `current` via `winrestview`
→ tween toward `target` with `vim.uv.new_timer()` issuing micro `<C-e>` / `<C-y>`
batches. Two profiles: `animate` (200 ms total, 10 ms step) and `animate_repeat`
(50 ms total, 5 ms step, used when a new scroll starts within 100 ms of the previous
). A step to the next line (`j`, `k`) is
never animated: the animation walks the cursor, and a held key would start from the wrong line. Mouse wheel detected via `vim.on_key`
and skipped (terminal handles it). Folds accounted for via `nvim_win_text_height`.

Ports the design of `snacks.nvim`'s `snacks.scroll` natively — no plugin dependency.

---

## window — Auto-Width + Maximize/Restore Splits

```
window/
├── init.lua       ← setup(opts), maximize/equalize, enable/disable/toggle/is_zoomed, user commands,
│                    per-tab zoom state and its autocmds (WinEnter/VimResized/WinClosed)
├── config.lua     ← readonly singleton (autowidth, animation, ignore.{buftype,filetype})
├── win.lua        ← bare-winid helpers: get/set width/height, is_floating, is_ignored,
│                    get_wanted_width (textwidth + cfg.autowidth.winwidth, ft-aware,
│                    supports fractional w: 0<w<1 = %columns, 1<w<2 = %textwidth)
├── frame.lua      ← Frame layout tree from vim.fn.winlayout(): autowidth, maximize_window,
│                    equalize_windows; fixed-axis caching; longest-row/column queries.
│                    Plain-Lua metatable class (no middleclass)
├── layout.lua     ← orchestrator returning WinResizeData[]:
│                    autowidth(curwin), maximize_win(win), equalize_wins(), merge(), and apply():
│                    the only place that sets sizes, it leaves 'cmdheight' as it was
├── animate.lua    ← split-resize tween built on Beast.Animate.tween;
│                    captures (w0, h0, dw, dh); snap-to-final on completion; single-flight;
│                    finish() jumps to the targets, cancel() drops them, abort() equalizes
│                    (editor resized mid-animation)
└── autocmds.lua   ← BufWinEnter/WinEnter/WinNew/VimResized/WinClosed/TabLeave
                     driving layout.autowidth; single-flight resize requests;
                     vim.defer_fn(setup_layout, 10) on WinEnter so BufWinEnter wins
                     the race for new buffers
```

API: `window.setup(opts)`, `window.maximize()`, `window.equalize()`, `window.is_zoomed()`,
`window.enable/disable/toggle()`.
User commands: `:Beast window maximize|equalize|toggle-autowidth`.
Per-buffer opt-out: `vim.b[buf].beast_window_disabled = true`.
Per-session opt-out: `vim.g.beast_window_disabled = true`.
Loaded via: `packer.lazy()` on `WinNew` + `<leader>z` / `<leader>z=` keys (deferred).

### Zoom

- A zoom ends only on `maximize()` again, `equalize()`, entering another split, or closing a window.
  Autowidth leaves a zoomed tab alone.
- It stores the zoomed window, the editor size and the previous size of each axis it changed.
  Those sizes are restored only if the editor still has that size; otherwise splits are equalized.
- On `VimResized` the zoom of the current tab is re-applied to the new size.
- `'cmdheight'` matters: Neovim moves rows a window gives up into it, also when the window is in
  another tab page (the current tab's value changes). Always resize through `layout.apply`.

### How autowidth picks a width

1. Build a `Frame` tree from `vim.fn.winlayout()`.
2. Find the leaf for the current window.
3. Ask it for `wanted_width = textwidth + cfg.autowidth.winwidth` (filetype-aware).
4. If the tree can fit it, grow that leaf and shrink non-fixed siblings toward
   `winminwidth` (proportional by `get_longest_row` weight).
5. If not, recursively `maximize_window` the leaf in its parent row.
6. `THRESHOLD = 1` "breathing" suppression keeps ±1-cell jitter at bay.

Ports the layout core from `anuvyklack/windows.nvim`, dropping `middleclass` and
`animation.nvim` deps. Animation reuses the shared `beast.libs.animate.tween` primitive.

---

## review — Inline Review of Changes Proposed by Claude Code

```
review/
├── init.lua        ← propose(path, contents, on_done) -> cancel, accept/reject/accept_all/reject_all/next_hunk/prev_hunk, start/stop/status, :Beast review, setup()
├── config.lua      ← enabled, focus
├── highlights.lua  ← BeastReviewCurrent / Incoming / Label
├── notify.lua      ← every user notice goes through Toast (single-line); multi-line :Beast review status uses nvim_echo
├── hunks.lua       ← pure: split(text), compute(old, new) -> {row, old_count, old, new}[]
├── render.lua      ← display-only extmark bands (red Current, green Incoming virt_lines); locate() reads positions back from extmarks
├── session.lua     ← one review of one buffer: per-hunk decide, save-on-finish, per-buffer queue, cancel handles
├── health.lua
└── server/         ← loopback WebSocket + MCP server for Claude Code's IDE protocol
    ├── init.lua       ← start(opts) -> listener (defaults, assert token)
    ├── tcp.lua        ← 127.0.0.1 listener, per-connection state machine, handshake timeout
    ├── handshake.lua  ← HTTP upgrade, token check first, Sec-WebSocket-Protocol negotiation
    ├── frame.lua      ← RFC 6455 framing (masking, 7/16/64-bit lengths, payload cap)
    ├── sha1.lua       ← SHA-1 on LuaJIT `bit` (Neovim has none)
    ├── jsonrpc.lua    ← JSON-RPC envelope, deferred replies, cancel-on-disconnect
    ├── mcp.lua        ← MCP method table (initialize, tools/list, tools/call, ...)
    ├── tools.lua      ← openDiff, closeAllDiffTabs, close_tab, getOpenEditors, getWorkspaceFolders, openFile
    └── lockfile.lua   ← ~/.claude/ide/<port>.lock (0600), token, stale cleanup, name() = "Neovim (HH:MM:SS, pid N)" so /ide can tell instances apart
```

API: `propose(path, contents, on_done)` returns a cancel function. `on_done(outcome, stats)`
fires once every hunk is decided: `"saved"` (>= 1 accepted, file written), `"rejected"`,
`"cancelled"`, or `"error"`. Nothing is written to disk until a hunk is accepted, and the
buffer never contains conflict markers (bands are extmarks only).

Keys are global, registered through `packer.lazy` in `lua/beast/init.lua` (so the key lib
lists them): `<leader>ra/rr` accept/reject hunk, `<leader>rA/rR` all, `]r`/`[r` navigate.
Each acts on the current buffer's pending review and says so when there is none.

Commands: `:Beast review start|stop|status|propose <file>`. `status` reports the port, connected
sessions, last message, and the reason for the last refused connection.

Claude Code flow: `/ide` lists editors by `~/.claude/ide/*.lock`; it connects with the lock
file's token, then calls `openDiff` with the proposed file contents and waits. The reply is
`["FILE_SAVED", <final text>]` or `["DIFF_REJECTED", <tab_name>]`: Claude Code writes the file
itself, so the review runs with `write = false` and never saves on this path. Claude Code does NOT reconnect to a restarted editor (new
port): run `/ide` again after restarting Neovim.

The IDE protocol is reverse-engineered (see `coder/claudecode.nvim` PROTOCOL.md), not
official; every protocol-facing name lives in `server/mcp.lua` and `server/tools.lua`.
Opt-in: `review = { enabled = true }` in the `setup()` opts starts the server at VimEnter;
`:Beast review` loads the lib on demand.

Tests: `tests/test-review-{hunks,session,ws,protocol}.lua` (shared fake client:
`tests/review_ws_client.lua`).
