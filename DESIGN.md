# The Bezel design philosophy

**Emacs should feel calm, even when it is full.**

Picture a small laptop with a task list on the left, a terminal in the middle
and a review on the right. A check fails while you are reading a diff. You
should be able to see which check failed, finish reading the line you were on
and reach the next action with a click or a keystroke. Nothing should jump.
Nothing else needs to announce itself.

That is the standard for Bezel. We want the care of a well-made Mac app and
the working density of Emacs. Judge a change by how the editor feels after
hours of work, with several windows open.

[Light workspace](assets/workspace-light.png) · [Dark workspace](assets/workspace-dark.png) · [Plain GNU Emacs with Bezel](assets/editor-light.png)

## Give space a job

Use space to separate ideas, group related controls and make targets easier
to hit. Spend a few pixels between projects before adding a pixel to every
task. In a list of 26 tasks, that single pixel costs more than a whole row.

Keep **Extra compact** spacing and **Activity** indicators as the Roost
defaults. Larger rows and explicit status labels remain useful choices.
Expand a button's working area into the space around it. Keep the boundary
with its neighbor unambiguous. A tab and its close button are two targets.

## Let the type do most of the work

Start with the question a person brings to the window. In a task list it is
usually “What needs me?” In the inspector it is “What happened, and what can
I do next?” Give the task name and the answer priority. Let the project,
agent, time and branch explain the answer at a quieter weight.

Use proportional type for names, headings, controls and prose. Keep a fixed
grid wherever the position of a character carries information, including
source code, terminal cells, indentation, tables, diffs and aligned counts.
A single buffer can need both. Respect the user's editor font and measure
the text with the family and weight that will actually be drawn.

## Fit the ink to the control

A mathematically centered label can look too high. Look at the ink inside
the shape at ordinary reading size. Then zoom in to diagnose the problem.
Compare `2 waiting` with `10 waiting`, `Ready` with `Failed`, and a checkmark
with a two-digit count. Leave room for the top of the numeral and the tail
of the *g*. Keep the icon, label and keyboard hint on a common visual line.

Use a small radius to soften a control when a fill helps people recognize
it. Many labels need only text. A thin rule should have a clear beginning
and end. A two-pixel fragment at the edge of a pane deserves investigation.

## Reserve attention for changes that matter

Neutral surfaces keep adjacent windows legible. Use one quiet accent for
focus and the selected action. Use status colors consistently and pair
them with words or distinct shapes. Someone should be able to find a
failure, a waiting agent and the keyboard selection without relying on hue.

Keyboard focus, the open task, a selected region and a hover are different
states. Let a person move through the list without losing track of which
task the inspector is showing. Keep routine updates quiet. A running clock
should never push a title sideways.

Design light and dark together. Check the same row in both, especially
muted text, inactive windows, thin rules, disabled controls and the
background behind a live status light.

## Keep Emacs in the user's hands

Keep the text selectable and searchable. Preserve commands, keymaps,
tooltips, scrolling, resizing, point and the distinction between mouse
targets. A terminal still owes its applications the same grid. A table
still owes its readers aligned columns. An optional integration should
leave an unfamiliar layout intact.

Use ordinary faces and text properties first. Reach for a small vector
image when it gives a mark or control the precision it needs. Keep native
text and actions underneath it. Reserve animation for a meaningful change
of state. Opening a menu or moving between windows should feel immediate.

Turning Bezel off is part of the design. Remove what Bezel put there,
preserve later choices the user made and leave the underlying tools usable.

## Decide with a real comparison

Look at a crowded workspace and an ordinary editor split at the same scale
before and after. Find a task, read a patch, follow a link and switch back.
Check a narrow window and a long name. Count the rows and terminal cells.
If the change costs space, say what became easier. If neither version
helps someone work better, keep the simpler one.

The [review handoff](DOT-HANDOFF.md) turns these principles into a first
assignment and a repeatable way to assess changes.
