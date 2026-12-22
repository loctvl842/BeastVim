---
name: finder-nvim-013
description: The finder keeps working the same on Neovim 0.13, handles Ctrl-C while it checks GitHub or GitLab, reports problems like the rest of BeastVim, and leaves a trace in the log
generated: 2026-12-22
---

# Summary

The finder (files, live grep, buffers, help, git, GitHub, GitLab, LSP results) is reviewed against Neovim 0.13. Almost everything stays exactly as it is. A few things change for the person using it: pressing Ctrl-C while the GitHub or GitLab picker is opening no longer ends in an error, the finder's problem messages look and sound like the rest of BeastVim, its failures are written to the shared BeastVim log, its windows survive `:only`, and the project folder it works in follows the file you are in. The rest are clean-ups with no visible change.

---

# Problem

Neovim 0.13 changes a few things the finder relies on, and the review found five places where the finder is behind the rest of BeastVim or not ready for them.

- **Ctrl-C ends in an error.** Opening the GitHub or GitLab picker first checks that you are logged in, and waits for the answer. On Neovim 0.13, pressing Ctrl-C during that wait stops the check with a red error and a stack trace instead of just cancelling. The GitHub check also has no time limit, so a `gh` that never answers freezes the editor until you press Ctrl-C.
- **Messages look different.** A few problems ("no file-finder program found", "no language server supports this", "live grep needs ugrep or ripgrep") appear as plain Neovim messages with a `beast.finder` prefix. Every other message in the finder, and in the rest of BeastVim, is a toast.
- **Failures leave no trace.** When live grep cannot build its search index, the finder quietly searches the whole folder instead, slower, and nothing says why. When GitHub or GitLab answers with an error you see a toast, but nothing is written anywhere you can look at later.
- **The finder can be torn apart.** If something runs `:only` while the picker is open, the list and preview windows close and the picker is left half built.
- **"Which folder am I in" has two answers.** The finder picks its search folder from the project of the current file, but some of the text it draws (the paths shown in a list) falls back to whatever folder Neovim happens to be in at that moment.

## Why now

Neovim 0.13 is now the version BeastVim runs on, and it adds `:bcd` (a folder per file) which is how the editor now follows the file you are in. The same release changes how Ctrl-C behaves while waiting for a program, so the first item would turn into a visible error. The rest are small inconsistencies that are cheapest to fix in one pass.

---

# Changes

The changes ship in this order, one phase each. All of them are small. Change 9 (a larger rework of how GitHub, GitLab and git requests are cancelled) is a separate spec.

## Change 1 - A test run you can trust (P5)

**Today:** one test of live grep ("opens the selected match on Enter") failed once in a full run of the finder tests and passed three times when run alone. The failing run shows a clock jump, so it is probably the machine sleeping, not a bug.
**After:** the cause is found. If it was the clock jump, nothing changes and this item is closed as "not a bug". If the test can really time out on a slow run, it waits for the result instead of for a fixed time. Behavior unchanged for the user either way.

## Change 2 - Drop old-version leftovers (P2, P3)

**Today:** the finder still carries fallbacks for Neovim versions older than 0.13 and uses an option name (`buffer`) that 0.13 marks as old.
**After:** the fallbacks are removed and the new option name is used. Behavior unchanged. From here on the finder needs Neovim 0.13.

## Change 3 - One answer for the project folder (P4)

**Today:** rows in the list show each path relative to a folder. For rows that do not carry their own folder, that folder is whatever Neovim is currently in, which can differ from the project the picker was opened for if you switch files while results are still arriving.
**After:** those rows use the project of the file, the same folder the finder searches in. Normal use looks the same.

```
STATE 1 - picker opened from a file in project "alpha":

  ┌ Files ───────────────────────────┐
  │ > con                            │
  ├──────────────────────────────────┤
  │ lua/config.lua                   │   paths relative to "alpha"
  │ lua/config/defaults.lua          │
  └──────────────────────────────────┘
```

The list shows the same paths before and after the change. It only differs in the odd case above, where it used to show the wrong folder.

## Change 4 - Ctrl-C while GitHub or GitLab is checking you (P10)

**Today (Neovim 0.13):** you press the key for pull requests, issues, merge requests or GitLab issues. While the finder checks that you are logged in, pressing Ctrl-C shows an error with a stack trace. On the GitHub side the wait has no time limit.

```
STATE 1 - Ctrl-C during the login check (today):

  E5108: Error executing lua: ... interrupted
  stack traceback:
      ... (several lines)
  Press ENTER or type command to continue
```

**After:** Ctrl-C cancels quietly. No picker opens, no error, no message. Both the GitHub and the GitLab check give up after 5 seconds with a clear message instead of waiting forever.

```
STATE 2 - Ctrl-C during the login check (after):

  (nothing: the keypress is simply cancelled, you are back in your buffer)

─────────────────────────────────────────
STATE 3 - the program does not answer within 5 seconds (after):

  ┌─ Finder ──────────────────────────┐
  │ GitHub did not answer in time     │
  └───────────────────────────────────┘
```

The exact wording of the timeout message ("GitHub did not answer in time" and the GitLab equivalent) is for you to confirm on review.

### Scenarios

#### 1 - Cancelling the login check

```
Step 1: In a GitHub repository, press the key for pull requests.
  The finder starts checking that you are logged in.

Step 2: Press Ctrl-C before it answers.
  Nothing opens. No message. Your window is exactly as before.

Step 3: Press the pull request key again and wait.
  The picker opens normally.
```

#### 2 - The login program hangs

```
Step 1: Press the key for pull requests while `gh` is not answering.
  The editor waits.

Step 2: Wait five seconds without pressing anything.
  A toast says GitHub did not answer in time. The picker does not open.
  The editor is usable again.
```

#### 3 - Not logged in (unchanged)

```
Step 1: Press the key for pull requests when you are not logged in.
  A toast says "Run `gh auth login` first". Same as today.
```

## Change 5 - Problems as toasts, and a trace in the log (P1, P13)

**Today:** four messages appear as plain Neovim messages with a `beast.finder` prefix, and finder failures are not recorded anywhere.

```
STATE 1 - today:

  beast.finder.lsp: no client supports textDocument/definition
  beast.finder: ug (ugrep) or rg (ripgrep) is required for live_grep
  beast.libs.finder: no file-find binary (fd, rg, find)
  beast.libs.finder: query has no source
```

**After:** the same four problems are toasts titled "Finder", without the prefix.

```
STATE 2 - after:

  ┌─ Finder ──────────────────────────────────────┐
  │ No language server supports this request      │
  └───────────────────────────────────────────────┘
  ┌─ Finder ──────────────────────────────────────┐
  │ Live grep needs ugrep or ripgrep installed    │
  └───────────────────────────────────────────────┘
  ┌─ Finder ──────────────────────────────────────┐
  │ No file finder found (fd, rg or find)         │
  └───────────────────────────────────────────────┘
```

Wording above is a starting point and is for you to confirm on review.

The finder also writes its failures and background work to the shared BeastVim log, the one you open with `:Beast log`. The existing toasts stay as they are.

```
STATE 3 - the finder's lines in the log:

:Beast log finder

12:04:11 I finder  index build started  path=/home/me/project
12:04:13 I finder  index ready          files=18240 ms=1830
12:07:02 W finder  index build failed   path=/home/me/other code=1
12:07:02 W finder  forge request failed src=gh_pr code=1 kind=network
```

Letters are the level: `I` is info, `W` a warning, `E` an error. Debug lines are hidden unless asked for with `:Beast log set finder debug`.

### Scenarios

#### 4 - Live grep without a search program

```
Step 1: On a machine with neither ugrep nor ripgrep, open live grep.
  A toast "Live grep needs ugrep or ripgrep installed" appears. No picker.
```

#### 5 - Why was live grep slow in that project?

```
Step 1: Live grep is slower than usual in a big project.
Step 2: Run `:Beast log finder level=W`.
  A line says the search index build failed in that project, with the exit code.
  Live grep fell back to searching the whole folder.
```

## Change 6 - Smaller helpers (P11, P12, P8)

**Today:** the finder removes repeated entries and handles unexpected program output with hand-written code in a dozen places, and names each project's search-index file by hand.
**After:** it uses the helpers Neovim now provides. Behavior unchanged, with one visible side effect: each project's live-grep search index gets a new file name, so the first live grep in each project after the update builds its index once more. The old index files stay in the cache folder unused.

### Scenarios

#### 6 - First live grep after the update

```
Step 1: Update, then open live grep in a project you used before.
  Works as before. Searches run over the whole folder for a moment while the
  index is rebuilt in the background.

Step 2: Wait for the "bigram index ready" toast, then search again.
  Searches are fast again, same as before the update.
```

## Change 7 - The picker cannot be torn apart (P9)

**Today:** `:only` (or anything that closes "all other windows") closes the picker's list and preview and leaves the prompt behind.
**After:** the picker's windows stay open until the picker itself closes.

```
STATE 1 - :only run while the picker is open (after):

  ┌ Files ───────────────────────────┐
  │ > con                            │
  ├──────────────────────────────────┤  list and preview still there
  │ lua/config.lua                   │
  └──────────────────────────────────┘
```

### Scenarios

#### 7 - `:only` while the picker is open

```
Step 1: Open the file picker. Run `:only` from a mapping.
  The picker stays complete. Press Esc and it closes normally.
```

## Change 8 - File preview from one piece (P6)

**Today:** the preview reads a file line by line and cleans each line before showing it.
**After:** the preview reads and cleans the file in one pass. What you see is identical: the same first 3000 lines, Windows line endings handled the same way, and a binary file still shows "(binary file)". This change is only kept if the new code is not more complicated than the loop it replaces.

### Scenarios

#### 8 - Previewing the three kinds of file

```
Step 1: Move over a normal source file.   The preview shows its first lines.
Step 2: Move over a file with Windows line endings.   Same text, no stray ^M.
Step 3: Move over a compiled binary.   The preview shows "(binary file)".
Step 4: Move over a file with 10,000 lines.   Only the first 3000 are shown.
```

## Change 9 - not in this spec

How GitHub, GitLab and git requests are cancelled is reworked on `vim.async` in its own spec and PR (P7), after this one is merged. It touches seven source files and seven test files, so it is read and merged alone.

---

# Behavior Rules

- Opening a picker still starts exactly one search, and a burst of keystrokes still results in one search.
- Ctrl-C during the GitHub or GitLab check never shows an error and never opens a picker.
- A check that does not answer in 5 seconds says so in a toast.
- Every finder problem message is a toast titled "Finder". None starts with `beast.finder`.
- The log gets one line per failure or background event, at info for normal events and warning for failures. It never gets a line per keystroke.
- After the update, each project's live-grep index is rebuilt once. Old index files are not deleted automatically.
- The finder needs Neovim 0.13 from this spec on.

---

# Success Criteria

- [ ] Behavior unchanged for every picker: files, buffers, live grep, help, git commits and branches, GitHub, GitLab, LSP results, colorschemes.
- [ ] Ctrl-C while the GitHub or GitLab picker is opening shows nothing and opens nothing.
- [ ] A GitHub or GitLab check that never answers gives up after 5 seconds with a toast.
- [ ] The four problem messages are "Finder" toasts without the `beast.finder` prefix.
- [ ] `:Beast log finder` shows the index build, a failed build, and a failed GitHub or GitLab request.
- [ ] `:only` while a picker is open leaves its windows in place.
- [ ] The first live grep after the update rebuilds the index once and is fast afterward.
- [ ] The file preview matches the old one for source, Windows-line-ending, binary and very long files.
- [ ] The finder tests pass, including the live-grep "opens the selected match" test, on repeated full runs.
- [ ] No bench regression: matcher full scan stays under 80 ms and subset under 50 ms (baseline 18.0 ms and 16.4 ms).

---

# Out of Scope

- Reworking how GitHub, GitLab and git requests are started and cancelled (Change 9, its own spec).
- Cancelling a stale language-server request when you keep typing: not a 0.13 change, noted for later.
- Memory-mapped search index, extra preview key bindings, GitHub review comments and other ideas seen in fzf-lua, snacks and fff: feature work, not part of the 0.13 review.
- Deleting old index files after the rename.
- Image preview and the `vim.ui.input` scope option: they belong to the image and input libs.
