<!-- Generated: 2026-12-25 | Files scanned: 395 | Token estimate: ~270 -->

# BeastVim Codemaps

Quick-reference architecture documentation. Regenerate with `/update-codemap`.

## Files
- [architecture.md](architecture.md) — system overview, module boundaries, setup flow, ColorScheme pipeline
- [libraries.md](libraries.md) — per-library structure, public APIs, dependencies

## Project Stats
- Language: Lua
- Platform: Neovim plugin (config-as-plugin)
- Lines of code: ~58,350 across 395 lua files
- Libraries: 29 - autopairs, bigfile, breadcrumb, confirm, explorer, finder, git, image, indent, input, key, lsp, mason, messages, notify, packer, review, scroll, searchcount, select, session, starter, statuscolumn, statusline, tabline, toast, treesitter, view, window
- Colorschemes: repo-root colors/ (monokai-pro + classic/light/machine/octagon/ristretto/spectrum)
- Core: log/ (`Log` global, set up first; shared beast.log)
- Shared modules: view/ (instance + .buf + .win submodules, .diff shared diff renderer), animate.lua, async.lua, util/ (incl. gitdir: shared git-dir finder + watcher), theme/, visibility.lua (global hidden/gitignored state)
- Profiler: lua/beast/profile.lua (per-fn count/total/self stats)
- Last updated: 2026-12-25
