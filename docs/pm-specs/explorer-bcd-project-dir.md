---
name: explorer-bcd-project-dir
description: Every file belongs to its own project folder, so the explorer, finder, grep and shell commands follow the file you are in, including files from outside the starting project
generated: 2026-12-21
---

# Summary
Each file you open remembers which project it belongs to. The explorer, the file finder, `:grep` and shell commands all work in the project of the file you are looking at, not in the folder Neovim was started in. Opening a file from outside the current project moves the explorer to that file's project, every time.

---

# Problem

Start Neovim in project A and open the explorer. Now run `:e` on a file that lives somewhere else.

Today, what happens depends on the file:
- If the other file sits inside a recognizable project (a git repository), the explorer jumps to that project, but everything else stays behind. `:pwd`, the file finder, `:grep` and `:!` still work in project A, so searching "in this file's project" silently searches the wrong place.
- If the other file is just a loose file with no project around it (a note in `~/notes`, a config in `/etc`, a file in a scratch folder), the explorer does not move at all. It keeps showing project A, and the file you are editing is nowhere in the tree.

Either way, the editor disagrees with itself about where you are.

## Why now
Neovim 0.13 can give each file its own working folder. This was the missing piece: the explorer already tries to follow files into other projects, and now the rest of the editor can follow too. The explorer is also used next to coding agents that touch files in several projects at once.

---

# Target Behavior

Opening a file from another project moves the explorer, and everything that depends on "the current folder", to that file's project.

```
STATE 1 — started in project "alpha", explorer open:

  ┌ EXPLORER ─────────────┐ ┌ a.txt ────────────────────────┐
  │ ALPHA                 │ │ 1  alpha file                 │
  │ ▸ lua                 │ │                               │
  │   a.txt               │ │                               │
  └───────────────────────┘ └───────────────────────────────┘

  :pwd  ->  .../alpha

─────────────────────────────────────────
STATE 2 — after  :e ~/work/beta/b.txt   (beta is a git project):

  ┌ EXPLORER ─────────────┐ ┌ b.txt ────────────────────────┐
  │ BETA                  │ │ 1  beta file                  │
  │ ▸ src                 │ │                               │
  │ ▌ b.txt               │ │                               │
  └───────────────────────┘ └───────────────────────────────┘

  :pwd  ->  .../beta
  Finder, :grep and :! now run in beta.

─────────────────────────────────────────
STATE 3 — after  :e ~/notes/todo.txt   (loose file, no project around it):

  ┌ EXPLORER ─────────────┐ ┌ todo.txt ─────────────────────┐
  │ NOTES                 │ │ 1  buy milk                   │
  │ ▌ todo.txt            │ │                               │
  │   ideas.txt           │ │                               │
  └───────────────────────┘ └───────────────────────────────┘

  :pwd  ->  .../notes
  The file's own folder is its project.

─────────────────────────────────────────
STATE 4 — switching back to a.txt (a split, :b#, the tab line):

  Explorer shows ALPHA again, :pwd -> .../alpha.
  Each file keeps the project it was opened with.
```

---

# Scenarios

## 1 — Open a file from another git project

```
Step 1: In project alpha, open the explorer.
  Explorer shows ALPHA. :pwd is alpha.

Step 2: Run  :e ~/work/beta/b.txt
  The file opens. The explorer re-roots to BETA and highlights b.txt.
  :pwd now prints beta.

Step 3: Open the file finder.
  It lists files of beta, not alpha.
```

## 2 — Open a loose file with no project (the reported bug)

```
Step 1: In project alpha, open the explorer.
  Explorer shows ALPHA.

Step 2: Run  :e ~/notes/todo.txt
  The file opens. The explorer re-roots to the folder NOTES and highlights todo.txt.
  Before this feature the explorer stayed on ALPHA and todo.txt was missing from it.

Step 3: :pwd
  Prints the notes folder.
```

## 3 — Go back to the first project

```
Step 1: After scenario 1 or 2, switch to a.txt (:b#, a split, the tab line).
  The explorer goes back to ALPHA and :pwd prints alpha.

Step 2: Switch to b.txt again.
  The explorer shows BETA again.
```

## 4 — Two windows, two projects

```
Step 1: a.txt (alpha) in the left window, b.txt (beta) in a split on the right.

Step 2: Move the cursor between the windows.
  Each window uses the project of its own file: :pwd, the finder and :grep follow the window you are in.
  The explorer re-roots as you move.
```

## 5 — Files that are not files stay out of it

```
Step 1: Open a terminal, the help, or the quickfix list.
  They do not get a project. The explorer does not move, and the working
  folder is whatever the last file had.

Step 2: A file that does not exist yet (:e new.txt in a folder).
  It belongs to the project of the folder it will be saved in.
```

## 6 — Restart / restore a session

```
Step 1: Work in alpha and beta in the same session, then quit Neovim.

Step 2: Start Neovim again and restore the session.
  Each file comes back with its own project: a.txt -> alpha, b.txt -> beta.
  The explorer opens on the project of the file you land in.
```

## 7 — Restart keeps working

```
Step 1: Have a beta file in front and run  :restart.
  Neovim restarts and comes back with the same windows and files, exactly as
  before. Having a file from another project in front does not make the
  restore fail or pick a different session.
```

## 8 — Explorer not open

```
Step 1: Explorer closed. Run  :e ~/work/beta/b.txt
  :pwd, the finder and :grep follow the file to beta.
  The explorer does not open by itself.
```

---

# Behavior Rules

- A file's project is the same one the explorer uses today (language markers, the language server's root, a git folder). When there is none, it is the folder that contains the file.
- A file keeps its project for as long as it is open. Switching to another file switches the project with it.
- The explorer always shows the project of the file you are in, as long as that is a real file. The explorer buffer itself, terminals, help and the quickfix list never move it.
- Opening the explorer on a folder you pick yourself (not through a file) still works as today and does not change any file's project.
- Nothing is created, deleted or renamed by this feature, and no new notice or key is added.
- Switching between files of the same project looks exactly as today: no flicker, no extra redraw.
- The status line shows the git branch of the project of the file you are in, and updates when you cross projects. It does not slow down.
- Restarting Neovim and restoring a session are never confused by it (scenarios 6 and 7).

---

# Success Criteria

- [ ] `:e` on a loose file outside the current project moves the explorer to that file's folder and highlights the file.
- [ ] `:e` on a file in another git project moves the explorer and also `:pwd`, the finder and `:grep` to that project.
- [ ] Switching back to a file of the first project brings the explorer and `:pwd` back.
- [ ] Two windows with files from two projects each use their own project.
- [ ] Terminal, help and quickfix buffers do not change the explorer or get a project.
- [ ] Session restore and `:restart` keep each file's project and still restore the right session.
- [ ] Moving between files of one project looks and feels the same as today, and the status line keeps its speed.

---

# Out of Scope

- Reviewing the other places that read the current folder (the finder's path display, the review panel, the status line branch lookup). They will now see the file's folder, and each one is checked in a follow-up to decide whether that is wanted.
- A command or key to pin a project by hand or to change a file's project afterwards.
- Opening the explorer automatically when it is closed.
- Changing how projects are detected (markers, language server roots).
