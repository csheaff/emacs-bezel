;;; bezel-palette.el --- Shared fonts and colors  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'face-remap)
(require 'seq)
(require 'xml)

(defgroup bezel nil
  "Compact interface styling for GNU Emacs."
  :prefix "bezel-"
  :group 'faces)

(defconst bezel--colors
  '((bg     "#fefefe" "#1b1f27") (sub    "#f7f8fa" "#191c23")
    (bar    "#f2f3f6" "#21252f") (line   "#dcdfe6" "#363c49")
    (fg     "#232939" "#e1e5ef") (muted  "#5d6679" "#abb4c8")
    (quiet  "#737b8b" "#929db2") (accent "#5642bd" "#b1a3ff")
    (wash   "#efedfb" "#35304f") (active "#f0f2fa" "#292e40")
    (key    "#8742a6" "#d4a5f1") (fn     "#2655a1" "#86bbff")
    (str    "#137162" "#88d5bb") (num    "#a24d18" "#efb587")
    (good   "#126c49" "#8de1b7") (bad    "#ad3844" "#ff9da7")
    (add    "#e1f4eb" "#1d3934") (del    "#ffebec" "#442932"))
  "Interface colors in light and dark order.")

(defcustom bezel-compact-roomier-tasks nil
  "Use larger row targets in Roost.  The default is extra compact."
  :type 'boolean
  :group 'bezel)

(defcustom bezel-appearance-function nil
  "Optional function to ask the profile to switch to `light' or `dark'.
With nil, change only Bezel's palette for the current session."
  :type '(choice (const :tag "Use Bezel's palette" nil) function)
  :group 'bezel)

(defvar bezel--appearance nil
  "Session palette override, or nil to follow the base theme.")

(defvar bezel--settings-changed-hook nil
  "Functions called when a Bezel control changes outside the settings panel.")

;; Use family names without probing the display.  A daemon can load
;; this library before its first graphical frame exists.
(defcustom bezel-mono-family
  (if (eq system-type 'darwin) "FiraCode Nerd Font Mono" "Monospace")
  "Fixed-pitch family for Bezel's aligned fields and code annotations.
The editor's default font and terminal grid remain unchanged.
Toggle Bezel off and on to apply changes to an active session."
  :type 'string
  :group 'bezel)

(defcustom bezel-sans-family
  (if (eq system-type 'darwin) "Helvetica Neue" "Sans Serif")
  "Proportional family for Bezel's interface text, prose and SVG labels.
Toggle Bezel off and on to apply changes to an active session."
  :type 'string
  :group 'bezel)

(defun bezel--svg-font-family ()
  "Return the interface family as an escaped SVG font-family value."
  (if (member bezel-sans-family '("Sans Serif" "sans-serif"))
      "sans-serif"
    (concat (xml-escape-string bezel-sans-family) ", sans-serif")))

(defun bezel-palette-dark-p ()
  "Return non-nil for a dark palette, following the base theme by default."
  (pcase (or bezel--appearance
             (seq-find (lambda (item) (not (eq item 'bezel-compact)))
                       custom-enabled-themes))
    ('dark t)
    ('light nil)
    ('ef-dream t)
    ('ef-reverie nil)
    (_ (eq (frame-parameter nil 'background-mode) 'dark))))

(provide 'bezel-palette)
;;; bezel-palette.el ends here
