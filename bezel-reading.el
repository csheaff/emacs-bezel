;;; bezel-reading.el --- Optional proportional code in one buffer  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'bezel-palette)
(require 'face-remap)
(defvar bezel-compact-mode)
(defvar-local bezel-compact-proportional-code nil
  "Whether this source buffer uses proportional type.")
(defvar-local bezel-compact--font-cookies nil)
(defvar-local bezel-compact--grid-face nil)

(defun bezel-compact--indent-grid (beg end &optional _old-length)
  "Use the editor grid for leading whitespace on the lines from BEG to END."
  (save-excursion
    (save-match-data
      (save-restriction
        (widen)
        (goto-char end)
        (setq end (line-end-position))
        (goto-char beg)
        (beginning-of-line)
        (remove-overlays (point) end 'bezel-code-indent t)
        (while (re-search-forward "^[ \t]+" end t)
          (let ((indent (make-overlay (match-beginning 0) (match-end 0))))
            (overlay-put indent 'bezel-code-indent t)
            (overlay-put indent 'evaporate t)
            (overlay-put indent 'face bezel-compact--grid-face)))))))

(defun bezel-compact--restore-code ()
  "Release the font remaps and indentation overlays in this buffer."
  (remove-hook 'after-change-functions #'bezel-compact--indent-grid t)
  (remove-hook 'change-major-mode-hook #'bezel-compact--restore-code t)
  (save-restriction
    (widen)
    (remove-overlays (point-min) (point-max) 'bezel-code-indent t))
  (mapc #'face-remap-remove-relative bezel-compact--font-cookies)
  (setq bezel-compact--font-cookies nil bezel-compact--grid-face nil
        bezel-compact-proportional-code nil))

(defun bezel-compact-toggle-code-font (&optional arg)
  "Toggle proportional type in this source buffer, keeping indentation fixed.
With positive prefix ARG enable it, with zero or negative ARG disable it.
The file and indentation characters stay unchanged.  Text aligned
after variable-width words may no longer line up vertically."
  (interactive "P")
  (unless (and (bound-and-true-p bezel-compact-mode) (derived-mode-p 'prog-mode))
    (user-error "Choose a source buffer with compact styling enabled"))
  (let ((enable (if arg (> (prefix-numeric-value arg) 0)
                  (not bezel-compact-proportional-code))))
    (cond
     ((and enable (not bezel-compact-proportional-code))
      (setq bezel-compact--grid-face
            (list :family (face-attribute 'default :family nil t)
                  :height (face-attribute 'default :height nil t)))
      (dolist (face '(line-number line-number-current-line))
        (push (face-remap-add-relative face bezel-compact--grid-face)
              bezel-compact--font-cookies))
      (push (face-remap-add-relative 'default :family bezel-sans-family :height 130)
            bezel-compact--font-cookies)
      (save-restriction
        (widen)
        (bezel-compact--indent-grid (point-min) (point-max)))
      (add-hook 'after-change-functions #'bezel-compact--indent-grid nil t)
      (add-hook 'change-major-mode-hook #'bezel-compact--restore-code nil t)
      (setq bezel-compact-proportional-code t))
     ((not enable) (bezel-compact--restore-code)))
    (force-window-update (current-buffer))
    (when (called-interactively-p 'interactive)
      (message "Code type · %s" (if enable "Proportional" "Original")))
    bezel-compact-proportional-code))

(defun bezel-compact-reset-code-fonts ()
  "Restore every source buffer when compact styling is disabled."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when bezel-compact-proportional-code (bezel-compact--restore-code)))))

(provide 'bezel-reading)
;;; bezel-reading.el ends here
