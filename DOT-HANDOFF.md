# Bezel design handoff

Bezel is an opt-in global minor mode for graphical GNU Emacs. Its scope is
the whole editor. Roost is the busiest reference workspace and an optional
integration. The package is maintained here in Emacs Lisp. The earlier
Neomacs exploration is historical context.

## Start a review

> Take responsibility for design review of Bezel. Read
> [the philosophy](DESIGN.md), inspect the [current screenshots](README.md)
> and check the latest code before proposing a change. Keep a short ranked
> list of issues people will actually encounter. Give Codex one reproducible
> problem at a time, review the resulting pixels yourself and call out any
> loss of information, space or interaction. Preserve both mouse and keyboard
> use. A well-supported decision to leave something alone is a good result.

A Dot can own the review and the decision log. Codex can reproduce the
issue, implement a small change and test it. Bring genuine choices about
workflow, default behavior or a broader redesign to the maintainer. Use
the permissions of the active task for any repository or computer actions.

## Where we left off

The [current captures](assets/compare.html) show the compact workspace,
including the bottom toolbar. The [earlier reference](https://github.com/csheaff/emacs-bezel/commit/36c348a3a5d68dc8aa1a318c21ff7c8040401729)
predates the changes below.

- [PR #1](https://github.com/csheaff/emacs-bezel/pull/1) removed the two
  stray marks at the project-add control and inspector age. Both were
  exposed parts of extending underlines at line ends, not intended rules.
- [PR #2](https://github.com/csheaff/emacs-bezel/pull/2) preserved the
  full current task title when a small amount of badge padding made it fit,
  and made ordinary and current Magit hunks visually distinct. The
  compact row count, targets and code/terminal grid stayed unchanged.

The combined changes were checked in light and dark on native macOS
Emacs. On December 23, 2026, `make check` passed all 125 ERT
tests plus package installation and startup on actual GNU Emacs 30.1
(headless Linux), at [bac42ae](https://github.com/csheaff/emacs-bezel/commit/bac42ae3fe21e81e448d6b9685e57f1a69d592a5).
A graphical Emacs 30.1, other graphical platforms and arbitrary
third-party themes still need live verification.

The [local comparison page](assets/compare.html) opens directly from a
checkout. It shows real GNU Emacs captures with sample data. The images
are a fixed reference. Editing Lisp does **not** update them.

| Reference | What to look for |
| --- | --- |
| [Workspace light](assets/workspace-light.png) · [dark](assets/workspace-dark.png) | Activity sidebar, Ghostel, task inspector. The reference terminal shows 106 columns × 45 rows at a 1280 × 744 logical frame size. |
| [Dashboard light](assets/dashboard-light.png) · [dark](assets/dashboard-dark.png) | Four projects and 26 tasks. Check selection, nesting, age, duplicate names, checks and latest messages together. |
| [Editing light](assets/code-light.png) · [dark](assets/code-dark.png) | The same task with source code in the center. Check line numbers, syntax and tab selection. |
| [Editor light](assets/editor-light.png) · [dark](assets/editor-dark.png) | Stock GNU Emacs with Bezel, Lisp and Help. Check the code grid, separate mode-line targets and active window. |
| [Settings light](assets/settings-light.png) · [dark](assets/settings-dark.png) | Keyboard focus, switches and labels. The available controls depend on installed tools. |

These measurements belong to one configuration. Compare like with like
before treating a difference as a regression.

## Next assignment for Codex

**Review a committed branch in Magit.** In a disposable Git repository,
make a topic branch that changes two files, with two separated hunks in
one file. Advance the base branch independently and leave one uncommitted
edit in the topic worktree. Use Magit's `d r` and enter `main...HEAD`.
The committed branch diff should show the topic changes alone, not the
base-only change or the uncommitted edit.

Compare stock Magit and Bezel at the same width, in light and dark.
Check jumping from the diffstat to a file, folding/reopening headers and
hunks by mouse, jumping between hunks by keyboard, and visiting the
correct revision. Include one narrow split. Distinguish physical mouse
input from simulated events, and local responsiveness from SSH latency.
If these checks pass, leave the design alone.

Check Prompt and Permission legibility and duplicate task IDs in the next
sidebar pass. Review stock completions, Help and Dired one at a time.
Look for stray marks near the project-add control and inspector age,
especially after resizing. Reproduce against current code before acting.

## Find the code

| Area | Files |
| --- | --- |
| Entry points, startup and controls | [bezel.el](bezel.el), [bezel-init.el](bezel-init.el), [bezel-settings.el](bezel-settings.el) |
| Colors, type, global enable and cleanup | [bezel-palette.el](bezel-palette.el), [bezel-compact.el](bezel-compact.el), [bezel-clone.el](bezel-clone.el) |
| Tabs, mode lines and built-in tools | [bezel-chrome.el](bezel-chrome.el), [bezel-utilities.el](bezel-utilities.el) |
| Minibuffer, completion and commands | [bezel-completion.el](bezel-completion.el), [bezel-company.el](bezel-company.el), [bezel-menus.el](bezel-menus.el) |
| File navigation, review and terminal | [bezel-dired.el](bezel-dired.el), [bezel-magit.el](bezel-magit.el), [bezel-terminal.el](bezel-terminal.el) |
| Documents and reference buffers | [bezel-writing.el](bezel-writing.el), [bezel-reading.el](bezel-reading.el), [bezel-markdown.el](bezel-markdown.el), [bezel-reference.el](bezel-reference.el), [bezel-results.el](bezel-results.el) |
| Roost views | [bezel-roost.el](bezel-roost.el), [bezel-sidebar.el](bezel-sidebar.el), [bezel-dashboard.el](bezel-dashboard.el), [bezel-titles.el](bezel-titles.el), [bezel-actions.el](bezel-actions.el), [bezel-panel.el](bezel-panel.el), [bezel-toolbar.el](bezel-toolbar.el), [bezel-conversation.el](bezel-conversation.el) |

## Verify a change

Run these from the checkout. The build requires Make, Python 3.7+ and
GNU Emacs. Set `EMACS` to select a binary. The [build script](scripts/build.py)
runs the [tests](test/) and checks installation in temporary homes.

```sh
git status --short --branch
git log -1 --oneline
make check
```

For a separate interactive GUI with no personal init, use a graphical
Emacs with SVG support. This example keeps the startup preference in a
temporary home. Quit the test Emacs when done.

```sh
(
  set -e
  preview_home="$(mktemp -d)"
  mkdir -p "$preview_home/.emacs.d"
  HOME="$preview_home" "${EMACS:-emacs}" -Q --init-directory "$preview_home/.emacs.d" \
    -L "$PWD" -l bezel-init -f bezel-settings
)
```

1. Enable styling, inspect the affected view and switch appearance. Check
   the same content in both palettes, at normal scale and in a narrow split.
   Use a disposable profile and synthetic data for optional packages.
2. Exercise keyboard and mouse paths separately. Check point, scrolling,
   links, hover, clipping and window resizing. Count lost rows or columns.
3. Switch Bezel off and on again. Check for stale faces, hooks, padding or
   commands. A setting changed by the user while Bezel was on should survive.
4. Compare fresh captures against the baseline. Keep local configuration,
   logs and personal screenshots private. Inspect the actual staged diff
   before publishing any reviewed sample images.
5. Record the revision, environment, observed issue, before and after,
   tests, limitations and next decision. Distinguish visual observations
   from suspected causes. When a GUI is unavailable, mark the visual review
   pending and give the local reviewer a precise reproduction.

The public checkout is enough for the stock editor and package tests.
Recreating the configured Roost scenes requires the maintainer's separate
local setup. Never use a live agent session as a visual fixture.
