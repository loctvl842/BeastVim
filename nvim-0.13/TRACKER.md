# Neovim 0.13 upgrade tracker

One row per lib under `lua/beast/libs/`. Driven by the temporary `/nvim-013-upgrade <lib>` skill, which reads and updates this file. Research and background: [`README.md`](README.md).

**Status values**

| Status | Meaning |
|---|---|
| `todo` | Not reviewed yet |
| `in progress` | Reviewed. At least one agreed scope is not merged yet |
| `done` | Reviewed, and every agreed scope is merged (or nothing was worth changing) |
| `n/a` | Nothing in 0.13 touches this lib. Say why in Notes |

**Updating it.** Each scope's PR updates its own row in the same PR, so a merged PR always leaves the tracker correct. A lib with nothing to change gets a small `docs(nvim-0.13)` PR that marks it `done`. In **Scopes**, list each agreed scope as `name (#PR)`, and mark the merged ones `merged`. Put deferred and dropped proposals in **Notes** with the reason.

**Finished** when every row is `done` or `n/a`. Then remove the `nvim-013-upgrade` skill from the harness repo (`claude/skills/nvim-013-upgrade/`, then `./sync.sh`) and decide whether to keep or delete this file.

| Lib | Status | Scopes | Notes |
|---|---|---|---|
| autopairs | todo | |  |
| bigfile | todo | |  |
| breadcrumb | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| confirm | todo | |  |
| explorer | todo | |  |
| finder | todo | |  |
| git | todo | |  |
| image | todo | |  |
| indent | todo | |  |
| input | todo | |  |
| key | todo | |  |
| lsp | todo | |  |
| mason | todo | |  |
| messages | todo | | Already applied before the review (nvim-0.13/README apply-now): ui2 option shape. |
| notify | todo | |  |
| packer | todo | |  |
| review | todo | |  |
| scroll | todo | |  |
| searchcount | todo | |  |
| select | todo | |  |
| session | in progress | | Review done. Scope `:restart` coexistence in flight: `docs/pm-specs/session-nvim-013.md`, `docs/dev-specs/session-nvim-013.md`, branch `fix/session-restart`. |
| starter | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| statuscolumn | todo | |  |
| statusline | todo | |  |
| tabline | todo | | Already applied before the review: `BufModifiedSet` replaced via `Util.modified.on_change`. |
| toast | todo | |  |
| treesitter | todo | |  |
| view | todo | |  |
| window | todo | |  |
