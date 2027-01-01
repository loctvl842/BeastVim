---
name: markdown-init
description: BeastVim draws markdown in a clean, readable form by itself, in place of the markview plugin
generated: 2026-12-31
---

# Summary
Markdown files and markdown previews are shown the way BeastChat shows a reply: marks hidden, headings, quotes, lists, tables and code blocks drawn cleanly. BeastVim does this itself and no longer uses the markview plugin.

---

# Problem

Markdown is full of marks (`##`, `**`, `[label](address)`, fences, pipes) that get in the way of reading. BeastVim relies on an outside plugin to tidy this up, and that plugin is buggy. The user has no control over how it looks or when it breaks.

## Why now
The wanted look already exists and has been proven in BeastChat. Neovim 0.13 now wraps lines by what is visible, so hidden text no longer leaves odd line breaks.

---

# Target Behavior

STATE 1 - Reading (normal mode, or a preview):

```
󰼏  Set it up                                     <- level number, bold, blue, underlined

Read the guide (https://example.com/guide).      <- link blue, underlined

󰎨  Steps                                         <- level number, bold, blue

1. Clone it
2. Configure it
   a. Copy the sample file
   b. Set APP_NAME
      i. Only the first time
- ☐ Unchecked task
- ☑ Checked task

│ Note: restart the editor.                      <- gray bar, muted italic
│ │ Nested quote

──────────────────────────                       <- half the window width

┌───────────┬───────────────────────┐
│ Part      │ State                 │
├───────────┼───────────────────────┤
│ Editor    │ ready                 │
├───────────┼───────────────────────┤
│ Plugins   │ installs on first run │
└───────────┴───────────────────────┘

░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░■ Shell░  <- darker background,
░git clone https://example.com/repo.git░░░░░░░░░░░     fills the window's
░APP_NAME=Beast nvim░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░     width
░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░
```

STATE 2 - Typing or selecting (insert, replace, visual or select mode): the whole file shows its raw text, as in a plain editor.

```
# Set it up

Read the [guide](https://example.com/guide).█

## Steps
```

Back in normal mode the whole file is drawn again. Markdown is only drawn in normal mode (and in previews).

## The look, syntax by syntax

Colors come from the active colorscheme; the color names below are the roles. In a drawn code or front matter block the whole block has a background of its own that fills the window's width.

### Headings

Every heading starts with an icon showing its level number (1 to 6), the same icons markview uses. It needs a Nerd Font.

Bold, blue, underlined:

~~~~text
you write:
  # Level 1
you see:
  󰼏  Level 1
~~~~

Levels 2 to 6 differ only by their number:

~~~~text
you write:
  ## Level 2
  ### Level 3
  #### Level 4
  ##### Level 5
  ###### Level 6
you see:
  󰎨  Level 2
  󰼑  Level 3
  󰎲  Level 4
  󰼓  Level 5
  󰎴  Level 6
~~~~

Closing # hidden; code takes the heading color:

~~~~text
you write:
  ## Closed heading ##
  
  ## With `code` and *stress* ##
you see:
  󰎨  Closed heading
  
  󰎨  With code and stress
~~~~

Underline style: the underline row is left blank:

~~~~text
you write:
  Title
  =====
  
  Section
  -------
you see:
  󰼏  Title
  
  
  󰎨  Section
~~~~

### Text styles

~~~~text
you write:
  **bold**  __bold__
you see:
  bold  bold
~~~~

~~~~text
you write:
  *italic*  _italic_
you see:
  italic  italic
~~~~

~~~~text
you write:
  ***bold italic***
you see:
  bold italic
~~~~

A single ~ is plain text:

~~~~text
you write:
  ~~struck~~  ~5 min
you see:
  struck  ~5 min
~~~~

Inline code in amber:

~~~~text
you write:
  `code`  `` a ` b ``
you see:
  code  a ` b
~~~~

Not emphasis, so unchanged:

~~~~text
you write:
  snake_case_name  2 * 3
you see:
  snake_case_name  2 * 3
~~~~

### Line breaks, escapes, entities

Lines stay as in the file:

~~~~text
you write:
  first line
  second line
you see:
  first line
  second line
~~~~

The trailing \ is hidden:

~~~~text
you write:
  break here\
  next line
you see:
  break here
  next line
~~~~

The escaping \ is hidden:

~~~~text
you write:
  \*not italic\*  \# not a heading
you see:
  *not italic*  # not a heading
~~~~

These common ones are decoded:

~~~~text
you write:
  &amp; &lt; &gt; &quot; &nbsp;|
you see:
  & < > "  |
~~~~

Other entities are shown as written:

~~~~text
you write:
  &copy; &#x2713;
you see:
  &copy; &#x2713;
~~~~

### Links and images

~~~~text
you write:
  [guide](https://a.dev/g)
you see:
  guide (https://a.dev/g)
~~~~

Title follows the address:

~~~~text
you write:
  [guide](https://a.dev "Read me")
you see:
  guide (https://a.dev "Read me")
~~~~

Bare and angle-bracket addresses:

~~~~text
you write:
  https://a.dev  <https://a.dev>
you see:
  https://a.dev  https://a.dev
~~~~

Email:

~~~~text
you write:
  <me@a.dev>
you see:
  me@a.dev
~~~~

Images are not displayed:

~~~~text
you write:
  ![logo](logo.png)
you see:
  logo (logo.png)
~~~~

Image inside a link:

~~~~text
you write:
  [![ci](b.svg)](https://ci.dev)
you see:
  ci (b.svg) (https://ci.dev)
~~~~

Links by reference and their definitions: as written:

~~~~text
you write:
  [guide][1]  [guide][]  [guide]
  
  [1]: https://a.dev "Title"
you see:
  [guide][1]  [guide][]  [guide]
  
  [1]: https://a.dev "Title"
~~~~

### Quotes

Muted italic behind a gray bar:

~~~~text
you write:
  > one
  > two
you see:
  │ one
  │ two
~~~~

One bar per level:

~~~~text
you write:
  > outer
  > > inner
you see:
  │ outer
  │ │ inner
~~~~

Other elements work inside:

~~~~text
you write:
  > - item with `code`
  > ### Head
you see:
  │ - item with code
  │ Head
~~~~

### GitHub callouts (new, not in BeastChat)

Blue:

~~~~text
you write:
  > [!NOTE]
  > Restart after install.
you see:
  │ ● Note
  │ Restart after install.
~~~~

Green:

~~~~text
you write:
  > [!TIP]
  > Use the picker.
you see:
  │ ✦ Tip
  │ Use the picker.
~~~~

Purple:

~~~~text
you write:
  > [!IMPORTANT]
  > Back up first.
you see:
  │ ◆ Important
  │ Back up first.
~~~~

Amber:

~~~~text
you write:
  > [!WARNING]
  > This is slow.
you see:
  │ ▲ Warning
  │ This is slow.
~~~~

Red:

~~~~text
you write:
  > [!CAUTION]
  > Deletes data.
you see:
  │ ■ Caution
  │ Deletes data.
~~~~

### Lists and tasks

Every bullet shows as -:

~~~~text
you write:
  - a
  * b
  + c
you see:
  - a
  - b
  - c
~~~~

Shows the counted number:

~~~~text
you write:
  1. one
  1. two
  1. three
you see:
  1. one
  2. two
  3. three
~~~~

Keeps the start number:

~~~~text
you write:
  5) five
  6) six
you see:
  5. five
  6. six
~~~~

1. then a. then i., then again:

~~~~text
you write:
  1. a
     1. b
        1. c
           1. d
you see:
  1. a
     a. b
        i. c
           1. d
~~~~

Bullets do not count as a level:

~~~~text
you write:
  - x
    1. y
you see:
  - x
    1. y
~~~~

Tasks:

~~~~text
you write:
  - [ ] open
  - [x] done
  - [X] done
you see:
  - ☐ open
  - ☑ done
  - ☑ done
~~~~

Non-standard task marks: as written:

~~~~text
you write:
  - [-] half
you see:
  - [-] half
~~~~

### Separator lines

Half the window width. --- right under text is a level 2 heading:

~~~~text
you write:
  ---
  
  ***
  
  ___
you see:
  ──────────────────────
  
  ──────────────────────
  
  ──────────────────────
~~~~

### Code blocks

Fence rows become the label row and bottom row. What is inside is code and stays as written, markdown too:

~~~~text
you write:
  ```python
  def f(): pass
  ```
you see:
  ■ Python
  def f(): pass
~~~~

Tildes work too; extra words follow the label:

~~~~text
you write:
  ~~~sh title="setup"
  ls
  ~~~
you see:
  ■ Shell title="setup"
  ls
~~~~

No language: no label:

~~~~text
you write:
  ```
  plain text
  ```
you see:
   
  plain text
~~~~

Indented 4 spaces: background only:

~~~~text
you write:
      indented code
you see:
  indented code
~~~~

### Tables

Styles work in cells; alignment respected:

~~~~text
you write:
  | L | C | R |
  |:--|:-:|--:|
  | a | b | c |
  | `x` | **y** | z |
you see:
  ┌─────┬─────┬─────┐
  │ L   │  C  │   R │
  ├─────┼─────┼─────┤
  │ a   │  b  │   c │
  ├─────┼─────┼─────┤
  │ x   │  y  │   z │
  └─────┴─────┴─────┘
~~~~

### HTML, footnotes and extensions

HTML is shown as written:

~~~~text
you write:
  <kbd>Esc</kbd> <br>
you see:
  <kbd>Esc</kbd> <br>
~~~~

Comments are muted:

~~~~text
you write:
  <!-- hidden note -->
you see:
  <!-- hidden note -->
~~~~

Footnotes: as written:

~~~~text
you write:
  Text[^1]
  
  [^1]: The note.
you see:
  Text[^1]
  
  [^1]: The note.
~~~~

Math, emoji names, wiki links: as written:

~~~~text
you write:
  $E = mc^2$  :smile:  [[wiki]]
you see:
  $E = mc^2$  :smile:  [[wiki]]
~~~~

## Front matter

The metadata header at the very top of a file, between `---` lines (YAML) or `+++` lines (TOML). It is drawn like a code block without a label: darker background, keys and values colored. The `---` rows become a blank row above and below.

~~~~text
you write:
  ---
  name: markdown-init
  description: Draw markdown
  tags: [ui, docs]
  ---
  
  # Title
you see:
   
  name: markdown-init
  description: Draw markdown
  tags: [ui, docs]
   
  Title
~~~~

- Only counts on the first line of the file. The same lines lower down are separators.
- Without a closing line it is not front matter; the first `---` is a separator.
- Nothing inside is read as markdown (a `#` there is not a heading).

Alternatives not chosen: a two-column key/value table (lists and long values fit badly), or leaving it as written.

---

# Long lines

## What markview does today (captured from the real editor, 56 columns)

With wrapping off, which is the BeastVim default, long lines and wide tables are cut off at the right edge. With wrapping on:

```
- a long list item that has to wrap onto a s
ec      ond row because the window is narrow ind
eed

▋ a long quoted line that has to wrap onto a sec
on▋ d row because the window is narrow indeed

| Name | Description |
|------|-------------|
| one | a long description that cannot fit insid
e this narrow window at all |
```

- It guesses where each row will break and pushes the indent or bar in there. The guess is wrong, so they land in the middle of words.
- Tables lose their borders or are not drawn at all.
- Code blocks drop to a plain background.

## What BeastVim does

A markdown window wraps at word boundaries while it is drawn. BeastVim never guesses break positions; the editor's own wrapping places the indent and the bars.

```
- a long list item that has to wrap onto a
  second row because the window is narrow indeed

│ a long quoted line that has to wrap onto a
│ second row because the window is narrow indeed

| Name | Description |
|------|-------------|
| one | a long description that cannot fit inside
this narrow window at all |
```

| Element | When wrapped |
|---|---|
| Paragraph | Breaks between words |
| List, task | Following rows line up under the item's text |
| Quote, callout | The bar is on every row |
| Code block | Following rows keep the darker background and left padding |
| Table that fits | Drawn, no wrapping needed |
| Table too wide | Stays as source and wraps like text |
| Separator | Never wraps (half the window) |

If you turn wrapping off in a markdown window (`:set nowrap`), your choice is kept: lines and code scroll sideways, and wide tables are drawn in full and scroll with their borders.

---

# Scenarios

## 1 - Open and read a markdown file

```
Step 1: open README.md
  It appears drawn, as in STATE 1. The file is not changed or marked as modified.

Step 2: move the cursor with j/k
  Lines stay drawn. Nothing jumps or reflows as the cursor passes.
```

## 2 - Edit or select

```
Step 1: press i anywhere
  The whole file turns raw. The cursor stays on the same line, at the same height on screen.

Step 2: type, move around
  Everything stays raw.

Step 3: press Esc
  The whole file is drawn again, the cursor again stays where it was on screen.

Step 4: press v, V or Ctrl-V
  The whole file turns raw, so you see exactly what you select.
  Yank or Esc, and it is drawn again.
```

## 3 - Read while editing elsewhere

```
Step 1: show the same file in two splits and type in one
  Both show raw text while typing, and both are drawn again after Esc.

Step 2: type in another, non-markdown split
  The markdown split stays drawn.
```

## 4 - A table too wide for the window

```
Step 1: open a file with a table wider than the window
  That table stays as source and wraps. Narrower tables are drawn.

Step 2: widen the window
  The wide table is now drawn.

Step 3: run :set nowrap
  Wide tables are drawn in full; scroll sideways to see the rest.
```

## 5 - Preview a pull request or issue

```
Step 1: open the pull request or issue picker (GitHub or GitLab)
  The description and comments in the preview are drawn.
  The header fields above them look as they do today.

Step 2: move to another item
  The new preview appears already drawn, without a flash of raw marks.
```

## 6 - Half-written markdown

```
Step 1: type a line containing **bold without the closing marks
  Nothing breaks. After Esc the marks show as typed.

Step 2: open a code fence and do not close it
  The rest of the file is treated as code. Closing it restores the rest.
  No error message appears at any point.
```

---

# Behavior Rules

- Markdown windows wrap at word boundaries. Showing another file in the same window restores the previous setting.
- Only what is shown changes. Saving, copying, searching and editing work on the real text.
- A markdown file is drawn only in normal mode. In insert, replace, visual and select mode the whole file is raw. Typing a command (`:` or `/`) or a pending operator (`d`, `y`) keeps it drawn, so nothing flashes. Previews are read-only and always drawn.
- Switching between drawn and raw does not move the cursor line on screen, even when tables add or remove rows.
- Search can match text that is hidden (a `#` or `**`); the match is not visible until you switch to raw.
- Numbered lists show the counted number, so a source written `1. 1. 1.` reads `1. 2. 3.`.
- The indentation of the file is kept. Nothing is re-indented.
- Quotes and lists work inside each other, and code blocks and tables work inside both.
- A long quoted line that wraps keeps its bar on every row.
- Code block labels: JavaScript, TypeScript, Python, Shell, otherwise the word on the fence. No word means no label, the row stays. Extra words after the language follow the label.
- Python, shell and other languages are colored when their language support is installed.
- Table column alignment marks (`:--`, `--:`) are respected. BeastChat always aligns left.
- Anything without a rule here is shown as written: raw HTML, footnotes, link references, math.
- The finder preview of a markdown file is drawn too.
- Files large enough to be treated as big files are not drawn.
- Each window keeps its own settings: showing a non-markdown file in the same window looks as it did before.

---

# Success Criteria

- [ ] A file using every syntax looks right in each bundled colorscheme.
- [ ] Switching colorscheme recolors everything at once.
- [ ] Typing or selecting shows the whole file raw; returning to normal mode draws it again without the view jumping.
- [ ] Every example in the syntax section, and front matter, looks as shown.
- [ ] Opening, scrolling and typing in a 1,000 line markdown file feels no slower than a plain text file.
- [ ] Resizing the window refits tables, separators and code backgrounds.
- [ ] A table or code block on the first or last line of a file is drawn completely.
- [ ] GitHub and GitLab previews are drawn.
- [ ] No indent or bar ever appears in the middle of a word, at any window width.
- [ ] The markview plugin is gone from the plugin list.

---

# Out of Scope

- Wrapping text inside cells of a wide table - large and fragile in an editable file; revisit if wide tables are common.
- A command or key to turn drawing off and on - add it if wanted.
- Showing images inline.
- Documentation popups (hover, completion).
- Math and diagrams.
