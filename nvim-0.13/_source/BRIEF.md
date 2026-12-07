# Shared brief for 0.13 research agents

Context: BeastVim (this repo, Lua, config-as-plugin, ~56k LOC, custom libs under lua/beast/libs/*) runs nvim 0.12.6 today.
Neovim 0.13 is not released yet (milestone due 2026-12-01, nightly = master at 3811b8440). User will install it when released and migrate feature by feature.

Sources (read these first):
- nvim-0.13/_source/news.txt        (nightly runtime/doc/news.txt, the 0.13 changelog)
- nvim-0.13/_source/deprecated.txt  (nightly runtime/doc/deprecated.txt)
- Upstream: github.com/neovim/neovim. Fetch raw files with:
  gh api repos/neovim/neovim/contents/<path> -H 'Accept: application/vnd.github.raw'
  Useful: runtime/doc/*.txt, runtime/lua/vim/**, PR/issue search via `gh search prs --repo neovim/neovim "<term>" --merged`, `gh pr view N --repo neovim/neovim`.
- Local repo docs: docs/CODEMAP/{INDEX,architecture,libraries}.md, CLAUDE.md, DEVELOPMENT.md.
- Project conventions: use NVIM_APPNAME=BeastVim for nvim commands; notices via Toast not vim.notify; keys via packer.lazy not lib-config keymaps; refactor first, no duplication.

Rules:
- Research and document ONLY. Do NOT modify any repo file outside nvim-0.13/. Write exactly your one assigned output file.
- Never use the em dash character. Use a plain hyphen "-".
- Be concrete: cite upstream PR/issue numbers, doc tags, and real file paths in this repo (grep lua/beast to verify actual usage before claiming impact). No speculation presented as fact; mark unverified items "UNVERIFIED".
- Output markdown structure:
  1. `# <Topic>` then `## TL;DR` (5 lines max: what changed, impact on BeastVim, recommended action, priority P0/P1/P2, effort S/M/L)
  2. `## Upstream status` (merged vs open, PR links, stability/experimental flag, anything still moving before release)
  3. `## What it is` (API/behavior with minimal code examples taken from the docs)
  4. `## Impact on BeastVim` (table: file/lib -> current code -> what changes; breaking vs opportunity)
  5. `## Migration / adoption plan` (ordered steps, each with a verification check; note feature-detection like `vim.fn.has('nvim-0.13')` for 0.12 compat if useful)
  6. `## Risks and open questions`
- Keep it dense and skimmable, target 150-400 lines. Quality over volume.
- Final reply to the coordinator: 5-line summary only (file path, headline finding, P-level, biggest risk, anything the coordinator must decide).
