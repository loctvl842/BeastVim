---
name: git-nvim-013
description: Neovim 0.13 upgrade of the git lib - drop pre-0.13 shims, use the new autocmd key, and show notices as Toasts with errors in the log
generated: 2026-12-22
---

# Summary

The git lib (hunk signs, preview, stage and reset, blame) already works on Neovim 0.13. This upgrade makes 0.13 the floor for it, removes three leftovers from older Neovim versions, and moves its messages to the same Toast notices the rest of the config uses, with failures also written to the log. Day to day nothing changes except how a handful of notices look.

Source: `nvim-0.13/proposals/git.md`, proposals P1, P2 and P3 (all adopted). P4 (one shared git watcher for git, explorer and statusline) is a split-out with its own spec and is not in this one.

---

# Problem

- **Leftovers for older Neovim.** The lib still carries code that checks which Neovim it runs on (an old diff function name, an old name for the system library) and an old key name when it registers three event handlers. The old key is deprecated in 0.13: it still works, but it will start warning.
- **Messages look different from the rest of the config.** When you stage a hunk with nothing under the cursor, or blame fails, the message comes out as a floating notice with prefixes that differ per place (`[beast.git] ...`, `beast.libs.git: ...`, `beast.libs.git.blame_view: ...`, `beast.git`). The rest of BeastVim shows notices as Toasts with a clear title.
- **Failures leave no trace, and the lib says nothing about what it is doing.** When a git command fails (stage, unstage, blame parse, `git show`), the message appears for a few seconds and is gone. Other failures are swallowed silently (the diff failing, a buffer that cannot be watched). When signs look wrong there is nothing to look up in the log to see which repo was resolved, whether a git command failed, or what was staged.

## Why now

0.13 is the reason to re-read every lib. The old key name is the only thing in this lib that 0.13 deprecates, and fixing it needs 0.13 as the floor. The shims go away for the same reason. The notice cleanup is the one standing gap against the project rules, and the explorer already did the same cleanup.

---

# Changes

Shipping order, smallest and safest first. Each change becomes one phase of the dev spec.

## Change 1 - Remove older-Neovim leftovers (proposal P2)

**Today:** the lib checks at load time whether a newer or older diff function exists and picks one, and picks between two names for the system library. The health check reports which diff function was chosen.

**After:** the lib uses the 0.13 diff function and system library directly. The health check still reports the diff backend (one fixed line).

Behavior unchanged. Signs, previews and blame look and perform the same (no bench regression: same diff engine).

## Change 2 - Use the new event-handler key (proposal P1)

**Today:** three event handlers use the old key name: the hunk preview closing when you leave the buffer, the preview closing when the cursor moves, and the blame side window closing when its file is closed.

**After:** the same three handlers use the 0.13 key. Behavior unchanged.

## Change 3 - Toast notices and a log for failures (proposal P3)

**Today:** notices come out as floating notices from the old notification stack, with a different prefix depending on where they come from. The 27 places that can show one (14 direct calls plus the shared helper used by 13 stage, unstage and reset paths) are listed in the scenarios below. Errors disappear with the notice.

**After:** every notice is a Toast titled **Git**, same wording without the prefixes, same level (info, warn, error). Failures (a git command failing, a blame result that cannot be read, `git show` failing) are also written to the log with the reason. The current-line blame toggle and the blame float keep their wording.

```
BEFORE (floating notice, prefix differs per source)

  ┌────────────────────────────────┐
  │ [beast.git] no hunk under cursor│
  └────────────────────────────────┘

AFTER (Toast, one title)

  ┌─ Git ──────────────────────────┐
  │ No hunk under cursor           │
  └────────────────────────────────┘
```

Repeating the same notice quickly merges into one Toast with an `x2` badge, as for every other Toast.

**Outcome of the check:** Toast joins a message into one row, so the three-line blame result (short hash and author, mail and date, summary) cannot keep its three lines. That one notice keeps the floating notice with the title "Git blame (line N)", as this spec allows. Every other notice is a Toast.

## Change 4 - A diagnostic log for the lib (proposal P3, logging part)

**Today:** the git lib writes nothing to the log.

**After:** the lib writes short entries so a wrong sign or a failed action can be diagnosed from the log without reproducing it. Nothing changes on screen. What gets logged (levels follow the project convention, DEBUG is off by default):

```
INFO   hunk staged / hunk unstaged / hunk reset       (once per action: buffer, file, hunk count)
INFO   blame view opened                              (once per action)
DEBUG  repo resolved / not a repo                     (buffer, repo root or exit code)
DEBUG  attached / detached / attach skipped           (buffer, file, why it was skipped)
DEBUG  refetch on focus                               (how many buffers)
DEBUG  git show failed / no index entry               (exit code, file, git's message; normal for new files)
DEBUG  blame exited non-zero                          (exit code, git's message)
ERROR  diff failed                                    (the whole error; the lib shows no signs then)
ERROR  buffer subscribe failed                        (the buffer is detached)
```

Plus every failure that already shows a Toast (Change 3). Nothing is logged per keystroke, per cursor move or per redraw, and nothing inside a loop.

## Change 5 - Tracker row (last phase)

Update the git row in the Neovim 0.13 tracker to `in progress` with this PR and the planned shared-watcher scope, and record the deferred and dropped proposals with their reasons. No user-visible effect.

---

# Scenarios

Only Change 3 changes what the user sees. Numbering is continuous across the spec.

## 1 - Nothing under the cursor

```
Step 1: the cursor is on a line with no change; press the stage-hunk key
  Before: floating notice "[beast.git] no hunk under cursor"
  After:  Toast "Git" / "No hunk under cursor" (info)

Step 2: press the key again within a few seconds
  After:  the same Toast shows an x2 badge instead of a second Toast
```

## 2 - Stage fails

```
Step 1: git refuses to apply the patch (for example the index is locked)
  Before: floating notice "[beast.git] stage failed: <git message>", then gone
  After:  Toast "Git" / "Stage failed: <git message>" (error)
          and the same reason is written to the log with the file name
```

## 3 - Blame a line

```
Step 1: press the blame-line key on a committed line
  After:  unchanged: the floating notice "Git blame (line 42)" (Toast would join the three lines into one row)
            a1b2c3d  Ada Lovelace
            ada@example.com  2026-12-01 10:30
            fix: handle empty buffers
```

## 4 - Blame on an untracked file or an unattached buffer

```
Step 1: press the blame-line key in a file git does not track
  Before: floating notice "beast.libs.git: untracked or unresolved file"
  After:  Toast "Git" / "Untracked or unresolved file" (info)
```

## 5 - Blame side window cannot show a commit

```
Step 1: in the blame side window, press the show-commit key and git fails
  Before: floating notice "git show failed: <stderr>"
  After:  Toast "Git" / "git show failed: <stderr>" (warn), and the stderr is also in the log
```

## 6 - Toggle current-line blame

```
Step 1: press the toggle key
  After:  Toast "Git" / "Current-line blame: on", then "...: off" on the next press
```

## 7 - Open the hunk preview with a selection that has no hunk

```
Step 1: select lines with no change and open the preview
  Before: floating notice titled "beast.git": "No unstaged hunk in selection" (or staged, or "No hunk in selection")
  After:  Toast "Git" with the same wording
```

## 8 - Something looks wrong and you read the log

```
Step 1: signs are missing in a file; set the git log level to debug
Step 2: reopen the file and read the log
  After:  "repo resolved" with the repo root, or "not a repo" with git's exit code;
          "git show failed" or "no index entry" explains an untracked file;
          "diff failed" with the whole error if the diff itself broke
Step 3: stage a hunk
  After:  one INFO entry "hunk staged" with the file and the hunk count
```

## 9 - Edge: nothing else moves

```
Step 1: open a file, edit lines, stage a hunk, open the preview, open the blame side window
  After:  signs, staged tier, preview, blame text and window behavior are exactly as before;
          the preview and blame window still close when you move away or close their file
```

---

# Behavior Rules

- Notice level is preserved: info stays info, warn stays warn, error stays error.
- Notice wording is preserved (first letter capitalized to match other Toasts); only the prefixes go.
- Every failure that shows a notice also writes one log entry with a short fixed message and the reason as detail.
- Success and "nothing to do" notices are not logged.
- Neovim older than 0.13 is not supported for this lib after this change.

---

# Success Criteria

- [ ] All existing git tests pass (55 today) on 0.13.
- [ ] Hunk signs, staged signs, preview and blame look and behave exactly as before.
- [ ] No bench regression: diff bench stays at or under the baseline (20k lines 17.46 ms) and blame bench at or under 9.3 ms.
- [ ] The three event handlers use the 0.13 key; the hunk preview and the blame side window still close when expected.
- [ ] Every notice listed in scenarios 1 to 7, except the three-line blame result, appears as a Toast titled Git with the right level; repeated notices merge.
- [ ] Each failure scenario leaves a log entry with the reason, and scenario 8 can be answered from the log.
- [ ] No log entry is written per keystroke, cursor move or redraw; benches are unchanged with logging on and off.
- [ ] The git row in the tracker is updated in the same PR.

---

# Out of Scope

- **P4, one shared git resolver and watcher** across the git, explorer and statusline libs (fixes GitHub issue #21, markers not refreshing live in worktrees). Own spec, worktree and PR after this one merges: it touches three libs and an event contract.
- Using the string form of the buffer-write call, killing stale blame processes, a pinned blame window, and handling an interrupted wait: considered and rejected, see the proposals file.
- `autoread` needs no change in this lib (it already works); the `review` lib relies on it and is checked in its own review.
- The README and development guide still advertise an older Neovim floor; fixing that text is not part of this lib.
- Running `git config user.name` inside the repo (blame "You" substitution ignores a repo-local name): separate, not a 0.13 matter.
