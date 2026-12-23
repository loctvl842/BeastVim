---
name: finder-async-requests
description: The finder's GitHub, GitLab and git requests are started and cancelled the Neovim 0.13 way, so a cancelled request never answers late, and an unexpected failure shows up instead of leaving the picker waiting
generated: 2026-12-23
---

# Summary

Every time the finder asks GitHub, GitLab or git for something (a search, the files of a pull request, a commit, the preview of an issue) it starts a small background request, and stops it when you no longer need the answer. This spec moves all of those to the cancellation mechanism that Neovim 0.13 ships with. For you it looks the same, with one visible difference: if a request fails in an unexpected way, the finder now says so and stops waiting.

---

# Problem

The finder stops a request by hand: every layer that starts one also remembers a "cancelled" flag and has to check it before using an answer. This has worked, and nothing is visibly broken today, but it has two costs.

- **A late answer is easy to let through.** A cancelled request can still call back with an answer, and every caller has to remember to ignore it. A new request type, or a missed check, shows a stale result in the wrong picker.
- **An unexpected failure is invisible.** If something inside a request goes wrong in a way nobody planned for (a program answers with something odd, a bug), the picker keeps its "loading" spinner and never says why. Nothing is written to the log either.

## Why now

Neovim 0.13 includes a built-in way to run background work that can be cancelled as a whole: closing a task stops its program and everything it started. It makes both problems go away in one place instead of in every caller, and it is the mechanism the rest of Neovim is moving to. The first finder PR for 0.13 is merged; this is the one piece that was split out because it changes how every request is made.

---

# Changes

The changes ship in this order, one phase each. All of them keep what you see unchanged, except Change 6.

## Change 1 - One shared way to run a request

**Today:** each request starts its own program and returns a handle with a "stop" button.
**After:** there is one shared way to run a request in the background and to stop it. It brings two rules every request then gets for free: the answer is handed over only if the request was not cancelled, and a failure inside it is caught, written to the log and handed over as an error. Behavior unchanged.

## Change 2 - GitHub requests

**Today:** searching pull requests and issues, the files and commits of a pull request, one commit, the preview of an item, and the "rate limit resets in N seconds" hint are separate requests with their own stop handling.
**After:** they run on the shared mechanism. The rate limit hint is asked inside the same request as the search, so cancelling the search also cancels the hint. Behavior unchanged.

## Change 3 - Lists that arrive page by page

**Today:** files and commits of a pull request or merge request are read three pages at a time, one request starting the next.
**After:** the same pages are read one after another in a plain loop. Cancelling stops the page being read and no further page is started. Behavior unchanged (same pages, same "more than shown" note).

## Change 4 - GitLab requests

**Today:** a GitLab search can be several steps (find who `@me` is, search, then check that a named user exists when the answer is empty), and the preview of an item asks for two things at once.
**After:** the steps read in order inside one request, the two preview requests run at the same time, and cancelling anything cancels all of them. Behavior unchanged.

## Change 5 - Local git requests

**Today:** the commit list, a commit and a branch diff run `git` with their own stop handling.
**After:** they run on the shared mechanism. Behavior unchanged.

## Change 6 - Everything that cancels, and unexpected failures

**Today:** closing the picker, going back in a chain, moving over another row, or typing another search stops the running request with a "stop" call, and callers ignore a late answer. If a request fails in an unexpected way, nothing tells you.
**After:** all of these cancel through the shared mechanism, and a late answer cannot arrive at all. An unexpected failure is shown in the same place a normal failure is shown, with a plain message, and the details are in the log.

```
STATE 1 - an unexpected failure while searching pull requests:

┌ Pull Requests - o/n ──────────────────────┐
│ > bug                                     │
├───────────────────────────────────────────┤
│ GitHub could not run this search:         │
│ Something went wrong asking GitHub.       │
│ Details are in :Beast log finder          │
└───────────────────────────────────────────┘

─────────────────────────────────────────
STATE 2 - the same failure in the preview of an item:

  Something went wrong asking GitHub.
  Details are in :Beast log finder

─────────────────────────────────────────
STATE 3 - the same failure after pressing the key to open the files of a pull request:

  ┌─ Finder ──────────────────────────────────────┐
  │ Something went wrong asking GitHub.           │
  └───────────────────────────────────────────────┘
```

The exact wording is for you to confirm on review.

### Scenarios

#### 1 - Typing over a running search

```
Step 1: Open the pull request picker and type "bug".
  A search starts, the list shows "loading".

Step 2: Before it answers, change the text to "bugfix".
  The first search is stopped. Only the answer for "bugfix" is ever shown.
```

#### 2 - Closing the picker while it loads

```
Step 1: Open the pull request picker, then press Esc while it is still loading.
  The picker closes. Nothing is left running, and no answer shows up later in
  another picker or in a toast.
```

#### 3 - An unexpected failure (new)

```
Step 1: A request fails in a way the finder does not know (for example the
        program answers with something unreadable).
  The picker shows the plain message instead of a spinner that never ends.

Step 2: Run `:Beast log finder level=E`.
  The log line says which request failed and why.

Step 3: Type another search.
  It works as normal: one failed request does not break the picker.
```

#### 4 - Going back in a chain while it waits

```
Step 1: From the pull request picker open the commits of a pull request.
  The spinner shows while the commits load.

Step 2: Press the key that goes back before they arrive.
  You are back in the pull requests with your row selected. The commits never
  open afterwards.
```

---

# Behavior Rules

- A request that was cancelled never delivers an answer, not even a late one.
- Cancelling a request also cancels everything it started (a second page, a second request, a hint).
- Cancelling stops the program that was running (`gh`, `glab` or `git`).
- A failure the finder expects (not logged in, rate limit, not found) looks exactly as it does today.
- An unexpected failure is shown as a plain message in the place a normal failure is shown, and is written to the log with the whole error. It never leaves a spinner running.
- One failed request does not stop the next one from working.
- Nothing about how fast results appear changes.

---

# Success Criteria

- [ ] Behavior unchanged for the GitHub, GitLab and git pickers, their previews and their chains.
- [ ] Typing over a running search shows only the answer of the last search.
- [ ] Closing a picker or going back while a request runs leaves no answer arriving later.
- [ ] A cancelled request leaves no `gh`, `glab` or `git` process running.
- [ ] An unexpected failure shows a plain message in the picker, preview or toast, and `:Beast log finder level=E` has an entry with the whole error.
- [ ] The finder tests pass, including the chain and preview specs, on repeated full runs.
- [ ] No bench regression: matcher full scan under 80 ms and subset under 50 ms.

---

# Out of Scope

- The blocking login check when a GitHub or GitLab picker opens (it stays as it is, with its Ctrl-C and 5 second limit from the first PR).
- Language-server requests: cancelling a stale one when you keep typing is not part of this change.
- Searching files and live grep: they run `fd` and `rg` through a different path and are not touched.
- Any change in what GitHub, GitLab or git are asked for, or in how answers are shown.
