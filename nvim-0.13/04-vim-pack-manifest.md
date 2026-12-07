# vim.pack: plugin manifest (pkg.json), :packupdate/:packdel, 'packlockfile', vim.pack.get()

## TL;DR
- 0.13 adds `pkg.json` plugin manifest (packspec): `scripts` hooks (install/preupdate/update/preuninstall) sourced by vim.pack, `engines`, `dependencies` (health-check only), plus `:packupdate`, `:packdel`, 'packlockfile', and `vim.pack.get()` with `rev_to`, `offline=false` fetch and `manifest`.
- BeastVim packer ALREADY delegates install/update/delete/lockfile to vim.pack (init.lua `vim.pack.add`, ui.lua `vim.pack.update/del/get`); nothing to replace. All lazy triggers stay ours.
- Nothing breaks. Opportunities: add `pkg.json` to our `*.bvim` plugins (engines + dependencies doc), optionally use `'packlockfile'`, `rev_to`, `:packupdate ++lockfile` in the UI. Manifest does NOT install dependencies or load order.
- Priority P2 (opt-in, no migration needed). Effort S (pkg.json files + health note); M if the Packer UI adopts `vim.pack.get({offline=false})` / `rev_to`.

## Upstream status
All merged into master (0.13 milestone), not experimental-flagged in docs, but packspec itself is young:
- Manifest part 1: neovim/neovim#41075 (merged 2026-08-13, author echasnovski). Adds `pkg.json` reading, `:checkhealth vim.pack` checks, script sourcing. Tracking issue #34778 ("vim.pack: add packspec support") is still OPEN.
- Manifest part 2: #41879 (merged 2026-10-18). Documents `manifest.dependencies` shape and checks it in `:checkhealth vim.pack`.
- Doc follow-ups: #42613 (mention `version` field, merged 2026-10-31), #42828 (example indenting).
- Part 3 (use `manifest.dependencies` to compute a `deps` lockfile field to improve install/load order) was explicitly "re-evaluate before 0.13": NOT in the docs I read, treat as not shipping. UNVERIFIED whether it lands before release; no open PR found by search.
- `:packupdate` / `:packdel`: #39693 (merged). PackChanged{,Pre} ordering: #40455.
- 'packlockfile' option: #40562 (merged); default respects `$NVIM_APPNAME` (#40651). Lockfile itself landed earlier (#35827, 0.12).
- `vim.pack.get()` returning update data (`rev_to`, `offline`): #39820 (merged). Earlier: VCS info #35631, `data` field #35360, `del` safety #37142, `:checkhealth vim.pack` #37309.
- Still open (perf/UI, not API-changing): #42107 (load managed plugins by exact dir), #42108 (skip start-package discovery), #42683 (disable column output when listing branches), #37727 (support unmanaged plugins, breaking `!`, long-open). #37727 could change `vim.pack.get()` output/semantics if it merges before release.
- Spec repo: github.com/neovim/packspec (README "TBD" release). IMPORTANT discrepancy: packspec README tl;dr shows `dependencies` as an object `{url: version}` and a REQUIRED `repository`; Neovim's `:h vim.pack-manifest` documents `dependencies` as an ARRAY of `{src, version?}` and `repository` is not mentioned. Follow the Neovim docs (they are what vim.pack parses), not the packspec README.

## What it is
Source: nvim-0.13/_source/pack.txt (fetched from runtime/doc/pack.txt) and runtime/lua/vim/pack.lua.

Manifest file: top-level `pkg.json` in the plugin root (exact name, only this; read by `manifest_read` via `vim.json.decode`; invalid JSON yields `{}`).
```json
{
  "name": "best-plugin.nvim",
  "description": "The best plugin for Neovim",
  "version": "1.0.0",
  "engines": { "nvim": ">=0.13.0", "vim": ">=9.1.0" },
  "scripts": {
    "install": "scripts/install.lua",
    "preupdate": "scripts/preupdate.vim",
    "update": "scripts/update.vim",
    "preuninstall": "scripts/preuninstall.lua"
  },
  "dependencies": [
    { "src": "https://github.com/user/plugin1" },
    { "src": "https://github.com/user/plugin2", "version": ">=1.0.0" },
    { "src": "https://github.com/user/plugin3", "version": "'branch'" }
  ]
}
```
`vim.pack.Manifest` fields: `name`, `description`, `version` (semver string), `engines.{nvim,vim}` (vim.version.range specs), `scripts.{install,preupdate,update,preuninstall}` (paths relative to plugin root), `dependencies[].{src, version?}` (version: a range string = constraint; a QUOTED string = branch/tag/commit; missing = none; `src` must match exactly the Spec `src` in `vim.pack.add`).

Behavior (pack.lua `source_manifest_script`, `trigger_events`):
- Scripts are `:source`d AFTER the matching event is fired: `PackChangedPre` -> preupdate / preuninstall, `PackChanged` -> install / update. User autocmds run first, script second.
- Context while sourcing: cwd = plugin root; plugin `:packadd!`ed so rtp contains it (so `require('plugin')` works). Script errors are only a WARN message, they do not abort.
- No dependency auto-install, no version resolution: `dependencies` and `engines` are only validated by `:checkhealth vim.pack`. No `build` field; hooks are `scripts.install/update` (a file to source, not a shell string).
- `vim.pack.get()[i].manifest` exposes the parsed data (only when `info=true`).

Commands, option, get() (all documented in pack.txt):
```
:packupdate[!] [++offline] [++lockfile] [name]   " ! skips confirm; ++offline no fetch; ++lockfile target = lockfile rev
:packdel[!] {name} | ++all                       " only inactive unless !; ++all = all inactive (with ! = everything)
:set packlockfile?                               " path of the lockfile, default nvim-pack-lock.json in config dir ($NVIM_APPNAME aware)
```
```lua
vim.pack.get(nil, { info = true, offline = false })  -- offline=false fetches before computing; default offline=true
-- item: { active, branches?, manifest?, path, rev, rev_to?, spec, tags? }
-- rev_to = pending update revision (differs from rev when update available)
vim.pack.update(names, { force, offline, target = 'version'|'lockfile' })
```
Lockfile doc (`:h vim.pack-lockfile`): on the very first vim.pack call, all lockfile plugins are installed at lockfile rev; do not hand-edit; corrupted entries are repaired but `version` is lost for not-yet-added plugins. Confirmation buffer has LSP-backed `K`/`gx`/`gO`/`gra` (code actions delete/update/skip); `]]` `[[` navigation.

## Impact on BeastVim
Verified by reading lua/beast/libs/packer/* (init 591, state 204, ui 1682, config 155, import 116, failures 112, health 162, triggers/*) and lua/beast/plugins/*.

| File / lib | Current | What changes in 0.13 | Class |
|---|---|---|---|
| packer/init.lua `M.setup` | Builds `{src,name,version}` list, calls `vim.pack.add(attempted, {confirm=false, load=fn})`; `load` only runs `state.load` for `lazy=false` specs; lazy specs get autocmd/key/cmd/module/filetype/path triggers then `state.load` -> `vim.cmd.packadd` | Nothing. Install, clone, lockfile sync still done by vim.pack. | none |
| packer/init.lua PackChanged handler | `spec.build` (string, list, `:Cmd`, or function) run on install/update; function builds temporarily prepend plugin dir to rtp (same trick vim.pack now does for manifest scripts) | pkg.json scripts run additionally if a plugin ships one. Our `build` is an app-side hook, independent. Only builtin user: mason.nvim `build = ":MasonUpdate"` (builtin.lua:163); no other `build =` in lua/. | opportunity (unify later) |
| packer/ui.lua:68 | `vim.pack.get()` default (info=true, offline) to prime `installed_plugins` | Same call works. Could use `get(nil,{info=true, offline=false})` + `rev_to` to show "update available" badges instead of only running `vim.pack.update` | opportunity |
| packer/ui.lua:1492 / 1511 / 1547 | `vim.pack.del({name},{force=true})`, `vim.pack.update({name},{force=true})`, `vim.pack.add` for retry | Same signatures. `update` gains `target="lockfile"` (revert/controlled update) and `offline`. UI could expose "restore from lockfile" | opportunity |
| nvim-pack-lock.json (repo root, tracked) | Default 'packlockfile' path in 0.12 | 0.13 default respects `$NVIM_APPNAME` (#40651). With `NVIM_APPNAME=BeastVim` the default is expected to stay `~/.config/BeastVim/nvim-pack-lock.json`; UNVERIFIED exactly (verify with `:set packlockfile?` on 0.13) | check |
| docs/dev-specs/cross-markdown-lists.md | Notes `nvim-pack-lock.json` left uncommitted while `src` points to local clone | Lockfile will record `src` verbatim: local-path src in the lockfile breaks other machines | caveat |
| packer/state.lua `load_dependencies` | Spec `dependencies = {names}` loads plugins/libs first (used by init.lua:42 and coding.lua:21) | Different concept from manifest `dependencies` (those are `{src,version}` for install-time). Do NOT map one to the other. | none |
| packer/health.lua | Own checks (falls back to filesystem when installed table empty) | `:checkhealth vim.pack` is now richer (manifest/engines/deps); we can point to it from our health | opportunity |
| lua/beast/plugins/lang.lua | `gh("BeastVim/<lang>.bvim")` + `lazy={filetype=...}` + `config = require("<lang>").setup()` | A `pkg.json` in each bvim plugin adds `engines.nvim` + `dependencies` (see below) | opportunity |
| lua/beast/util/root.lua:6 | Lists `nvim-pack-lock.json` as a Lua root marker | If anyone sets 'packlockfile' elsewhere the marker may no longer exist at root. We should not (keep default). | note |

Can packer delegate more to vim.pack? Already done: clone, checkout to `version`, lockfile (read/write/repair/sync on first call), update confirm buffer (we use `force=true` per-plugin from our UI instead), delete, events. What MUST remain in packer (vim.pack has no equivalent): `lazy.{event,cmd,keys,module,filetype,path}` triggers and per-event `defer`; `lazy=false` vs `nil` (manual) classification; `init`/`config`/`cond`/`import` expansion; `spec.dependencies` load ordering (names, includes libs via `packer.lazy`); `packer.lazy(mod, ...)` for BeastVim libs; early colorscheme; failed-install retry window (failures.lua); `build` function hooks that take `(spec, dir)`; load profiling; Packer UI. vim.pack.add `load` function and `packadd!` semantics are what we already exploit. Manifest `scripts` only cover install/update/uninstall lifecycle hooks, not runtime loading.

## Migration / adoption plan
No required migration. Optional steps in order:
1. Confirm baseline on 0.13: `NVIM_APPNAME=BeastVim nvim --headless +'lua print(vim.o.packlockfile)' +q`. Check -> equals `~/.config/BeastVim/nvim-pack-lock.json`; `git diff nvim-pack-lock.json` is empty after a start.
2. Smoke the UI calls: open `:Pack`, update one plugin, delete+reinstall one (ui.lua:1492-1547). Check -> PackChanged still fires with `ev.data.spec.name`, `operation()` status completes, no new errors.
3. (P2) Add `pkg.json` to each `*.bvim` plugin repo (see next section). Check -> `:checkhealth vim.pack` reports no manifest warnings; reinstall of a bvim plugin runs its `scripts.install`.
4. (P2) Replace `build = ":MasonUpdate"` style hooks only if upstream mason ships a pkg.json `scripts.update`. Otherwise keep `spec.build`; it is more capable (functions). Check -> nothing to do if unchanged.
5. (P2, M) UI: add "update available" indicator via `vim.pack.get(nil, {offline=false})` `rev ~= rev_to` (run async/on demand because it fetches; current code deliberately delays `vim.pack.get()` since it costs ~50 ms wall, ui.lua:59). Add "restore from lockfile" action via `vim.pack.update({name}, {target="lockfile", force=true})`. Check -> bench-startup.sh unchanged (get() must stay lazy); manual E2E on the UI per project rules.
6. Feature detection if code must still run on 0.12: guard with `vim.fn.has("nvim-0.13") == 1` before passing `target`/`offline=false`, reading `manifest`, or using `:packupdate`. pkg.json files themselves are harmless on 0.12 (ignored).
7. Update docs/CODEMAP libraries entry for packer once the UI change lands (via update-codemap skill, not by hand).

### Adopting a manifest in the local plugin dir
Location: /Users/loctvl842/Documents/Beast/Developments/neovim_plugins/ with cpp.bvim, json.bvim, markdown.bvim, python.bvim, typescript.bvim, xml.bvim and `lua` (the repo for lua.bvim). Each has only `lua/<name>/init.lua` (+ README, stylua.toml, some tests/), no plugin/ dir, no existing pkg.json. They require BeastVim globals (`Lsp`, `Treesitter`, `Mason`, see json.bvim/lua/json/init.lua) and are configured through `require("<lang>").setup()` from lang.lua.

Sketch (per plugin, e.g. json.bvim/pkg.json):
```json
{
  "name": "json.bvim",
  "description": "BeastVim JSON/JSONC language support",
  "version": "0.1.0",
  "engines": { "nvim": ">=0.12.0" }
}
```
What a manifest can and cannot do here:
- `engines.nvim`: useful, surfaced by `:checkhealth vim.pack`.
- `dependencies`: bvim plugins depend on the BeastVim config itself (globals), not on another plugin repo, so there is nothing meaningful to declare. markdown/xml/python could declare `nvim-treesitter` etc. only if that is a separately managed plugin in our lockfile (UNVERIFIED which). Declaring does not install or order anything; only a health warning if absent.
- `scripts`: not needed; parsers/LSP are ensured at runtime by `Treesitter.ensure_parser` / `Mason.ensure_package`. A `scripts.install` could prefetch these, but that would run during `vim.pack.add` before BeastVim globals exist, so it would not be able to use them. Do not do this.
- Because `src` may point at a local clone during development, remember the lockfile records that `src` verbatim; commit lockfile only after switching `src` back to the GitHub URL.

## Risks and open questions
- packspec/0.13 doc mismatch (array vs object `dependencies`, REQUIRED `repository` in README). Stick to `:h vim.pack-manifest`. The format may still shift before 0.13 final: #34778 is open and "Release TBD" in packspec.
- Manifest scripts run via `:source` at lifecycle time with warnings only on failure. They overlap with our PackChanged `build` handler: a plugin with both would run both. Order: user autocmd (ours) first, then manifest script.
- `vim.pack.get(nil,{offline=false})` does network I/O; calling it from UI open would regress the deliberate lazy priming (ui.lua:59-68). Keep it async/on key press.
- #37727 (unmanaged plugins, breaking) is open; if merged it can change `get()`/`del()` behavior and the assumption "all plugins under site/pack/core/opt are managed", which init.lua `run_cmd`/colorscheme code hard-codes (`stdpath("data").."/site/pack/core/opt/"`, init.lua:84,197). Re-verify on the 0.13 RC.
- Perf PRs #42107/#42108 change how managed plugins are located/loaded; our `state.load` uses `vim.cmd.packadd(name)`, which should keep working; re-run `scripts/bench-startup.sh` on 0.13.
- Open question for coordinator: do we want pkg.json in the bvim repos at all (low value today: only `engines` has an effect) or wait for part 3 (`deps` ordering) to decide? Recommendation: add a minimal `engines`-only manifest after 0.13 ships, nothing before.
- Not verified here: actual 0.13 nightly runtime behavior (docs and source read only; nvim 0.13 not installed per brief).
