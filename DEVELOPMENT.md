# BeastVim — Development Guide

A reference for benchmarking, profiling, and validating changes to BeastVim's libs and plugins. Two-tier system: **headless component benches** for unit-level perf, and **wezterm-driven UX benches** for end-to-end input-to-paint latency.

> Everything in this guide is read-only background reading until you change code that touches a benched lib. Then the relevant bench is mandatory.

## Where to read next

| Topic | File |
|---|---|
| Writing and running specs (`make test`) | [`docs/development/testing.md`](docs/development/testing.md) |
| Bench contract, what each bench measures, workflow recipes | [`docs/development/benchmarking.md`](docs/development/benchmarking.md) |
| wezterm UX harness deep-dive, leak diagnostic, git backend A/B | [`docs/development/bench-ux.md`](docs/development/bench-ux.md) |
| When (and when not) to use `defer` on event triggers | [`docs/development/lazy-loading.md`](docs/development/lazy-loading.md) |
| How to write a new bench from scratch | [`docs/development/writing-benches.md`](docs/development/writing-benches.md) |
| Term definitions (key-to-paint, growth indicator, marktree, …) | [`docs/development/glossary.md`](docs/development/glossary.md) |

## Logging message convention

BeastVim code logs through the `Log` global (core: `lua/beast/log/`, set up first in `beast.setup`; a lib does `local log = Log.get(M.meta.name)`). Design: [`docs/dev-specs/log-init-v0.13.0.md`](docs/dev-specs/log-init-v0.13.0.md). Every entry is `log.<level>(message, context)`; time, pid, lib, `file:line` are added for you.

**1. Message: short, constant, greppable**
- A fixed phrase, lowercase, no trailing period, at most about 60 characters: `"source failed"`, `"picker opened"`, `"index stale, rebuilding"`.
- Say what happened, not why or with what. Variable data never goes into the message (no `string.format`, no `..` concatenation); it goes into the context table.
- One event, one entry, one line. No newlines in the message.
- Get the logger once, at the top of the module, on the main thread: `Log.get` cannot create a logger inside a fast event (uv callback).
- Call the logger as a plain statement. `return log.warn(...)` is a tail call that removes your frame, so the entry shows your caller's line (and its spam key); `pcall(log.warn, ...)` shows `?`.

**2. Context: one flat table of `key = value`**
- Keys are `snake_case`, values are scalars or short strings. Reuse these names so logs can be grepped across libs:

| Key | Meaning |
|---|---|
| `err` | the error, **whole** (see section 3) |
| `code` | process exit code or errno |
| `ms` | duration in milliseconds |
| `n` | a count (or a specific one: `files`, `items`) |
| `path` | absolute file path |
| `src` | finder source, plugin or server name |
| `cmd` | command name (first element only, never the full argv with secrets) |
| `buf`, `win`, `tab` | handles |
| `name`, `names` | a plugin or lib name, or a comma-separated list (packer: never the download URL, `src` there is an address) |
| `trigger`, `detail` | what caused a lazy load (`event`, `cmd`, `keys`...) and its argument (event name, command, key) |

- Never log secrets: tokens, API keys, passwords, full environment, or full argv of authenticated commands (gitlab, github, review agents).

**3. Errors: pass the whole error, never shorten it**
- Log an error where you catch it, with the complete error value, so a bug that cannot be reproduced still has its traceback:
  `local ok, err = pcall(fn); if not ok then log.error("fn failed", { err = err }) end`
- **Do not truncate, summarize or `vim.inspect` an error down yourself.** Long error text is the most valuable thing in the log. `Log` stores entries of any realistic size whole (up to `max_entry`, 256 KB) and keeps them intact when several nvim processes write at once.
- If one place spams the same error, `Log` keeps the first 5 per second per call site and collapses the rest into one `suppressed ... dropped=N` line. Do not add your own dedup, and do not log the same failure from a retry loop: log the episode once with a count.

**4. Level**
- ERROR = a failure you caught and swallowed. WARN = fallback or degraded path. INFO = lifecycle, once per user action. DEBUG = inputs and decisions, off by default. TRACE = noisy detail, off by default.
- Diagnostics go to the log; Toast is only for messages meant for the user.

**5. Efficiency**
- Never log from hot paths: statusline, scroll, decoration providers, `on_key`, per-redraw callbacks. A bench result must not depend on logging: hot paths never log, and `BEAST_LOG=*=off` silences every lib when you need to be sure.
- A call below the current level must cost nothing: keep context small, and guard anything expensive: `if Log.enabled(log, vim.log.levels.DEBUG) then log.debug("items", { sample = vim.inspect(items, { depth = 2 }) }) end`.
- Never log inside a loop over items; log once with a count.
- Always go through `Log`; never write to a raw `vim.log` logger or to `beast.log` yourself. `vim.log` has no cross-process lock and writes through C stdio, so an entry stays whole only below its 4096-byte buffer (measured with 4 nvims x 300 lines: 0/1200 corrupted at 4000 bytes or less, 1014/1200 at 4090), and it adds a local-time `[START]` line per logger. `Log` writes every entry with one `uv.fs_write` on an `O_APPEND` fd (measured atomic up to 2 MB), so entries stay whole next to other nvims and `beast.log` holds nothing but UTC entries.

## Prerequisites

| Tool | Purpose | Install | Required? |
|---|---|---|---|
| `nvim` (≥0.11) | Run the editor under test | — | Yes |
| `wezterm` | Drive end-to-end UX benches | `brew install --cask wezterm` | UX benches only |
| `hyperfine` | **Wall-clock startup benchmarking** (trust this over `--startuptime`) | `brew install hyperfine` | `bench-startup.sh` (highly recommended) |
| `sudo` access to `purge` | True cold-cache startup runs on macOS | built-in | `bench-startup.sh cold` only |

`bench-startup.sh` works without `hyperfine` but only reports nvim-internal time (`--startuptime`), which excludes dyld/exec cost and undercounts true cold start by 300–400 ms on macOS. With `hyperfine` installed, the script appends a wall-clock section and exports results as JSON to `~/.cache/beast-bench/startup-<APP>-<MODE>-<TIMESTAMP>.json` for trend tracking. **Treat the hyperfine numbers as authoritative.**

## Quick start

```sh
# 1. Daily-ish: is startup still healthy?
./scripts/bench-startup.sh

# 2. Before merging: do the specs and component benches pass?
make test
for f in scripts/bench-*.lua; do
  nvim --clean --headless -l "$f" || echo "FAIL: $f"
done

# 2b. Type check (lua-language-server from Mason; CI runs the same command)
VIMRUNTIME="$(nvim --clean --headless +'lua io.stdout:write(vim.env.VIMRUNTIME)' +q 2>&1)" \
  ~/.local/share/BeastVim/mason/bin/lua-language-server --check . --checklevel=Warning

# 3. After any plugin / autocmd / extmark change: is UX latency healthy?
LOAD_USER_CONFIG=1 NVIM_APPNAME=BeastVim FIXTURE_LANG=lua FIXTURE_GIT=1 \
  ./scripts/bench-ux.sh all
```
