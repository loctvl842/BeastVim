---
name: log-init-v0.13.0
description: Log lib - a global Log that every BeastVim lib uses to write one shared, rotated, searchable log file (on nvim 0.13 vim.log)
generated: 2026-12-10
---

# Summary
A new Log lib, available everywhere as the global `Log`, that any BeastVim lib uses to record what is worth knowing after the fact. All libs write to one log file with UTC timestamps, process id and the lib's name. The file is size-limited, compressed when rotated and kept for a configurable time (one week by default). This spec covers the Log lib only; adding log calls to each lib is handled lib by lib in later specs.

---

# Problem

When something goes wrong today the only evidence is a toast or a message that disappears after a few seconds. If you were not looking, or cannot make the bug happen again, there is nothing to investigate. Errors that BeastVim catches and ignores leave no trace at all. To debug, you add temporary toasts, reproduce, and remove them again.

## Why now
Neovim 0.13 ships a built-in file logger. It writes lines to a file but has no rotation, no process id, no per-lib levels and no viewer. BeastVim needs one lib that wraps it so every lib logs the same way before libs start adding log calls (later specs).

---

# Target Behavior

## The log file

```
~/.local/state/BeastVim/logs/
  beast.log          live, always appended to
  beast.log-1.gz     newest archive
  beast.log-2.gz
  ...
  beast.log-7.gz     oldest archive kept
```

## A log line

```
2026-12-10T08:12:03.412Z pid=8123 W finder  picker.lua:88  source failed  src=git_files code=128
2026-12-10T08:12:03.980Z pid=8123 E git     status.lua:41  parse error  err="bad porcelain line"
2026-12-10T08:12:04.015Z pid=8123 I session restore done  files=7 ms=31
```

Columns: UTC time with milliseconds (ISO 8601, ends in Z), process id, level letter (T D I W E), the lib that wrote it, source file and line (relative to the config), message, then `key=value` details.

## Start of every session

```
2026-12-10T08:10:00.101Z pid=8123 I beast   start  nvim=0.13.0 sha=40708c0 cwd=/Users/me/project
```

## STATE 1 - using Log from a lib

```
local log = Log.get("finder")          -- once, at the top of the lib

log.info("picker opened", { source = "git_files", n = 120 })
log.warn("source failed", { src = "git_files", code = 128 })
log.debug("query", { text = "init" })   -- only written if finder is at debug

```

`Log` is a global, like `Toast`, so libs do not require anything. The lib name given to `Log.get` is what appears in the line and what `:BeastLog` and `BEAST_LOG` filter on.

─────────────────────────────────────────
## STATE 2 - settings

```
Log setup options (all optional):
  level        = "info"                    default level for every lib
  levels       = { finder = "debug" }      per-lib override
  rotate       = true                      rotate, prune and compress archives after startup
  rotate_size  = 5 * 1024 * 1024           rotate at startup when beast.log is bigger
  keep_days    = 7                         delete archives older than this
  keep_max     = 7                         never keep more archives than this
  compress     = true                      gzip archives
  max_entry    = 256 * 1024                longest entry kept whole; longer is cut with a marker
  spam         = { burst = 5, window_ms = 1000 }   repeats from one place are collapsed (burst = 0 turns it off)
```

─────────────────────────────────────────
## STATE 3 - viewing with :BeastLog

```
:BeastLog              open beast.log in a split, cursor at the end
:BeastLog finder       only lines from the finder lib
:BeastLog level=W      only warnings and errors
:BeastLog pid=8123     only one nvim instance
:BeastLog archives     pick an archive (.gz) and open it
:BeastLog set finder debug     change a lib's level now (until restart)
```

## STATE 4 - controlling levels at startup

```
BEAST_LOG=finder=debug,*=info nvim
```

Default level for every lib is INFO. `*` sets all libs. Levels: trace, debug, info, warn, error, off.

---

# Scenarios

## 1 - A bug happened and you did not see it

```
Step 1: Earlier today something silently failed in git status.
Step 2: You notice stale git signs and run :BeastLog level=E.
  You see the error line with time, file:line and the reason.
Step 3: You run :BeastLog pid=8123 to see everything that instance did around that time.
```

## 2 - A lib writes a line with details

```
Step 1: A lib calls log.warn("source failed", { src = "git_files", code = 128 }).
Step 2: beast.log gets one line with time, pid, W, the lib name, file:line,
  the message and src=git_files code=128.
Step 3: A log.debug call from the same lib writes nothing while the lib is at info.
```

## 3 - A caught failure is recorded explicitly

```
Step 1: A lib catches an error with its own pcall and calls log.error("fn failed", { err = err }).
Step 2: beast.log gets an ERROR line with time, pid, E, the lib name, the file:line of
  that log.error call, the message and err=...
```

## 4 - Turn up detail for one lib

```
Step 1: You start with BEAST_LOG=finder=debug.
  finder writes debug lines; everything else stays at info.
Step 2: In a running session you run :BeastLog set finder trace.
  finder now writes trace lines. After restart it is back to debug.
```

## 5 - Two nvim instances at once

```
Step 1: Two nvims are open in different projects.
  Both append to beast.log. Lines carry different pid values.
Step 2: :BeastLog pid=<one> shows only that instance.
```

## 6 - The log grows past 5 MB (rotation)

```
Step 1: You start nvim and beast.log is 6 MB.
Step 2: Shortly after startup, in the background (the editor stays responsive):
  - archives older than keep_days (7), and any beyond keep_max (7), are deleted
  - beast.log-N.gz is renamed to beast.log-(N+1).gz, newest number last
  - the content of beast.log is saved as beast.log-1.gz (compressed in the background)
  - beast.log is emptied; a fresh session begins
Step 3: Another nvim that was already open keeps logging into the same beast.log without losing lines.
```

## 7 - Compression is unavailable or fails

```
Step 1: gzip is missing, or fails.
Step 2: Rotation still empties beast.log and keeps the content uncompressed,
  an ERROR line says why, and the next startup tries again.
```

## 8 - Opening an archive

```
Step 1: :BeastLog archives lists beast.log-1.gz ... with sizes and dates.
Step 2: Selecting one opens it as readable text (read-only view).
```

## 9 - A very long error is kept

```
Step 1: A lib logs an error whose message with traceback is 100 KB.
Step 2: beast.log contains the whole entry on one record, byte for byte, even while
  another nvim is writing to the same file.
```

## 10 - Something spams the log

```
Step 1: A bug makes one place in the code log the same error 1000 times in a second.
Step 2: beast.log has the first 5 entries in full, then one line:
  suppressed  dropped=995 key=finder:picker.lua:88
Step 3: Errors from other places in the code are not affected.
```

## 11 - Log file cannot be written

```
Step 1: The log folder is read-only or the disk is full.
Step 2: Neovim keeps working normally. One toast says logging is disabled for this session.
  No repeated toasts.
```

---

# Behavior Rules

- Levels mean: ERROR = a failure that was caught and ignored, WARN = fallback or degraded behavior, INFO = lifecycle (start, restore, attach, job finished), DEBUG = inputs and decisions in non-hot paths, TRACE = noisy detail.
- Default level is INFO for every lib. TRACE and DEBUG are opt-in.
- Toasts and notifications stay for messages meant for the user. Diagnostics go to the log. Log does not itself capture toasts, notifications or neovim messages; each of those libs opts in through its own spec.
- Hot paths (statusline, scrolling, key-to-paint) never log, at any level. Benchmarks and specs run with logging off.
- Rotation is checked at startup only. A nvim session that stays open for days can push beast.log past 5 MB until the next start.
- Retention is configurable: keep_days (default 7, by file modified time) and keep_max (default 7 archives). The 5 MB size is rotate_size. Settings are read once at startup.
- Each lib's logger writes its own "logging initiated" line when it first writes, so a session contains one such line per active lib. This is expected.
- Lines are appended whole; lines from different nvims never merge into each other, whatever their size.
- Long entries (an error with a traceback, even 100 KB) are written in full. Only beyond max_entry (256 KB) is an entry cut, ending with `...[truncated]`.
- If one place in the code keeps logging the same thing, only the first few entries per second (5) are kept; the rest are dropped and counted in one `suppressed ... dropped=N` line. Repeats from one spamming source are allowed to be lost; the first occurrences are never lost.
- All times are UTC, regardless of the machine's time zone.
- The "logging initiated" line written by neovim itself uses local time; this is the only exception.
- Timestamps are in every line, so archives need no dates in their names. Order is by number: 1 is newest.

---

# Success Criteria

- [ ] Every line shows UTC time (ms, ISO 8601 with Z), pid, level, lib, file:line, message and details
- [ ] Two nvim instances write to one file without corrupted lines, including entries of 100 KB or more
- [ ] A 100 KB error message is stored whole
- [ ] 1000 identical entries from one place produce 5 lines and one suppressed summary; other places are unaffected
- [ ] `Log` is a global available to every lib without a require
- [ ] `Log.get(name)` returns a logger with trace, debug, info, warn, error; each lib has its own level; `Log.enabled(logger, level)` tells whether a level would be written
- [ ] An explicit `log.error(...)` after a lib's own pcall appears as an ERROR line pointing at the calling line
- [ ] keep_days, keep_max, rotate_size, compress, level and levels are settings
- [ ] A start line records nvim version, BeastVim version, pid and folder
- [ ] BEAST_LOG sets levels per lib at startup; `*` sets all
- [ ] :BeastLog opens, filters by lib, level and pid, changes levels, and opens archives
- [ ] Starting with a file over 5 MB produces beast.log-1.gz and an empty beast.log, older archives shifted up
- [ ] Archives older than 7 days or beyond 7 files are gone after startup
- [ ] Rotation does not noticeably delay startup
- [ ] No log calls exist in statusline, scroll or key-to-paint code
- [ ] Benchmarks run with logging off and show no regression
- [ ] A read-only log folder does not break neovim and shows at most one toast

---

# Out of Scope

- Adding log calls to each lib. This is done one lib at a time in later specs.
- Mirroring toasts, notifications and neovim error messages into the log. This belongs to the toast, notify and messages libs, each in its own spec.
- Keeping recent debug lines in memory and dumping them when an error happens (a later spec).
- Rotation of a long-running session (size is checked at startup only).
- Neovim's own log (nvim.log) and the LSP log; they stay separate.
- Sending logs anywhere off the machine.
