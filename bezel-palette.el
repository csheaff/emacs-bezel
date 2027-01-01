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
  '((bg     "#fefefe" "#1b1f27") (sub    "#f5f6f8" "#1d1f24")
    (panel  "#fafafb" "#1d1f24") (tabs   "#f5f6f8" "#23262d")
    (bar    "#edeef2" "#2b2e35") (line   "#dcdee3" "#383b42")
    (edge   "#d4d7dd" "#3c4049") (fg     "#22252b" "#eceef3")
    (muted  "#585e69" "#b0b6c2") (quiet  "#656b75" "#a0a7b4")
    (accent "#5144b3" "#b5a9fe") (wash   "#e8e6f7" "#37324f")
    (soft   "#f0effa" "#322e47") (active "#f2f2fa" "#272938")
    (warn   "#835012" "#ecb879") (term   "#232939" "#e1e5ef")
    (key    "#8742a6" "#d4acec") (fn     "#2655a1" "#94bcf8")
    (str    "#137162" "#8bd5b9") (num    "#a24d18" "#efb587")
    (good   "#126c49" "#8de1b7") (bad    "#ae333c" "#ff929a")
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
