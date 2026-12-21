;;; bezel-utilities.el --- Workspace tabs and built-in lists  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'bezel-palette)

(defun bezel-utilities--faces (dark)
  "Return face specifications for built-in utilities in DARK or light."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (faces &rest attrs)
           (dolist (face (ensure-list faces))
             (push (list face (list (list t attrs))) specs)))
         (tab (faces fg bg)
           (style faces :family bezel-sans-family :height 120 :weight 'medium
                  :foreground (color fg) :background (color bg)
                  :box (list :line-width 3 :color (color bg))
                  :underline nil :overline nil :inverse-video nil)))
      ;; Give the optional frame tabs one geometry across hover, selection and
      ;; grouping.  Never turn the bar on or replace a user's tab formatter.
      (tab '(tab-bar tab-bar-tab-inactive tab-bar-tab-group-inactive
             tab-bar-tab-ungrouped) 'muted 'bar)
      (tab '(tab-bar-tab tab-bar-tab-group-current) 'accent 'wash)
      (when (or (>= emacs-major-version 31) (facep 'tab-bar-tab-highlight))
        (tab 'tab-bar-tab-highlight 'fg 'active))
      ;; Imenu uses standard completions or the popup menu.  The native
      ;; toolkit decides whether the menu face applies.
      (style 'menu :family bezel-sans-family :height 125 :inverse-video nil
             :foreground (color 'fg) :background (color 'sub))

      ;; Keep column widths and the user's text grid in tabulated buffers.
      (style 'tabulated-list-fake-header :foreground (color 'fg)
             :background (color 'bar) :weight 'medium :extend t
             :overline nil :underline nil)
      (style '(ibuffer-title ibuffer-filter-group-name)
             :foreground (color 'fg) :weight 'semi-bold)
      (style '(buffer-menu-buffer bookmark-menu-bookmark proced-sort-header)
             :foreground (color 'accent) :weight 'medium)
      (style 'bookmark-face :foreground (color 'accent))
      (style '(ibuffer-marked proced-mark proced-marked)
             :foreground (color 'accent) :background (color 'wash))
      (style 'ibuffer-deletion :foreground (color 'bad) :background (color 'del))
      (style 'ibuffer-locked-buffer :foreground (color 'num))

      ;; A day can be today, a holiday and a diary date simultaneously.
      ;; Use a separate attribute for each marker so they compose.
      (style 'calendar-today :underline t :weight 'semi-bold)
      (style 'holiday :background (color 'wash) :inverse-video nil)
      (style 'diary :foreground (color 'good))
      (style 'calendar-month-header :foreground (color 'fg) :weight 'semi-bold)
      (style 'calendar-weekday-header :foreground (color 'muted))
      (style 'calendar-weekend-header :foreground (color 'accent) :slant 'normal)
      (style 'diary-anniversary :foreground (color 'key))
      (style 'diary-time :foreground (color 'fn))
      (style 'diary-button :foreground (color 'accent) :underline t)

      ;; Let busy processes and changed files stand out among routine rows.
      (pcase-dolist (`(,role . ,faces)
                     '((fg proced-executable proced-user proced-pid vc-dir-file)
                       (muted proced-interruptible-sleep-status-code
                              proced-memory-low-usage proced-ppid proced-pgrp
                              proced-sess proced-time-colon vc-dir-header
                              vc-dir-key-binding-hint-label vc-dir-status-ignored)
                       (accent proced-emacs-pid vc-dir-directory vc-dir-mark-indicator)
                       (fn proced-session-leader-pid proced-cpu proced-mem
                           vc-dir-header-value vc-dir-status-edited)
                       (good proced-run-status-code vc-dir-status-up-to-date)
                       (num proced-memory-medium-usage proced-uninterruptible-sleep-status-code)
                       (bad proced-memory-high-usage vc-dir-header-urgent-value
                            vc-dir-status-warning)))
        (style faces :foreground (color role))))
    specs))

(provide 'bezel-utilities)
;;; bezel-utilities.el ends here
