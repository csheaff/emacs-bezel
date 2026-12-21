;;; bezel.el --- Compact interface styling for GNU Emacs  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
;; Author: Clay Sheaff
;; URL: https://github.com/csheaff/emacs-bezel
;; Version: 0.3.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: faces, convenience

;;; Commentary:
;; Run M-x bezel-mode in a graphical Emacs with SVG support.
;; The first activation uses Extra compact rows and Activity indicators.
;; Styling follows the current theme, with a session palette switch.
;; Roost, Magit, Dired and Ghostel are optional. Their commands remain native.
;; Use (require 'bezel-init) for the opt-in startup command.

;;; Code:
(require 'bezel-init)
(require 'easymenu)

(require 'bezel-compact)

(declare-function bezel-settings-open "bezel-settings")
(defvaralias 'bezel-mode 'bezel-compact-mode)

;;;###autoload
(defun bezel-mode (&optional arg)
  "Toggle the Bezel interface in this Emacs session.
Use a positive ARG to enable and zero or a negative ARG to disable.
Call `bezel-toggle-startup' separately to change future sessions."
  (interactive (list (or current-prefix-arg 'toggle)))
  (bezel-compact-mode arg)
  (when (called-interactively-p 'interactive)
    (message "Bezel %s" (if bezel-compact-mode "on" "off")))
  bezel-compact-mode)

;;;###autoload
(defun bezel-toggle-startup ()
  "Toggle automatic startup in this profile, leaving this session as it is.
The only saved setting is an empty file in the profile's var directory."
  (interactive)
  (let ((file (bezel--startup-file)))
    (cond ((file-symlink-p file) (user-error "Unexpected symlink at %s" file))
          ((file-exists-p file)
           (unless (and (file-regular-p file) (zerop (file-attribute-size (file-attributes file))))
             (user-error "Unexpected file at %s" file))
           (delete-file file))
          (t (make-directory (file-name-directory file) t)
             (write-region "" nil file nil 'silent nil 'excl)))
    (run-hooks 'bezel--settings-changed-hook)
    (message "Bezel will start %s in future graphical sessions"
             (if (bezel-startup-enabled-p) "on" "off"))))

(defun bezel-toggle-appearance ()
  "Switch the Bezel palette or ask `bezel-appearance-function' to switch.
With no profile callback, a new theme or disabling Bezel ends the override."
  (interactive)
  (let ((next (if (bezel-palette-dark-p) 'light 'dark)))
    (cond (bezel-appearance-function (funcall bezel-appearance-function next))
          (bezel-compact-mode
           (setq bezel--appearance next)
           (bezel-compact--apply))
          (t (user-error "Enable Bezel first")))))

(defun bezel--roost-available-p ()
  "Return non-nil if the task manager is available in this profile."
  (or (featurep 'roost) (commandp 'roost-dashboard) (locate-library "roost")))

(easy-menu-define bezel-menu bezel-compact-mode-map
  "Bezel desktop controls and the profile's original commands."
  '("Bezel"
    ["Interface settings…" bezel-settings t]
    "---"
    ["Task dashboard" roost-dashboard :visible (commandp 'roost-dashboard)]
    ["Switch task…" roost-switch-task :visible (commandp 'roost-switch-task)]
    ["Roost commands…" roost-dispatch :visible (commandp 'roost-dispatch)]
    ["Git changes…" magit-status :visible (commandp 'magit-status)]
    ["Directory…" dired (commandp 'dired)]
    "---"
    ["Activity indicators" bezel-compact-toggle-activity
     :visible (bezel--roost-available-p) :style toggle :selected bezel-sidebar-show-activity]
    ["Larger task rows" bezel-compact-toggle-task-spacing
     :visible (bezel--roost-available-p) :style toggle :selected bezel-compact-roomier-tasks]
    ["Proportional code in this buffer" bezel-compact-toggle-code-font
     :enable (derived-mode-p 'prog-mode) :style toggle :selected bezel-compact-proportional-code]
    ["Dark appearance" bezel-toggle-appearance
     :style toggle :selected (bezel-palette-dark-p)]
    "---"
    ["Enable on startup" bezel-toggle-startup
     :style toggle :selected (bezel-startup-enabled-p)]
    ["Bezel styling" bezel-mode :style toggle :selected bezel-compact-mode]))

(defun bezel-desktop-menu ()
  "Show the desktop controls in a native popup, without rearranging windows."
  (interactive)
  (unless (and bezel-compact-mode (display-graphic-p))
    (user-error "Enable Bezel in a graphical frame first"))
  (popup-menu bezel-menu))

;;;###autoload
(defun bezel-settings ()
  "Open interface settings without enabling Bezel."
  (interactive)
  (require 'bezel-settings)
  (bezel-settings-open))

(provide 'bezel)
;;; bezel.el ends here
