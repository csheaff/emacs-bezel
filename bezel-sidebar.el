;;; bezel-sidebar.el --- Compact project and task rows -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-panel)
(declare-function roost--tint "roost" (face &optional amount))
(declare-function roost--elapsed "roost" (timestamp))
(defvar bezel-sidebar--task nil)
(defcustom bezel-sidebar-show-activity t
  "Show running indicators with update ages in the sidebar and dashboard."
  :type 'boolean
  :group 'bezel)

(defun bezel-sidebar--measure (name size &optional weight)
  (string-pixel-width
   (propertize name 'face (list :family bezel-sans-family :height size
                                :weight (or weight 'normal)))))

(defconst bezel-sidebar--activity-symbol
  (mapconcat (lambda (i)
               (format "<path transform='rotate(%d 6 6)' d='M6 1.5v1.9' opacity='%.2f'/>"
                       (* 45 i) (+ 0.28 (* i 0.10))))
             (number-sequence 0 7) "")
  "Static activity mark. Its spokes do not imply a percentage complete.")

(defun bezel-sidebar--glyph (symbol mid color)
  (format (concat "<g transform='translate(0 %s)' fill='none' stroke='%s'"
                  " stroke-width='1.25' stroke-linecap='round' stroke-linejoin='round'>%s</g>")
          (- mid 6) color symbol))

(defun bezel-sidebar--symbol (word)
  "The same status marks appear in the sidebar, task list and summary."
  (pcase word
    ("running" bezel-sidebar--activity-symbol)
    ("ready" "<path d='M1.9 6.1 4.6 8.7 10 3.3'/>")
    ("stopped" "<path d='M4.4 3v6 M7.6 3v6'/>")))

(defun bezel-sidebar--branch (width)
  "Draw one elbow in the last two columns of the existing WIDTH."
  (bezel-chrome--image
   width 13 (format "<path d='M%d 1v3.5q0 2.5 2.5 2.5H%d' fill='none' stroke='%s' stroke-linecap='round'/>"
                    (max 2 (- width 12)) (- width 4) (bezel-chrome--color 'quiet))))

(defun bezel-sidebar--indicator (word tint &optional limit)
  "Return the image and width for a recognized state, keeping its text.
LIMIT is the space left for a badge beside the complete task name."
  (let* ((case-fold-search nil)
         (age (when-let* (bezel-sidebar-show-activity
                          ((equal word "running"))
                          (updated (alist-get 'updatedAt bezel-sidebar--task))
                          (time (roost--elapsed updated))
                          ((not (equal time "?"))))
                time))
         (label (or age (if (equal word "ci failed") "CI failed" (capitalize word))))
         (height (if bezel-compact-roomier-tasks 15 13))
         (mid (/ height 2.0))
         (color (cond (tint (face-foreground tint nil t))
                      ((equal word "ready") (bezel-chrome--color 'good))
                      (t (bezel-chrome--color 'muted))))
         (bg (and tint (roost--tint tint)))
         (size (if (and bg (not bezel-compact-roomier-tasks)) 10.5 11))
         (width (+ (if bg 12 14) (bezel-sidebar--measure label (round (* size 10)) 'medium)))
         (base (+ mid (cond ((string-match-p "[gjpqy]" label) (if bg 2.75 3))
                            ((and bg (not bezel-compact-roomier-tasks)) 3.5)
                            (t 4))))
         (symbol (bezel-sidebar--symbol word)))
    (when (or symbol bg)
      ;; Trim at most three pixels per side, only if that avoids an
      ;; ellipsis.  Keep the text centered on the same pixel grid.
      (when (and bg limit (< limit width) (<= (- width limit) 6))
        (cl-decf width (* 2 (ceiling (- width limit) 2))))
      (cons width
            (bezel-chrome--image
             width height
             (concat
              (if bg
                  (format "<rect width='%d' height='%d' rx='4' fill='%s'/>" width height bg)
                (bezel-sidebar--glyph symbol mid (if age (bezel-chrome--color 'fn) color)))
              (bezel-chrome--text label (if bg (/ width 2.0) width) base
                                   size color (if (equal word "running") 400 500)
                                   (if bg "middle" "end"))))))))

(defun bezel-sidebar--fit (name budget size weight)
  "Fit NAME in pixels. Only abbreviate the displayed name."
  (if (<= (bezel-sidebar--measure name size weight) budget) name
    (let ((lo 0) (hi (length name)))
      (while (> (- hi lo) 1)
        (let ((mid (/ (+ lo hi) 2)))
          (if (<= (bezel-sidebar--measure (concat (substring name 0 mid) "…") size weight)
                  budget)
              (setq lo mid)
            (setq hi mid))))
      (let* ((prefix (substring name 0 lo))
             (trimmed (if (and (not (eq (aref name lo) ?\s))
                               (string-match " +[^ ]\\{1,2\\}\\'" prefix))
                          (substring prefix 0 (match-beginning 0))
                        prefix)))
        (concat (string-trim-right trimmed) "…")))))

(defun bezel-sidebar--typeset (row gap start end room)
  "Lay out the task and status as separate spans, leaving the menu intact.
The original row can already be truncated to a fixed column count. Use
the full name from the task if proportional type buys back enough room."
  (when-let* ((task bezel-sidebar--task)
              ((and (>= room 145) (display-graphic-p) (image-type-available-p 'svg)))
              (left (string-match "[^ ]" row))
              ((< 0 left gap))
              (word (substring-no-properties row start end))
              ((member word '("running" "ready" "stopped" "prompt" "permission"
                              "error" "failed" "crashed" "ci failed")))
              (name (alist-get 'name task))
              (suffix (or (next-single-property-change left 'face row gap) gap))
              ((and (stringp name)
                    (string-prefix-p (string-remove-suffix "…" (substring-no-properties row left suffix)) name))))
    (let* ((current (memq 'roost-heading (ensure-list (get-text-property left 'face row))))
           (weight (if current 'semi-bold 'normal))
           (indent (* 7 left))
           (space (- room 4 indent 6 (bezel-sidebar--measure (substring row suffix gap) 110)))
           (limit (when (and current (equal word "prompt") (= suffix gap))
                    (- space (bezel-sidebar--measure name 125 weight))))
           (icon (bezel-sidebar--indicator word (get-text-property start 'roost-tint row) limit)))
      (when-let* (icon (at (- room 4 (car icon)))
                  (budget (- space (car icon))) ((> budget 24)))
        (let ((title (bezel-sidebar--fit name budget 125 weight)))
          (add-face-text-property left suffix
                                  (list :family bezel-sans-family :height 125 :weight weight
                                        :foreground (bezel-chrome--color (if current 'accent 'fg)))
                                  nil row)
          (unless (equal title (substring-no-properties row left suffix))
            (put-text-property left suffix 'display title row)))
        (when (< suffix gap)
          (add-face-text-property suffix gap (list :family bezel-sans-family :height 110)
                                  nil row))
        (when (> left 1)
          (put-text-property 1 left 'display (bezel-sidebar--branch (- indent 7)) row))
        (put-text-property gap start 'display (list 'space :align-to (list at)) row)
        (remove-text-properties start end '(roost-tint nil) row)
        (add-text-properties start end (list 'display (cdr icon) 'bezel-sidebar-status word) row)
        (when (< end (length row))
          (put-text-property end (length row) 'display '(space :width (4)) row))
        t))))

(defun bezel-sidebar--group ()
  "Count distinct tasks in this project even when a request takes a second row."
  (save-excursion
    (forward-line)
    (let (seen active)
      (while (and (< (point) (point-max)) (not (eolp)))
        (when-let* ((key (get-text-property (point) 'roost-task)))
          (cl-pushnew key seen :test #'equal)
          (when (get-text-property (point) 'roost-row-current) (setq active t)))
        (forward-line))
      (cons (length seen) active))))

(defun bezel-sidebar--plus (active)
  "A centered plus on the existing task button."
  (let ((ink (bezel-chrome--color (if active 'accent 'muted))))
    (bezel-chrome--image
     18 15
     (format (concat "<rect x='2' y='.5' width='14' height='14' rx='4' fill='%s'/>"
                     "<path d='M5.5 7.5h7 M9 4v7' fill='none' stroke='%s' stroke-width='1.35' stroke-linecap='round'/>")
             (if active (bezel-chrome--color 'wash)
               (if (bezel-palette-dark-p) "#2c323f" "#e6eaf1")) ink))))

(defun bezel-sidebar--project (a gap plus width)
  "Align the project name, host, task count and native new-task control."
  (when-let* (((and (>= width 145) (button-at plus)
                    (not (bezel-panel--has a 'roost-status-failed))))
              (label (buffer-substring-no-properties a gap))
              ((string-match "\\`\\([^·\n]+\\) · \\([^·\n]+\\)\\'" label)))
    (let* ((host (match-string 1 label)) (project (match-string 2 label))
           (group (bezel-sidebar--group)) (active (cdr group))
           (total (format "%d task%s" (car group) (if (= (car group) 1) "" "s")))
           (w (- width 22))
           (host-x (+ 34 (bezel-sidebar--measure project 125 'semi-bold)))
           (end (+ host-x (bezel-sidebar--measure host 110)))
           (muted (bezel-chrome--color 'muted))
           (highlight (bezel-chrome--color (if active 'accent 'fg))))
      (when (< end (- w 5))
        (add-text-properties
         a plus
         (list 'bezel-sidebar-count (car group)
               'display
               (bezel-chrome--image
                w 17
                (concat (bezel-chrome--icon 'folder 0 0.5 (if active highlight muted))
                        (bezel-chrome--text project 19 12.5 12.5 highlight 600)
                        (format "<circle cx='%d' cy='8.5' r='1' fill='%s'/>" (- host-x 7) muted)
                        (bezel-chrome--text host host-x 12.5 11 muted)
                        (when (< (+ end (bezel-sidebar--measure total 110) 16) w)
                          (bezel-chrome--text total (- w 5) 12.5 11 muted 400 "end"))))))
        (put-text-property plus (1+ plus) 'display (bezel-sidebar--plus active))
        t))))

(defun bezel-sidebar--utilities (width)
  "Keep the real conversation button, directory map and question help."
  (let ((muted (bezel-chrome--color 'muted)))
    (save-excursion
      (goto-char 1)
      (while (< (point) (point-max))
        (let ((a (point)) (b (line-end-position)))
          (cond
           ((and (get-text-property a 'roost-new-conversation) (button-at a)
                 (looking-at-p " New conversation$"))
            (put-text-property a b 'display
                               (bezel-chrome--image
                                135 15 (concat (bezel-chrome--icon 'reply 0 -0.5 muted)
                                               (bezel-chrome--text "New conversation" 19 11.5 12 muted 500)))))
           ((and (looking-at-p "Start a task in$") (bezel-panel--has a 'roost-dim))
            (bezel-panel--type a (1+ b) 'muted 110 'medium))
           ((and (eq (get-text-property a 'roost-project) 'other)
                 (looking-at-p " Other directory… +\\+$"))
            (put-text-property a (1- b) 'display
                               (bezel-chrome--image
                                (- width 22) 15 (concat (bezel-chrome--icon 'folder 0 -0.5 muted)
                                                        (bezel-chrome--text "Other directory…" 19 11.5 12 muted))))
            (put-text-property (1- b) b 'display (bezel-sidebar--plus nil)))
           ((and (get-text-property a 'roost-task) (not (get-text-property a 'roost-row-echo))
                 (bezel-panel--has a 'roost-dim) (looking-at-p "   [^ ]")
                 (stringp (get-text-property a 'help-echo)))
            (let* ((echo (get-text-property a 'help-echo))
                   (request (car (split-string echo "\n"))))
              (when (string-prefix-p (string-remove-suffix "…" (buffer-substring-no-properties (+ a 3) b))
                                     request)
                (put-text-property
                 a b 'display
                 (bezel-chrome--image
                  (- width 7) 15
                  (concat (format "<rect x='7' y='1.5' width='1.5' height='12' rx='.75' fill='%s' opacity='.65'/>"
                                  (bezel-chrome--color 'num))
                          (bezel-chrome--text (bezel-sidebar--fit request (- width 26) 110 'normal)
                                               14 11.5 11 muted)))))))))
        (forward-line)))))

(provide 'bezel-sidebar)
;;; bezel-sidebar.el ends here
