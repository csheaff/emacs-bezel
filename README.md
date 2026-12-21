# Bezel

Bezel is a global minor mode for graphical GNU Emacs. It gives tabs, mode
lines, prompts and tools a common visual rhythm while keeping the editor
compact. Code and terminals keep their text grid. Labels, headings and
reading views use proportional type.

[Design philosophy](DESIGN.md) · [Design review and Dot handoff](DOT-HANDOFF.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/workspace-dark.png">
  <img src="assets/workspace-light.png" alt="Bezel in GNU Emacs with the Roost sidebar, Ghostel and task inspector">
</picture>

Open [assets/compare.html](assets/compare.html) from a local checkout to
switch between appearances or compare them side by side. These are GNU
Emacs screenshots on macOS with sample projects and tasks.

| View | Light | Dark |
| --- | --- | --- |
| Stock GNU Emacs with Bezel, Lisp and Help | [Light](assets/editor-light.png) | [Dark](assets/editor-dark.png) |
| Roost workspace with Ghostel | [Light](assets/workspace-light.png) | [Dark](assets/workspace-dark.png) |
| Activity dashboard with 26 tasks | [Light](assets/dashboard-light.png) | [Dark](assets/dashboard-dark.png) |
| Settings with Roost and Vertico | [Light](assets/settings-light.png) | [Dark](assets/settings-dark.png) |

## Try it

Use GNU Emacs 30.1 or newer with SVG support. From a checkout, try it
without loading your configuration or installing any other packages.

```sh
git clone https://github.com/csheaff/emacs-bezel.git
cd emacs-bezel
emacs -Q -L . -l bezel-init -f bezel-settings
```

Turn on **Bezel styling** for this session. Use **Tab** or **Shift-Tab**
to move, **Return** or a click to change a setting, and **q** to close.
Run `M-x bezel-mode` to switch back. Settings for optional packages
appear when those tools are available.

## Install

For a local checkout, put this in your init file, adjusting the path to
match where you cloned the repository.

```elisp
(add-to-list 'load-path (expand-file-name "~/code/emacs-bezel"))
(require 'bezel-init)
```

Alternatively, run `make package` and use `M-x package-install-file` on
the tar archive in `dist/`. With package initialization enabled, the
commands are autoloaded. Keep `(require 'bezel-init)` in your init file
if you want the startup switch to take effect.

| Command | Effect |
| --- | --- |
| `M-x bezel-settings` | Open the control panel without changing the current session. |
| `M-x bezel-mode` | Toggle the interface now. |
| `M-x bezel-toggle-startup` | Change the default for future graphical sessions in this profile. |
| `M-x bezel-toggle-appearance` | Switch between light and dark while Bezel is active. |
| `M-x bezel-desktop-menu` | Open the native popup with available commands. |

Startup is off by default. The switch creates or removes an empty
`var/bezel-startup` file under `user-emacs-directory`. It also works with a
daemon's first graphical frame. Disable startup before removing Bezel.

## What changes

- **Editing** uses a restrained palette for syntax, selection, search,
  diagnostics, diffs, line numbers and matching delimiters. Existing
  tab bars, tab lines, window dividers and mode lines share compact sizing.
  The stock mode line keeps separate coding, line ending, read-only and
  modification controls. A filled dot marks unsaved changes.
- **Finding things** covers the minibuffer, completions, command menus
  and results, including support for Vertico, Consult and Company.
- **Reading and navigation** covers Help, Info, Dired, Ibuffer, Calendar,
  Org and Markdown. Utility buffers can hide redundant line numbers.
- **Development** includes Magit, compilation and cross-reference results,
  version control and Ghostel's indexed terminal colors.
- **Roost** uses extra compact Activity rows by default. The dashboard,
  sidebar, conversation and task inspector share a hierarchy for tasks,
  checks, changed files and actions. The settings panel offers roomier
  rows and text labels. Roost is optional.

Bezel uses Emacs faces, buffer-local remapping and display properties.
Some integrations also advise package formatters and depend on their
versions. It does not start agents or terminal sessions. Native system
dialogs and the macOS title bar are controlled by the window system.
Bezel is a global mode, so frames sharing a process also share its theme.

## Appearance

Bezel follows the active theme. Its own light/dark switch lasts until
another theme is enabled or Bezel is disabled. A profile can set
`bezel-appearance-function` to a function taking the symbol `light` or
`dark` to switch its underlying theme instead.

To change interface fonts, set `bezel-sans-family` and `bezel-mono-family`
before activation, or use `M-x customize-group RET bezel RET` and toggle
Bezel off and on. This example uses two built-in macOS fonts.

```elisp
(setq bezel-sans-family "Helvetica Neue"
      bezel-mono-family "Menlo")
```

## Updating

In a checkout, run `git pull --ff-only` and restart Emacs. With Straight,
use `M-x straight-pull-package RET bezel RET` and restart. With a tar
installation, rebuild the archive and install the updated package.

## Development

`make test` runs ERT. `make check` also builds the archive, installs it
in a temporary home and checks autoloads, startup and text-only behavior.
These targets use Make, Python 3.7+ and GNU Emacs. To choose a particular
Emacs binary, use `make check EMACS=/path/to/emacs`.

## License

[GNU GPL version 3 or later](LICENSE).
