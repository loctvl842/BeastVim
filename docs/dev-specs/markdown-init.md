---
name: markdown-init
description: Build beast.libs.markdown (treesitter to persistent extmarks, normal mode only) and remove markview
generated: 2027-01-01
---

> PM Spec: [docs/pm-specs/markdown-init.md](../pm-specs/markdown-init.md)

# Summary
A new lib, `beast.libs.markdown`, reads the `markdown` and `markdown_inline` trees and draws the file with persistent extmarks (conceal, inline text, virtual lines), shown only in normal mode. It takes over all markdown concealing from treesitter for the buffers it draws, and replaces `markview.nvim`.

---

# Context

## Problem
BeastVim has no markdown drawing of its own. markview guesses wrap positions, which puts indents inside words and drops tables under `wrap`.

### Solution
A lib that turns parse trees into a list of marks (pure, testable), applies it in normal mode, clears it in other modes, and lets Neovim's conceal-aware wrap do all line breaking.

---

# Research

### Repo Search
- Searched for: `markview`, `render-markdown`, `markdown`, `conceallevel`, `conceal`, `virt_lines`, `ModeChanged`.
- Found: markview spec in `lua/beast/plugins/init.lua`; a markview comment in `packer/state.lua`; `markdown.bvim` (list editing only, no drawing); finder forge preview sets `filetype=markdown`; `autopairs` and `breadcrumb` use markdown only for their own needs. No drawing code exists.
- Reuse opportunity: `View.win.wo`, `Bigfile.disabled`, `Theme.get` + `hl_reload`, `packer.lazy` filetype trigger, `Log.get`. The `indent` lib's decoration-provider layout is the pattern for on-screen marks.

### Built-in / Existing Lib Check
- Checked: bundled markdown/markdown_inline parsers and queries, Neovim 0.13 `wrap` + extmarks, `virt_lines_overflow`, `virt_text_repeat_linebreak`, `breakindentopt`, `conceal_lines`, window-scoped namespaces (`nvim__ns_set`).
- Found: parsers ship with Neovim. `wrap` measures concealed width. The bundled highlight queries conceal what we must show (fence lines, link addresses).
- Decision: **Use** the parsers and wrap; **Build** the drawing.

### Prototype results (run on Neovim 0.13.0, 2027-01-01)

| Question | Result |
|---|---|
| Stop the bundled queries concealing, per buffer only | Works: rewrite `#set! conceal[_lines]` into a custom directive that skips drawn buffers (22 rewrites, none left); the override survives the runtimepath touch treesitter does |
| Top table border on line 1 | Visible with `winrestview({ topfill = 1 })` |
| Hanging indent in lists, quote bar on wrapped rows | Works natively (`breakindentopt=list:-1`, `virt_text_repeat_linebreak`) |
| Wrapped rows of code keep the 1-column left padding | **No**: `breakindent` ignores inline virtual text |
| Different marks per window | Only through private `nvim__ns_set` |

---

# Differences from the PM spec (need your yes)

| # | Difference | Why | Alternative |
|---|---|---|---|
| D1 | Wrapped rows of a code line start at the line's own indent, without the 1-column padding | No correct way without guessing wrap positions | Drop left padding on all rows |
| D2 | Code and front matter backgrounds fill the window's width (changed after testing: a 2-column margin on lines that fit left a ragged edge next to wrapped lines) | Neovim cannot wrap early to keep a margin free | 2-column margin on lines that fit |
| D3 | A wrapped numbered item can be a column or two off when the drawn number is wider (`iii.` for `3.`) | Indent is computed from the file's text | Do not use letters and roman numerals |
| D4 | With splits of different widths, a table is drawn only if it fits the narrowest wrapping window | Table marks belong to the buffer | Private API |
| D5 | Drawn: normal files and the finder preview. Other scratch windows (hover, popups) are untouched | Hover is out of scope and also uses `filetype=markdown` | - |

---

# Architecture Changes
- New `lua/beast/libs/markdown/init.lua` - `meta`, `setup`, attach/detach, autocmds, mode switching, window options, all mutable state.
- New `.../config.lua` - read-only proxy: heading icons, code labels, bullet and task glyphs.
- New `.../queries.lua` - the conceal directive and query override.
- New `.../build/init.lua`, `inline.lua`, `block.lua`, `code.lua`, `table.lua` - pure: `(buf, range, opts) -> marks[]`.
- New `.../paint.lua` - decoration provider for window-width marks (separator, code label), ephemeral overlays only.
- New `.../highlights.lua` (`BeastMarkdown*`), `.../health.lua`.
- Modified `lua/beast/init.lua` - `packer.lazy("beast.libs.markdown", { filetype = "markdown" })`.
- Modified `lua/beast/hl_reload.lua` - register highlights.
- Modified `lua/beast/plugins/init.lua` - remove the markview spec; `lua/beast/libs/packer/state.lua` - reword the markview comment.
- Modified `lua/beast/libs/finder/ui/preview.lua` - mark the preview buffer as drawable.
- Modified `lua/beast/libs/bigfile/config.lua` - add `disable.markdown = true`.
- New `test/libs/markdown/*_spec.lua`, `scripts/bench-markdown.lua`.
- Lockfile: the markview entry is removed by the packer's delete action, not by hand.

## How it fits together

```
FileType markdown ──> attach(buf)   only if buftype "" or b:beast_markdown_allow
                        b:beast_markdown = true  (treesitter conceal off for this buffer)
edit / new lines  ──> mark dirty ──> rebuilt before the next redraw (same frame)
ModeChanged       ──> normal/cmdline/operator: apply marks, conceallevel 2
                      insert/replace/visual/select: clear marks, conceallevel 0
redraw            ──> paint: width-dependent overlays per window
```

## Rules the code follows
- Never compute a wrap position. Indents come from `breakindent`, bars from `virt_text_repeat_linebreak`.
- All conceal comes from our marks. Conceal marks are never ephemeral (wrap would ignore them).
- Raw modes are `mode(1)` starting with `i`, `R`, `v`, `V`, `^V`, `s`, `S`, `^S`, `ni`. Everything else is drawn.
- Switching keeps the cursor's screen row (`winline()` before, scroll back after).
- Window options (`conceallevel`, `concealcursor=nc`, `wrap`, `linebreak`, `breakindent`, `breakindentopt`, `formatlistpat`) are set local and restored when the window shows something else. A later `:set nowrap` is left alone.
- No logging inside the decoration provider. A build error is caught, logged once with the whole error, and leaves the file raw.

## Implementation Phases

Work happens in `~/.config/BeastVim-markdown` on `feat/markdown`, one PR, one commit series per phase. Each phase starts with its failing spec.

## Phase 1: Engine and inline text
1. **Conceal ownership** (File: `markdown/queries.lua`)
   - Action: register `beast-conceal!`; rewrite both highlight queries; re-apply on `OptionSet runtimepath`.
   - Why: nothing else can be drawn correctly without it.
   - Depends on: None
   - Risk: Medium (upstream query shape). A spec asserts no `conceal` setting is left and that a hover float still conceals.
2. **Attach, modes, windows** (File: `markdown/init.lua`, `lua/beast/init.lua`)
   - Action: attach rules, on_lines dirty flag rebuilt in `on_start`, ModeChanged, screen-row keeping, window options, `topfill`.
   - Depends on: 1
   - Risk: High (mode and window edge cases). Check the lib attaches before treesitter's deferred FileType handler; if the highlighter is already active, restart it.
3. **Headings and inline** (File: `build/inline.lua`, `build/block.lua`, `highlights.lua`)
   - Action: ATX and setext headings with level icons; emphasis, strong, strikethrough (`~~` only), code spans, escapes, the five entities, HTML comments muted, links/images/autolinks as `label (address)`.
   - Depends on: 2
   - Risk: Low
4. **Replace markview** (File: `plugins/init.lua`, `packer/state.lua`)
   - Depends on: 3
   - Risk: Low

## Phase 2: Quotes, lists, separators
1. **Quotes and callouts** (File: `build/block.lua`) - bar overlays per level with `repeat_linebreak`; `[!NOTE]` and the other four. Risk: Medium.
2. **Lists and tasks** (File: `build/block.lua`) - `-` for every bullet, counted numbers with `a.`/`i.`, `☐ ☑`. Risk: Medium.
3. **Separators** (File: `paint.lua`) - half window width. Risk: Low.

## Phase 3: Code blocks and front matter
1. **Blocks** (File: `build/code.lua`) - line background, hidden fences, indented code, YAML/TOML front matter without label, unclosed fences. Risk: Medium.
2. **Label and margin** (File: `paint.lua`) - language label, extra words, left padding, quote and list offsets. Risk: Medium.

## Phase 4: Tables
1. **Layout** (File: `build/table.lua`)
   - Action: column widths from the visible width after inline marks (display width, so wide characters count); inline padding, box characters over pipes, alignment, virtual border lines with `virt_lines_overflow="scroll"`, quote bars on border lines, extra cells kept.
   - Depends on: Phase 1
   - Risk: High
2. **Fit rule** (File: `init.lua`)
   - Action: rebuild on `WinResized`, `VimResized`, `OptionSet wrap`, window enter/close; a table wider than the narrowest wrapping window stays raw.
   - Depends on: 1
   - Risk: Medium

## Phase 5: Previews, big files, health
1. **Finder preview** (File: `finder/ui/preview.lua`) - set `b:beast_markdown_allow`; restore window options when the preview shows another type; no raw flash between items. Risk: Medium.
2. **Big files and health** (File: `bigfile/config.lua`, `markdown/health.lua`). Risk: Low.

## Phase 6: Docs and measurement
1. Codemap, `libs.md`, lib count. Run `update-codemap`. Risk: Low.

---

# Testing Strategy
- Headless tests in `test/libs/markdown/`:
  - `build_spec.lua` - marks for every example in the PM syntax section.
  - `screen_spec.lua` - what is on screen (Screen harness): wrapping in lists and quotes, table borders on first and last line, two widths, `nowrap`.
  - `mode_spec.lua` - each mode raw or drawn, screen row kept, splits, leaving the buffer restores options, buffer unmodified.
  - `queries_spec.lua` - hover floats unchanged.
  - existing `test/libs/finder/gh_preview_spec.lua` and `test/libs/bigfile` still pass.
- Bench `scripts/bench-markdown.lua`: 1,000-line file with every element. Full rebuild plus apply **<= 30 ms** median (runs on leaving insert or visual and after a normal-mode edit), provider under 1 ms per redraw. If the rebuild misses it, rebuild only changed top-level blocks before the phase is done.
- `bench-startup.sh`: no change for non-markdown files.
- Lint: `lua-language-server --check` as in `DEVELOPMENT.md`; `make test-parallel`.
- Manual: PM scenarios 1-6 in a real terminal with `NVIM_APPNAME=BeastVim-markdown`, side by side with the mockups, in each bundled colorscheme.

# Success Criteria
- [ ] A file using every syntax looks right in each bundled colorscheme. (checked: monokai-pro and monokai-pro-light)
- [x] Switching colorscheme recolors everything at once.
- [x] Typing or selecting shows the whole file raw; returning to normal mode draws it again without the view jumping.
- [x] Every example in the syntax section, and front matter, looks as shown (except D1-D5).
- [x] A 1,000 line file feels no slower than plain text (bench within budget).
- [x] Resizing refits tables, separators and code backgrounds.
- [x] A table or code block on the first or last line is drawn completely.
- [x] GitHub and GitLab previews are drawn. (GitHub checked live; GitLab shares the same preview, not checked live)
- [x] No indent or bar ever appears in the middle of a word, at any width.
- [x] markview is gone from the plugin list.
- [x] No private Neovim API; tests, lint and benches pass.

---

## Completed

2027-01-01. All six phases: engine and inline text; quotes, lists and separators; code blocks and front matter; tables; previews, big files and health; docs.

- `b920c7a` docs(markdown): add PM and dev specs for beast.libs.markdown
- `7791076` feat(markdown): own markdown concealing for drawn buffers
- `03f4be4` feat(markdown): draw headings in normal mode
- `2c90f26` feat(markdown): draw text styles, links, escapes and entities
- `c9053ef` feat(markdown)!: replace markview.nvim with beast.libs.markdown
- `eb647cd` fix(markdown): do not share the augroup name of BeastVim/markdown
- `4cd209a` feat(markdown): draw quotes, callouts, lists, tasks and separators
- `dbf149b` feat(markdown): draw code blocks and front matter
- `fade26e` feat(markdown): draw tables that fit the window
- `10fd016` feat(markdown): draw the finder preview
- `8804665` feat(markdown): skip big files and add a health check
- `250d5da` perf(markdown): add a whole-file redraw bench
- `ec1296e` style(markdown): satisfy stylua and lua-language-server
- `40868a4` fix(markdown): no indent guides or theme code background over drawn files
- `7089750` fix(markdown): keep the cursor line in place when switching between drawn and raw
- `f8c17af` fix(markdown): restore window options after reload, splits and filetype changes
- `c8e5f50` perf(markdown): number each list once
- `a24e451` fix(markdown): line up indented table rows with their borders
- `fba1611` fix(markdown): draw previews that update while typing in the picker
- `7b22aef` test(markdown): silence a false different-requires warning

Changes from the plan, found while building:
- `BeastVim/markdown` (list editing) clears an autocommand group named `BeastMarkdown`, so the lib uses `beast.libs.markdown`.
- Indent guides are off in drawn markdown, and the theme's `@markup.raw.block` background is removed there: both drew over the lists and code blocks.
- Window width changes are picked up by the decoration provider's `on_start`, not by resize autocommands.

Verification: 2714 specs in 159 files pass; lua-language-server and stylua clean; `bench-markdown` p50 17 ms for 1,500 lines (budget 30 ms); the lib is not loaded for a non-markdown file.
