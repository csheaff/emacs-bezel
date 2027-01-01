;;; bezel-sidebar.el --- Compact project and task rows -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'subr-x)
(require 'bezel-panel)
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

(defun bezel-sidebar--heading (line)
  "Typeset the real waiting count. Leave room for the collapse button.
The header line stays pinned when the task list scrolls. Stack a long
summary within it so that a paused watcher is still apparent."
  (when-let* ((width (bezel-panel--width))
              ((>= width 96)) ((bezel-chrome--svg-p))
              ((string-match "\\` Roost\\(?:  \\([0-9]+ waiting\\)\\)?\\(?:  \\(paused\\)\\| \\)\\'" line)))
    (let* ((waiting (match-string-no-properties 1 line))
           (paused (match-string-no-properties 2 line))
           (summary (string-join (delq nil (list waiting paused)) " · "))
           (x (+ 14 (bezel-sidebar--measure "Roost" 160 'semi-bold)))
           (inset (if (< width 155) 7 15))
           (size (bezel-sidebar--measure summary 120))
           ;; Allow for the button in Roost's own column-based truncation
           ;; before Emacs lays out the header in pixels.
           (room (- width inset (max 34 (* 5 (frame-char-width)))))
           (stack (> (+ x size) room))
           (split (and waiting paused (> size room)))
           (muted (bezel-chrome--color 'muted)))
      (when (<= (if split (max (bezel-sidebar--measure waiting 115)
                               (bezel-sidebar--measure paused 115))
                  size) room)
        (remove-text-properties 0 (length line) '(roost-tint nil) line)
        (put-text-property 0 1 'display (list 'space :width (list inset)) line)
        (put-text-property
         1 (length line) 'display
         (bezel-chrome--image
          (min room (+ 5 (if stack (max x size) (+ x size))))
          (cond (split 52) (stack 38) (t 22))
          (concat (bezel-chrome--text "Roost" 0 16 16 (bezel-chrome--color 'fg) 600)
                  (if split
                      (concat (bezel-chrome--text waiting 0 32 11.5 muted)
                              (bezel-chrome--text paused 0 47 11.5 muted))
                    (bezel-chrome--text summary (if stack 0 x) (if stack 34 16)
                                        12 muted)))) line)
        t))))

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

(defun bezel-sidebar--indicator (word tint)
  "Right-align the status or age, reserving color for Roost's warnings."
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
         (role (pcase tint ('roost-status-permission 'warn) ('roost-status-failed 'bad)))
         (color (bezel-chrome--color (or role 'muted)))
         (symbol (bezel-sidebar--symbol word))
         (width (+ (if symbol 15 2)
                   (bezel-sidebar--measure label 115 (if role 'medium 'normal))))
         (base (+ mid (if (string-match-p "[gjpqy]" label) 3 4))))
    (when (or symbol role)
      (cons width
            (bezel-chrome--image
             width height
             (concat (when symbol (bezel-sidebar--glyph symbol mid color))
                     (bezel-chrome--text label (1- width) base 11.5 color
                                         (if role 500 400) "end")))))))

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

(defun bezel-sidebar--title (row gap at)
  "Fit ROW's full name before AT pixels. GAP follows the original title.
An ID used to distinguish duplicate names takes priority over the name."
  (when-let* ((task bezel-sidebar--task) ((bezel-chrome--svg-p))
              (left (string-match "[^ ]" row))
              ((< 0 left gap))
              (name (alist-get 'name task))
              (suffix (or (next-single-property-change left 'face row gap) gap))
              (raw (substring-no-properties row left suffix))
              ((and (stringp name) (string-prefix-p (string-remove-suffix "…" raw) name))))
    (let* ((current (memq 'roost-heading (ensure-list (get-text-property left 'face row))))
           (weight (if current 'semi-bold 'normal))
           (indent (* 7 left))
           (id (alist-get 'id task))
           (tail (substring-no-properties row suffix gap))
           (suffix-face (if (and (stringp id)
                                 (equal tail (concat " " (substring id 0 (min (length id) 6)))))
                            (list :height 100 :family bezel-mono-family)
                          (list :height 110 :family bezel-sans-family)))
           (budget (- at indent 5 (string-pixel-width (propertize tail 'face suffix-face)))))
      (when (>= budget (bezel-sidebar--measure "…" 125 weight))
        (let ((title (bezel-sidebar--fit name budget 125 weight)))
          (add-face-text-property left suffix
                                  (list :family bezel-sans-family :height 125 :weight weight
                                        :foreground (bezel-chrome--color
                                                     (cond (current 'accent)
                                                           ((> left 1) 'muted) (t 'fg))))
                                  nil row)
          (unless (equal title raw)
            (put-text-property left suffix 'display title row)))
        (when (< suffix gap)
          (add-face-text-property suffix gap suffix-face nil row))
        (when (> left 1)
          (put-text-property 1 left 'display (bezel-sidebar--branch (- indent 7)) row))
        t))))

(defun bezel-sidebar--typeset (row gap start end room)
  "Lay out the task and status as separate spans, leaving the menu intact."
  (when-let* (bezel-sidebar--task ((bezel-chrome--svg-p))
              (word (substring-no-properties row start end))
              ((member word '("running" "ready" "stopped" "prompt" "permission"
                              "error" "failed" "crashed" "ci failed")))
              (icon (bezel-sidebar--indicator word (get-text-property start 'roost-tint row)))
              (at (- room 2 (car icon)))
              ((bezel-sidebar--title row gap at)))
    (put-text-property gap start 'display (list 'space :align-to (list at)) row)
    (remove-text-properties start end '(roost-tint nil) row)
    (add-text-properties start end (list 'display (cdr icon) 'bezel-sidebar-status word) row)
    (when (< end (length row))
      (put-text-property end (length row) 'display '(space :width (2)) row))
    t))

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

(defun bezel-sidebar--plus ()
  "A centered plus on the existing task button."
  (bezel-chrome--image
   21 17
   (format "<path d='M6 8.5h9 M10.5 4v9' stroke='%s' stroke-width='1.25' stroke-linecap='round'/>"
           (bezel-chrome--color 'muted))))

(defun bezel-sidebar--project (a gap plus width)
  "Align the project name, host, task count and native new-task control."
  (when-let* (((and (>= width 112) (button-at plus)
                    (not (bezel-panel--has a 'roost-status-failed))))
              (label (buffer-substring-no-properties a gap))
              ((string-match "\\`\\([^·\n]+\\) · \\([^·\n]+\\)\\'" label)))
    (let* ((host (match-string 1 label)) (project (match-string 2 label))
           (count (car (bezel-sidebar--group)))
           (total (format "%d task%s" count (if (= count 1) "" "s")))
           (w (- width 22))
           (host-x (+ 24 (bezel-sidebar--measure project 130 'semi-bold)))
           (end (+ host-x (bezel-sidebar--measure host 115)))
           (muted (bezel-chrome--color 'muted)))
      (when (< end (- w 5))
        (add-text-properties
         a plus
         (list 'bezel-sidebar-count count
               'display
               (bezel-chrome--image
                w 19
                (concat (bezel-chrome--text project 7 14 13 (bezel-chrome--color 'fg) 600)
                        (format "<circle cx='%d' cy='10' r='.8' fill='%s'/>" (- host-x 8) muted)
                        (bezel-chrome--text host host-x 14 11.5 muted)
                        (when (< (+ end (bezel-sidebar--measure total 115) 14) w)
                          (bezel-chrome--text total (- w 6) 14 11.5 muted 400 "end"))))))
        (put-text-property plus (1+ plus) 'display (bezel-sidebar--plus))
        t))))

(defun bezel-sidebar--utilities (width)
  "Keep the real conversation button, directory map and question help."
  (let ((muted (bezel-chrome--color 'muted))
        ;; Spend extra height between projects, never on every task.
        (tall (seq-every-p (lambda (w) (>= (window-body-height w t) 600))
                           (get-buffer-window-list (current-buffer) nil t))))
    (save-excursion
      (goto-char 1)
      (while (< (point) (point-max))
        (let ((a (point)) (b (line-end-position)))
          (cond
           ((and (eolp) (or (= a (point-min)) (get-text-property (1+ a) 'roost-new-conversation)))
            ;; Draw a single inset rule in the existing gap, clear of
            ;; text, links and their extending underlines.
            (let ((extra (and tall (> a (point-min)))))
              (put-text-property
               a (1+ a) 'line-prefix
               (propertize " " 'display
                           (bezel-chrome--image
                            (1- width) (if extra 18 7)
                            (format "<path d='M7 %sh%d' stroke='%s' stroke-width='.6'/>"
                                    (if extra 13.5 3.5) (- width 14) (bezel-chrome--color 'line)))))))
           ((and tall (eolp) (get-text-property (1+ a) 'bezel-sidebar-count))
            (put-text-property a (1+ a) 'line-spacing 7))
           ((and (get-text-property a 'roost-row-current) (> (- b a) 3)
                 (looking-at-p ".*  [⋯…]$")
                 (equal (get-text-property (1- b) 'help-echo) "mouse-1: actions"))
            (put-text-property (- b 3) (- b 2) 'display `(space :align-to (,(- width 21))))
            (put-text-property
             (- b 2) b 'display
             (bezel-chrome--image
              20 13
              (format (concat "<g fill='%s'><circle cx='6' cy='6.5' r='1'/>"
                              "<circle cx='10' cy='6.5' r='1'/><circle cx='14' cy='6.5' r='1'/></g>")
                      muted))))
           ((and (>= width 143) (get-text-property a 'roost-new-conversation) (button-at a)
                 (looking-at-p " New conversation$"))
            (put-text-property a b 'display
                               (bezel-chrome--image
                                142 17 (concat (bezel-chrome--icon 'plus 4 0.5 muted)
                                               (bezel-chrome--text "New conversation" 25 13 12 muted 500)))))
           ((and (looking-at-p "Start a task in$") (bezel-panel--has a 'roost-dim))
            (bezel-panel--type a (1+ b) 'muted 115 'semi-bold)
            (add-face-text-property b (1+ b) '(:underline nil :extend t))
            (put-text-property a b 'line-prefix (propertize " " 'display '(space :width (7)))))
           ((and (>= width 132) (eq (get-text-property a 'roost-project) 'other)
                 (looking-at-p " Other directory… +\\+$"))
            (put-text-property a (1- b) 'display
                               (bezel-chrome--image
                                (- width 22) 17 (bezel-chrome--text "Other directory…" 7 13 12.5
                                                                     (bezel-chrome--color 'fg))))
            (put-text-property (1- b) b 'display (bezel-sidebar--plus)))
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
                  (concat (format "<rect x='9' y='2' width='1.5' height='10' rx='.75' fill='%s'/>"
                                  (bezel-chrome--color 'warn))
                          (bezel-chrome--text (bezel-sidebar--fit request (- width 30) 115 'normal)
                                               17 11.5 11.5 muted)))))))))
        (forward-line)))))

(provide 'bezel-sidebar)
;;; bezel-sidebar.el ends here
