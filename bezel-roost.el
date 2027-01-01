;;; bezel-roost.el --- Reversible typesetting for Roost  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'cl-lib)
(require 'bezel-palette)
(require 'bezel-panel)
(require 'bezel-toolbar)
(require 'bezel-sidebar)
(require 'bezel-dashboard)
(defvar bezel-compact-roomier-tasks)
(declare-function roost--tint "roost" (face &optional amount))

(defun bezel-compact--ui-font (height &optional weight)
  (list :family bezel-sans-family :height height :weight (or weight 'normal)))

(defun bezel-roost--type (text start end height &optional weight)
  (when (< start end)
    (add-face-text-property start end (bezel-compact--ui-font height weight) nil text))
  text)

(defun bezel-roost--badge (label face header)
  "Typeset a short status with room for ascenders and descenders."
  (when (and (display-graphic-p) (image-type-available-p 'svg)
             (string-match-p "\\`[[:alnum:] ?!-]+\\'" label))
    (let* ((bg (roost--tint face))
           (fg (face-foreground face nil t))
           (height (if header 20 (if bezel-compact-roomier-tasks 15 13)))
           (size (if header 12 (if bezel-compact-roomier-tasks 11.5 11)))
           (pad (if header 8 6))
           (width (+ (* pad 2) (string-pixel-width label)))
           ;; Match the height of the ink. "waiting" and "failed" have
           ;; different bottom edges even though the font ascent is equal.
           ;; Leave an extra half point above header numerals. Only the
           ;; descender of the final g reaches below the baseline.
           (baseline (+ (/ height 2.0) (if header 0.5 0)
                        (* size (if (string-match-p "[gjpqy]" label) 0.26 0.35)))))
      (when (and bg fg)
        (create-image
         (format (concat "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>"
                         "<rect width='%d' height='%d' rx='%d' fill='%s'/>"
                         "<text x='50%%' text-anchor='middle' y='%.2f' font-size='%.1f'"
                         " font-family='%s' font-weight='500' fill='%s'>%s</text></svg>")
                 width height width height (if header 5 4) bg baseline size
                 (bezel--svg-font-family) fg label)
         'svg t :ascent 'center :scale 1)))))

(defun bezel-roost--round (line head)
  "Replace only marked status runs. Preserve their text and click maps."
  (let ((pos 0) (n (length line)))
    (while (setq pos (text-property-not-all pos n 'roost-tint nil line))
      (let* ((end (or (next-single-property-change pos 'roost-tint line) n))
             (face (get-text-property pos 'roost-tint line))
             (image (bezel-roost--badge (substring line pos end) face head)))
        (when image
          (put-text-property pos end 'display image line)
          (remove-text-properties pos end '(roost-tint nil) line))
        (setq pos end))))
  line)

(defun bezel-roost--fit-name (line left end limit)
  "Fit the proportional name in LINE before LIMIT, preserving any ID suffix.
LEFT and END exclude indentation and the status gap. Only the display of
the title may be shortened. Leave the row string and command maps intact."
  (when (> (string-pixel-width (substring line 0 end)) limit)
    (let* ((suffix (or (text-property-not-all left end 'face
                                               (get-text-property left 'face line) line)
                       end))
           (cut suffix)
           (free (- limit (string-pixel-width (substring line suffix end))
                    (string-pixel-width (propertize "…" 'face (get-text-property left 'face line))))))
      (while (and (> cut left) (> (string-pixel-width (substring line 0 cut)) free))
        (cl-decf cut))
      (when (and (> cut left) (< cut suffix))
        (put-text-property cut suffix 'display "…" line)))))

(declare-function roost--narrowest-width "roost" (otherwise))

(defun bezel-roost--sidebar-room (columns)
  "Fit COLUMNS into the visible sidebar, preserving Roost's menu space.
The remapped sidebar face may fit more columns than the frame font."
  (let* ((cell (frame-char-width))
         (pixels (and (eq major-mode 'roost-sidebar-list-mode)
                      (bezel-panel--width))))
    (if pixels
        (let ((reserved (max 0 (- (roost--narrowest-width columns) columns))))
          (* cell (min columns (max 1 (- (/ pixels cell) reserved)))))
      (* columns cell))))

(defun bezel-roost--sidebar (line)
  "Keep the status right-aligned even when Roost left only one space."
  (let* ((n (length line))
         (room (bezel-roost--sidebar-room (string-width line)))
         (start (text-property-not-all 0 n 'roost-row-status nil line))
         (mark (and start (get-text-property start 'roost-mark line)))
         (gap start))
    (while (and gap (> gap 0) (eq (aref line (1- gap)) 32)) (cl-decf gap))
    (when (and gap (> gap 0) (< gap start))
      (if mark
          ;; A narrow pane can fit the original mark in one column only
          ;; in a fixed-pitch font. Keep its glyph, face and hover range.
          (let ((at (- room 2 (max 10 (string-pixel-width (substring line start))))))
            (when (bezel-sidebar--title line gap at)
              (put-text-property gap start 'display `(space :align-to (,at)) line)))
        ;; Retain the extra clickable trailing space where there is one.
        (let ((pad (>= (- start gap) 2)))
          (when pad
            (setq line (concat (substring line 0 (1- start)) (substring line start)
                               (propertize " " 'roost-row-status t))
                  start (1- start)))
          (unless (bezel-sidebar--typeset line gap start (if pad (1- n) n) room)
            (bezel-roost--type line 0 gap 130)
            (bezel-roost--type line start n 120)
            (bezel-roost--round line nil)
            ;; If SVGs are unavailable, a one-space gap has no room for
            ;; Roost's original two-sided tint.
            (unless pad (remove-text-properties start n '(roost-tint nil) line))
            (let* ((label-end (if pad (1- n) n))
                   (at (- room 4 (string-pixel-width (substring line start label-end))))
                   (left (string-match "[^ ]" line)))
              (when pad
                (put-text-property label-end n 'display '(space :width (4)) line))
              (when (and left (< left gap))
                (bezel-roost--fit-name line left gap (- at 7)))
              (put-text-property gap start 'display `(space :align-to (,at)) line))))))
    line))

(defun bezel-roost--pane-control (text)
  "Keep the existing clickable collapse control and its help."
  (if (and (member text '("  «  " "  »  ")) (display-graphic-p)
           (image-type-available-p 'svg))
      (let ((button (substring text 1 -1)))
        (put-text-property
         0 (length button) 'display
         (if (eq major-mode 'roost-sidebar-list-mode)
             (bezel-chrome--symbol 'sidebar 22)
           (bezel-chrome--image
            19 16
            (format (concat "<path d='%s' stroke='%s' stroke-width='1.5' stroke-linejoin='round'"
                            " stroke-linecap='round' fill='none'/>")
                    (if (equal text "  «  ") "M12 4l-4 4 4 4" "M8 4l4 4-4 4")
                    (face-foreground 'shadow nil t)))) button)
        button)
    text))

(defun bezel-roost--row (original task columns)
  "Give proportional layout access to the full name before column truncation."
  (let* ((bezel-sidebar--task task)
         (row (funcall original task columns))
         (end (length row)))
    (unless (text-property-not-all 0 end 'roost-row-status nil row)
      (bezel-sidebar--title row end (bezel-roost--sidebar-room columns)))
    (bezel-roost--current row)))

(defun bezel-roost--current (text)
  "Identify the current task with a small accent at its leading edge."
  (when (and (> (length text) 1) (eq (aref text 0) 32))
    (put-text-property 0 1 'display '(space :width (7)) text))
  (when (and (> (length text) 1) (eq (aref text 0) 32)
             (memq 'roost-current (ensure-list (get-text-property 0 'face text)))
             (display-graphic-p) (image-type-available-p 'svg))
    (put-text-property
     0 1 'display
     (bezel-chrome--image
      7 13 (format "<rect y='1' width='2.5' height='11' rx='1.25' fill='%s'/>"
                   (bezel-chrome--color 'accent))) text))
  text)

(defun bezel-roost--projects ()
  "Pin the existing project buttons to one right edge in the variable font."
  ;; The package's text underline would stop on either side of the image.
  (dolist (part header-line-format)
    (when (stringp part)
      (add-face-text-property 0 (length part) '(:underline nil) nil part)))
  (when-let* ((gap (cadr header-line-format))
              ((stringp gap)) ((> (length gap) 0)))
    (put-text-property 0 (length gap) 'display '(space :align-to (- right (28))) gap))
  (let ((inhibit-read-only t)
        (width (and (display-graphic-p) (image-type-available-p 'svg)
                    (bezel-panel--width))))
    (save-match-data
      (save-excursion
        (goto-char (point-min))
        (while (re-search-forward " +\\(\\+\\)$" nil t)
          (let* ((plus (match-beginning 1)) (start (match-beginning 0))
                 (button (button-at plus)))
            (when (or button (get-text-property plus 'roost-project))
              (let ((a (line-beginning-position)) (end (1+ plus)))
                (add-face-text-property a end '(:underline nil))
                ;; Roost rules the newline after a heading button.  Only
                ;; extending faces override the rule beyond the last cell.
                (when (and button (eq (char-after end) ?\n))
                  (add-face-text-property end (1+ end) '(:underline nil :extend t)))
                (unless (and width (bezel-sidebar--project a start plus width))
                  (put-text-property start plus 'display
                                     '(space :align-to (- right 2))))))))
        (when (and width (>= width 96)) (bezel-sidebar--utilities width))))))

(defun bezel-roost--tints (original input)
  "Lay out the labels before Roost paints its original state colours."
  (let* ((line (copy-sequence input))
         (n (length line))
         (row (and (> n 0) (get-text-property (1- n) 'roost-row-status line)))
         (head (text-property-any 0 n 'face 'roost-title line))
         (summary (and (not row) (not head) (> n 0) (not (= 32 (aref line 0))))))
    (cond
     (row (setq line (bezel-roost--sidebar line)))
     ((and head (eq major-mode 'roost-sidebar-list-mode) (bezel-sidebar--heading line)))
     (head
      (let ((end (or (next-single-property-change head 'face line) n)))
        (bezel-roost--type line head end 130 'medium)
        (bezel-roost--type line end n 120))
      (bezel-roost--round line t))
     (summary
      (setq line (concat (when (get-text-property 0 'roost-tint line) " ")
                         line (when (get-text-property (1- n) 'roost-tint line) " ")))
      (when (eq major-mode 'roost-dashboard-mode)
        (put-text-property 0 (length line) 'bezel-dashboard-summary-row t line))
      (bezel-roost--type line 0 (length line) 120)
      (when bezel-compact-roomier-tasks
        (put-text-property 0 (length line) 'display '(raise -0.08) line))
      (bezel-roost--round line nil))
     ((eq major-mode 'roost-dashboard-mode)
      (bezel-roost--type line 0 n 120)
      (bezel-roost--round line nil)
      (put-text-property 0 n 'bezel-roost-cell t line)))
    (funcall original line)))

(defun bezel-roost--panel (_original text face &optional _amount)
  "Use Roost's own live light with a plain state and quieter elapsed time."
  (let ((label (copy-sequence text)))
    (bezel-roost--type label 0 (length label) 120)
    (when (> (length label) 1)
      (add-face-text-property 1 (or (next-single-property-change 1 'face label)
                                    (length label)) face nil label))
    label))

(declare-function roost--render-visible "roost" (render))

(defun bezel-roost--refresh ()
  "Repaint open Roost views from their existing task cache.
Use Roost's own point and scroll restoration and defer hidden buffers
until shown.  A full `roost--redraw' also watches agents, adopts tasks
and synchronizes workspace panes, none of which belongs in a UI toggle."
  (when (and (featurep 'roost) (fboundp 'roost--render-visible))
    (save-match-data
      (dolist (buffer (buffer-list))
        (when (buffer-live-p buffer)
          (with-current-buffer buffer
            (when-let* ((render (pcase major-mode
                                  ('roost-dashboard-mode 'roost--render-dashboard)
                                  ('roost-sidebar-list-mode 'roost--render-sidebar)
                                  ('roost-task-info-mode 'roost--render-task-info)))
                        ((fboundp render)))
              (roost--render-visible render))))))))

(defun bezel-roost--install (on)
  "Toggle Roost formatting advice according to ON.
Emacs keeps advice pending on undefined functions, so Roost may load
later.  Removing it before then also cancels the pending advice."
  (pcase-dolist (`(,function ,where ,callback)
                 '((roost--tint-marked :around bezel-roost--tints)
                   (roost--insert-task-info :around bezel-panel--arrange)
                   (roost--insert-changes :around bezel-panel--changes)
                   (roost--insert-local-check :around bezel-panel--local-check)
                   (roost--insert-latest-reply :around bezel-panel--reply)
                   (roost--insert-changed-files :around bezel-panel--group-files)
                   (roost--insert-question :around bezel-panel--question)
                   (roost--insert-pull-request :around bezel-panel--review)
                   (roost--insert-details :around bezel-panel--fields)
                   (roost--render-task-info :before bezel-toolbar--clear)
                   (roost--render-task-info :after bezel-panel--style)
                   (roost--tinted :around bezel-roost--panel)
                   (roost--header-button :filter-return bezel-roost--pane-control)
                   (roost--sidebar-row :around bezel-roost--row)
                   (roost--render-sidebar-tasks :after bezel-roost--projects)
                   (roost--render-dashboard :after bezel-dashboard--style)
                   (roost--dashboard-row :around bezel-dashboard--row)))
    (if on (advice-add function where callback)
      (advice-remove function callback)))
  ;; Older Roost releases never call this hook and keep their inline keys.
  (if on
      (add-hook 'roost-panel-actions-functions #'bezel-toolbar--show)
    (remove-hook 'roost-panel-actions-functions #'bezel-toolbar--show)
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (bezel-toolbar--clear)
        (when (eq major-mode 'roost-dashboard-mode)
          (bezel-dashboard--clear))))))
(provide 'bezel-roost)
;;; bezel-roost.el ends here
