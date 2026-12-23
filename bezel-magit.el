;;; bezel-magit.el --- Compact Magit status hierarchy -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-chrome)
(require 'face-remap)
(defvar bezel-compact-mode)
(defvar-local bezel-magit--cookies nil)
(defvar-local bezel-magit--decorations nil)

(defun bezel-magit--reset ()
  "Remove this buffer's Magit decorations and font remaps."
  (remove-hook 'change-major-mode-hook #'bezel-magit--reset t)
  (mapc #'delete-overlay bezel-magit--decorations)
  (mapc #'face-remap-remove-relative bezel-magit--cookies)
  (setq bezel-magit--decorations nil bezel-magit--cookies nil))

(defun bezel-magit--faces ()
  "Use interface type for headings and the editor grid for code and ranges."
  ;; Magit also uses this highlight on fixed-width diffstat rows.
  ;; Keep the underlying font and the addition and deletion colors.
  (when (facep 'magit-diff-file-heading-highlight)
    (push (face-remap-add-relative
           'magit-diff-file-heading-highlight
           (list :background (bezel-chrome--color 'active) :extend t))
          bezel-magit--cookies))
  (dolist (entry '((magit-section-heading fg 130 semi-bold)
                   (magit-section-child-count muted 120 normal)
                   (magit-branch-local fn 120 medium)
                   (magit-branch-remote str 120 medium)
                   (magit-branch-current accent 120 semi-bold)
                   (magit-diff-file-heading fg 125 medium bar)
                   (magit-diff-hunk-heading muted 115 medium bar fixed)
                   (magit-diff-hunk-heading-highlight accent 115 semi-bold wash fixed)
                   (magit-hash muted 115 normal nil fixed)))
    (cl-destructuring-bind (face role height weight &optional bg fixed) entry
      (when (facep face)
        (push (face-remap-add-relative
               face (append (list :family (if fixed bezel-mono-family bezel-sans-family)
                                  :height height :weight weight :slant 'normal
                                  :foreground (bezel-chrome--color role)
                                  :inverse-video nil :underline nil :box nil)
                            (when bg (list :background (bezel-chrome--color bg) :extend t))))
              bezel-magit--cookies)))))

(defun bezel-magit--run (a b prop value)
  (when (and (< a b) (or (not (eq prop 'display))
                         (and (not (text-property-not-all a b 'display nil))
                              (not (cl-some (lambda (ov) (overlay-get ov 'display))
                                            (overlays-in a b))))))
    (let ((ov (make-overlay a b nil t nil)))
      (overlay-put ov 'evaporate t)
      (overlay-put ov prop value)
      (push ov bezel-magit--decorations))))

(defun bezel-magit--has (pos face)
  (or (memq face (ensure-list (get-text-property pos 'font-lock-face)))
      (memq face (ensure-list (get-text-property pos 'face)))))

(defun bezel-magit--badge (text width ink fill &optional numeric)
  "Inset TEXT inside a compact heading, with a gap before the next column."
  (let* ((w (- width 7))
         (baseline (cond (numeric 11.4)
                         ((string-match-p "[gjpqy]" text) 10.3)
                         ((string-match-p "[bdfhklt]" text) 11.2)
                         (t 10.4))))
    (bezel-chrome--image
     width 15
     (concat (format "<rect width='%d' height='15' rx='4' fill='%s'/>"
                     w (bezel-chrome--color fill))
             (bezel-chrome--text text (/ w 2.0) baseline 11
                                  (bezel-chrome--color ink) 500 "middle")))))

(defun bezel-magit--file (start end)
  "Decorate the fixed status column of Magit's default file formatter."
  (when (and (> (- end start) 11)
             (looking-at "\\([a-z]+\\) +")
             (<= (match-end 1) (+ start 11) (match-end 0)))
    (let* ((word (match-string-no-properties 1))
           (style (pcase word
                    ((or "modified" "renamed" "copied") '(accent wash))
                    ((or "new" "added") '(good add))
                    ((or "deleted" "removed") '(bad del))))
           (path (+ start 11)))
      (when style
        (bezel-magit--run start path 'display
                           (bezel-magit--badge word 76 (car style) (cadr style)))
        (when-let* ((slash (save-excursion (goto-char end) (search-backward "/" path t))))
          (bezel-magit--run path (1+ slash) 'face
                             (list :foreground (bezel-chrome--color 'muted)
                                   :weight 'normal)))))))

(defun bezel-magit--branch (start end)
  "Align the status header values after their original labels."
  (when (and (> (- end start) 10)
             (looking-at "[A-Za-z]+: +")
             (= (- (match-end 0) start) 10))
    (let* ((label (save-excursion (search-forward ":" end)))
           (branch (+ start 10))
           (stop (save-excursion (goto-char branch) (search-forward " " end t))))
      (bezel-magit--run start label 'face
                         (list :family bezel-sans-family :height 120
                               :foreground (bezel-chrome--color 'muted)))
      (bezel-magit--run label branch 'display '(space :align-to (55)))
      (when (and stop (or (bezel-magit--has branch 'magit-branch-local)
                          (bezel-magit--has branch 'magit-branch-remote)))
        (bezel-magit--run (1- stop) stop 'display '(space :width (10)))
        (bezel-magit--run stop end 'face
                           (list :family bezel-sans-family :height 125))))))

(defun bezel-magit--decorate ()
  "Follow Magit's own section boundaries. Never scan individual diff lines."
  (save-excursion
    (save-match-data
      (goto-char (point-min))
      (while (< (point) (point-max))
        (let ((start (point))
              (end (line-end-position)))
          (cond
           ((bezel-magit--has start 'magit-diff-file-heading)
            (bezel-magit--file start end))
           ;; The log inserts the count as plain text, unlike diff headings.
           ((and (bezel-magit--has start 'magit-section-heading)
                 (re-search-forward " (\\([0-9]+[+]?\\))$" end t))
            (let ((a (1+ (match-beginning 0))) (n (match-string-no-properties 1)))
              (bezel-magit--run a end 'display
                                 (bezel-magit--badge n (+ 19 (* 7 (length n))) 'accent 'wash t))))
           ((and (derived-mode-p 'magit-status-mode) (< start 1000)
                 (looking-at "\\(?:Head\\|Merge\\|Rebase\\|Push\\|Pull\\): "))
            (bezel-magit--branch start end)))
          (goto-char (next-single-property-change start 'magit-section nil (point-max))))))))

(defun bezel-magit--sync ()
  "Refresh the current buffer's presentation after a theme or Magit refresh."
  (when (or bezel-magit--cookies bezel-magit--decorations)
    (bezel-magit--reset))
  (when (and (bound-and-true-p bezel-compact-mode)
             (derived-mode-p 'magit-status-mode 'magit-diff-mode)
             (display-graphic-p))
    (add-hook 'change-major-mode-hook #'bezel-magit--reset nil t)
    (bezel-magit--faces)
    (when (image-type-available-p 'svg)
      (bezel-magit--decorate))))

(defun bezel-magit--install (on)
  "Track refreshes without changing Magit's command or section maps."
  (if on
      (add-hook 'magit-refresh-buffer-hook #'bezel-magit--sync 90)
    (remove-hook 'magit-refresh-buffer-hook #'bezel-magit--sync)
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (when (or bezel-magit--cookies bezel-magit--decorations)
          (bezel-magit--reset))))))

(provide 'bezel-magit)
;;; bezel-magit.el ends here
