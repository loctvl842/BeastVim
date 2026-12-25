---
name: lsp-native-roots
description: A language server's project root is found with Neovim's own lookup, so the root follows the order of the markers instead of counting them
generated: 2026-12-25
---

# Summary

BeastVim decides which folder is a language server's "project root" with its own counting rule. This replaces it with Neovim's built-in lookup. For ordinary projects nothing changes; for a package nested inside a bigger repository the root can now be the package, depending on the order in which the language plugin lists its marker files.

---

# Problem

**A home-made rule where Neovim has one.** Each language plugin lists the files that mark a project (for example `pyproject.toml` and `.git`). BeastVim walks up from the open file, counts how many of those files each folder holds, and picks the folder with the most. Neovim 0.13 has this lookup built in, documented, with a way to say which markers are equal and which come first. The home-made rule is extra code to keep, and it behaves differently from what the Neovim documentation (and any other Neovim setup) says.

## Why now

The rest of the language-server upgrade is in the same area, and this is the last open item. It is a visible change, so it gets its own review and its own pull request.

---

# Changes

## Change 1 - Project root found by Neovim's own lookup (P7)

**Today**: the folder holding the most marker files wins; ties go to the nearest folder. The order the markers are listed in does not matter.

**After**: Neovim's lookup. It goes through the markers in the order listed and takes the nearest folder that holds the first marker found. Markers grouped together in a nested list count as equal, and the nearest folder holding any of them wins. If no marker is found there is still no root, as today. A very large file still never starts a server.

**This is a visible behavior change** for nested packages. A monorepo example:

```
monorepo/                 .git  pyproject.toml
├── pkg/                  pyproject.toml          ← a nested package
│   └── src/a.py
└── other/b.py
```

Root chosen for each file, by the order the plugin lists its markers:

```
markers listed as              file         Today          After
─────────────────────────────  ───────────  ─────────────  ─────────────
pyproject.toml, .git           pkg/src/a.py monorepo/      pkg/
pyproject.toml, .git           other/b.py   monorepo/      monorepo/
.git, pyproject.toml           pkg/src/a.py monorepo/      monorepo/
.git                           pkg/src/a.py monorepo/      monorepo/
{pyproject.toml, .git}         pkg/src/a.py monorepo/      pkg/
  (one equal group)
```

A project with a single repository and one marker file per level is unaffected. Only a file in a folder that holds one of the earlier-listed markers while an outer folder holds more of them can change root. To keep today's result, the language plugin lists the outer marker first (for example `.git` before `pyproject.toml`).

The description of how `root_markers` are resolved (in the registration docs) is updated to the new rule.

---

# Scenarios

## 1 - Ordinary project (no change)

```
Step 1: open a Python file in a repository whose only marker at the top is .git
  The server starts with the repository as its root, as before.
```

## 2 - Nested package, inner marker listed first (changes)

```
Step 1: the plugin lists "pyproject.toml, .git"; open pkg/src/a.py
  Today:  root is monorepo/ (the folder with both markers).
  After:  root is pkg/ (the nearest folder with the first-listed marker).
Step 2: open other/b.py (no nested marker)
  Root is monorepo/ in both cases.
```

## 3 - Nested package, outer marker listed first (no change)

```
Step 1: the plugin lists ".git, pyproject.toml"; open pkg/src/a.py
  Root is monorepo/ today and after.
```

## 4 - No marker anywhere

```
Step 1: open a file in a folder with none of the markers above it
  No root is chosen, as today (the server's own rule decides what happens).
```

## 5 - Very large file

```
Step 1: open a huge file
  No server is started for it, as today.
```

---

# Behavior Rules

- The order of the listed markers now matters; a nested list groups markers as equal.
- No marker found means no root, as today.
- A very large file never starts a server.
- The language plugins live in separate repositories; any that rely on counting must list the outer marker first or group the markers.

---

# Success Criteria

- [ ] Scenarios 1, 3, 4 and 5 give the same root as before
- [ ] Scenario 2 gives the nested package as the root
- [ ] The registration docs describe the new rule
- [ ] Existing language-server and big-file tests pass; new tests cover the monorepo table above
- [ ] No bench regression (the capabilities bench is unaffected)

---

# Out of Scope

- Changing the language plugins' marker lists (they live in separate repositories).
- Any other part of the language-server library (done in lsp-nvim-013).
