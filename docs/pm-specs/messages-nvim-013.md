---
name: messages-nvim-013
description: Neovim 0.13 upgrade of the messages lib - drop the 0.12 path and make a failed message-UI startup visible in the log
generated: 2026-12-23
---

# Summary

The message UI (long messages, the pager, error and search toasts) already works on Neovim 0.13. This spec removes the leftover code that only served Neovim 0.12, and makes sure that if Neovim changes the message UI again and it fails to start, the reason is written to the log instead of vanishing. What you see day to day does not change.

Covers proposals P1 and P2 of `nvim-0.13/proposals/messages.md`. P3 (progress messages as toasts) is deferred.

---

# Problem

Two small things, both about maintenance rather than daily use:

- The message setup still contains a translation layer for Neovim 0.12, which BeastVim no longer supports. It is dead code that nobody tests, and it hides what the setup really does on 0.13.
- If Neovim's experimental message UI changes its settings again, BeastVim quietly falls back to the old message prompt. Nothing says why. The only trace is a health-check line saying the router is not installed.

## Why now

Neovim 0.13 is the floor for the other libs already reviewed (explorer, finder, git). Keeping 0.12 code in this one lib is inconsistent, and the last message-UI change (it broke startup once) shows the failure is likely to come back.

---

# Changes

## Change 1 - Drop the 0.12 path (P1)

**Today**: setup builds the message UI settings, and on 0.12 rewrites them into an old shape. The health check says "Neovim 0.12+ required" and does not show the message timeout.

**After**: one path, written for 0.13. The message timeout comes from the editor's own message options. The health check requires 0.13 and shows the timeout in effect.

```
:checkhealth beast.libs.messages

  beast.libs.messages
  - OK Neovim >= 0.13
  - OK vim._core.ui2 available
  - OK Message router installed
  - OK Message timeout 4000 ms (messagesopt)
  - OK Toast available
  - cmdheight = 0
```

Behavior unchanged for the user on 0.13: long messages still collapse with a `[+x]` marker, the pager opens with `g<`, errors and warnings are still toasts, and a message disappears after 4 seconds. On 0.12 the message UI falls back to the legacy prompt instead of working (0.12 is no longer supported).

## Change 2 - Log why the message UI failed to start (P2)

**Today**: if the message UI cannot start, the old prompt is used and nothing is recorded.

**After**: the same fallback, plus one warning line in the log naming the error.

```
log (messages, WARN):
  ui2 enable failed, using the default message UI: <error text>
```

Normal startup is unchanged: no log line, no toast. The new line only appears in the failure case.

### Scenarios

#### 1 - Normal startup on 0.13

```
Step 1: Start Neovim 0.13
  No message about the message UI appears. Log has no "ui2 enable failed" line.

Step 2: :echo a 40-line list, then g<
  First lines with a [+x] marker, then the pager. Same as before this change.

Step 3: /zzzz
  Toast "Pattern not found: zzzz" (title Search). Same as before.
```

#### 2 - The message UI cannot start (for example a future Neovim renames a setting)

```
Step 1: Start Neovim
  Startup finishes normally, with the legacy message prompt (no toasts for errors).

Step 2: Open the log
  A WARN line: "ui2 enable failed, using the default message UI: <error text>"

Step 3: :checkhealth beast.libs.messages
  WARN "Message router not installed". The log line explains why.
```

#### 3 - Health check on 0.13

```
Step 1: :checkhealth beast.libs.messages
  Shows OK for 0.13, ui2, router, the timeout in effect (4000 ms), and Toast.
```

---

# Behavior Rules

- No change to which messages become toasts, their titles, levels or text.
- No change to the message window look, the timeout default (4000 ms) or the pager keys.
- The log line appears only on failure, and only once per startup.
- The failure fallback stays: the editor still starts, with its normal message prompt.

---

# Success Criteria

- [ ] On Neovim 0.13 every message behaves exactly as before (long message with `[+x]`, `g<` pager, search toasts, error toasts).
- [ ] `:checkhealth beast.libs.messages` shows the timeout in effect.
- [ ] A forced start failure writes one WARN log line and the editor still starts.
- [ ] The message-lib tests pass (15 before, plus the new ones).
- [ ] The messages row in the 0.13 upgrade tracker is `done`, with P3 and the rejected items noted.
- [ ] No bench regression (the lib has no bench: nothing on a hot path changes).

---

# Out of Scope

- Progress messages shown as toasts (P3): needs a shared change with the toast lib and a check of what a progress message contains. Deferred until after the toast review.
- The `pager:<CR>` key, changes to message highlights, and anything the review rejected (see the proposals file).
- Other libs that still check for Neovim 0.12 (treesitter, lsp health): they are reviewed in their own runs.
