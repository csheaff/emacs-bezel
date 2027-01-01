;;; bezel-panel.el --- Roost task inspector -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-chrome)
(require 'button)
(defvar bezel-compact-roomier-tasks)
(defvar roost--tasks)
(defvar roost--buffer-task-key)
(declare-function roost--agent-name "roost" (agent))
(declare-function roost--latest-prompt "roost" (task))
(declare-function roost--prompt-text "roost" (task))
(declare-function roost--key-at-p "roost" (position))
(declare-function roost--pr-view "roost" (task))
(declare-function roost--pr-checks "roost" (task))

(defun bezel-panel--has (position face)
  (memq face (ensure-list (get-text-property position 'face))))

(defun bezel-panel--type (start end role &optional height weight)
  (when (< start end)
    (add-face-text-property
     start end (list :family bezel-sans-family :height (or height 120)
                     :foreground (bezel-chrome--color role) :weight (or weight 'normal)
                     :underline nil :slant 'normal))))

(defun bezel-panel--width ()
  "Use the smallest visible text area. Do not select another window."
  (let ((windows (get-buffer-window-list (current-buffer) nil t)))
    (when windows
      (apply #'min (mapcar (lambda (win) (window-body-width win t)) windows)))))

(defconst bezel-panel--indent (propertize " " 'display '(space :width (7)))
  "Inset inside the panel's native fringe.")

(defun bezel-panel--inset (start end)
  "Align a full line and its continuations with the panel's left edge."
  (add-text-properties start end (list 'line-prefix bezel-panel--indent
                                        'wrap-prefix bezel-panel--indent)))

(defun bezel-panel--divider (width section)
  "Use an existing half-line gap for a fine section divider."
  (when (and (>= width 220)
             (equal (get-text-property (point) 'face) '(:height 0.5))
             (save-excursion
               (forward-line 1)
               (or (and (bezel-panel--has (point) 'roost-label)
                        (not (looking-at-p "Checks\\(?:  \\|$\\)\\|Your latest prompt$")))
                   (get-text-property (point) 'bezel-panel-group)
                   (eq (get-text-property (point) 'roost-toggle) 'details)
                   (and (bezel-panel--has (point) 'roost-dim)
                        (looking-at-p "[0-9]+ files? ")))))
    (let* ((height (if (eq section 'brief) 19 13))
           (rule (bezel-chrome--image
                  (- width 5) height
                  (format "<path d='M7 %.1fH%d' stroke='%s' stroke-width='.6'/>"
                          (/ height 2.0) (- width 5) (bezel-chrome--color 'line)))))
      (put-text-property (point) (1+ (point)) 'line-prefix (propertize " " 'display rule)))))

(defun bezel-panel--key (text primary)
  "Optically centre the key's visible letters in a short keycap."
  (let* ((h (if bezel-compact-roomier-tasks 16 14))
         (bg (bezel-chrome--color (if primary 'soft 'bar)))
         (fg (bezel-chrome--color (if primary 'accent 'fg)))
         (case-fold-search nil)
         (offset (cond ((string-match-p "[gjpqy]" text) 1.9)
                       ((string-match-p "[acemnorsuvwxz]" text) 2.9)
                       (t 3.9))))
    (bezel-chrome--image
     17 h (concat (format "<rect width='17' height='%d' rx='4' fill='%s'/>" h bg)
                  (bezel-chrome--text text 8.5 (+ (/ h 2.0) offset)
                                       11 fg 600 "middle")))))

(defun bezel-panel--measure (a b height)
  "Measure a UI run explicitly. String metrics ignore buffer face remaps."
  (string-pixel-width
   (propertize (buffer-substring-no-properties a b)
               'face (list :family bezel-sans-family :height height))))

(defun bezel-panel--context (width elapsed &optional separate)
  "Keep project, host, agent and age on one quiet line when they fit.
With SEPARATE, Roost already displayed the age on a status line of its own."
  (save-excursion
    (goto-char (point-min))
    (when separate (forward-line 1))
    (when (and (bezel-panel--has (point) 'roost-dim)
               (looking-at "\\([^·\n]+\\) · \\([^·\n]+\\) · \\([^·\n]+\\)$"))
      (let* ((end (match-end 0))
             (host (match-string-no-properties 1))
             (project (match-string-no-properties 2))
             (agent (roost--agent-name (match-string-no-properties 3)))
             (where (concat project "  ·  " host "  ·  " agent))
             (age (when (and elapsed (not separate)) (concat elapsed " ago")))
             (face (list :family bezel-sans-family :height 120))
             (clock (- width 5 (if age (string-pixel-width (propertize age 'face face)) 0))))
        (when (and (stringp agent) (< (+ 18 (string-pixel-width (propertize where 'face face))) clock))
          (add-text-properties
           (point) end
           (list 'bezel-panel-context (or age t)
                 'help-echo (concat where (when age (concat " · Last update " age)))))
          ;; An alignment space inside a replacement string has no effect.
          ;; Give the age and the space their own runs in the original text.
          (put-text-property (point) (if age (- end 2) end) 'display where)
          (when age
            (put-text-property (- end 2) (1- end) 'display `(space :align-to (,clock)))
            (put-text-property (1- end) end 'display age))
          (bezel-panel--inset (point) end)
          (bezel-panel--type (point) end 'muted)
          ;; Only an extending face suppresses Roost's rule past the age.
          (when (eq (char-after end) ?\n)
            (add-face-text-property end (1+ end) '(:underline nil :extend t)))
          t)))))

(declare-function roost--light-behind "roost" (id face))

(defun bezel-panel--header-light (dot)
  "Match an opaque Roost canvas in DOT to its new header background.
Leave the original image in place so Roost continues to animate it."
  (when-let* ((id (get-text-property 0 'roost-light dot))
              ((fboundp 'roost--light-behind)))
    (roost--light-behind id 'header-line))
  dot)

(defun bezel-panel--identity (width)
  "Place Roost's collapse button beside the task name.
Only move elapsed time when the new context row can show it in full."
  (let* ((title (and (listp header-line-format) (nth 2 header-line-format)))
         (button (and title (cadr header-line-format)))
         (state (and title (nth 3 header-line-format))))
    (when (and (stringp title) (> (length title) 0)
               (eq (get-text-property 0 'face title) 'roost-title))
      (let* ((name (copy-sequence title))
             (font (list :family bezel-sans-family :foreground (bezel-chrome--color 'fg)
                         :height 155 :weight 'medium)))
        (add-face-text-property 0 (length name) font nil name)
        ;; An oversized name can take the entire header. In that case
        ;; Roost puts status in the buffer, before the context line.
        (setf (nth 2 header-line-format) name)
        (when (null state)
          (save-excursion
            (goto-char (point-min))
            (when (looking-at "● [[:alpha:] ]+?\\(?: for \\([0-9smhd]+\\)\\)?$")
              (let ((elapsed (match-string-no-properties 1)))
                (bezel-panel--inset (point) (line-end-position))
                (when (and (bezel-panel--context width elapsed t) elapsed)
                  (put-text-property (point) (1+ (point)) 'bezel-panel-context
                                     (concat elapsed " ago"))))))
          ;; Keep the toggle first if moving it would push it out of view.
          (when (< (+ 34 (string-pixel-width name)) width)
            (setq header-line-format
                  (list (propertize " " 'display '(space :align-to (7))) name button))))
        (when (and (>= width 190) (stringp state)
                   (string-match "\\` +\\(●\\) \\([[:alpha:] ]+?\\)\\(?: for \\([0-9smhd]+\\)\\)?\\'" state))
          (let* ((dot (match-string 1 state))
                 (word (match-string-no-properties 2 state))
                 (elapsed (match-string-no-properties 3 state))
                 (face (get-text-property 0 'face dot))
                 (ready (equal word "ready"))
                 (label (propertize (pcase word
                                      ("ready" "Agent ready")
                                      ("ci failed" "CI failed")
                                      ("permission" "Needs permission")
                                      (_ (capitalize word)))
                                    'face (cons (list :family bezel-sans-family :height 120
                                                      :weight 'normal)
                                                (ensure-list face))))
                 (at (- width 5 19 (string-pixel-width label))))
            (when (and (< (+ 34 (string-pixel-width name)) at)
                       (bezel-panel--context width elapsed))
              (if ready
                  (put-text-property 0 1 'display
                                     (bezel-chrome--image 14 15
                                       (bezel-chrome--icon 'check 0 -1 (bezel-chrome--color 'muted)))
                                     dot)
                (bezel-panel--header-light dot))
              (setq header-line-format
                    (list (propertize " " 'display '(space :align-to (7))) name button
                          (concat (propertize " " 'display `(space :align-to (,at)))
                                  dot (propertize " " 'display '(space :width (5))) label))))))))))

(defvar bezel-panel--before-changes nil
  "Insertion position for the current panel's already rendered context.")

(defun bezel-panel--move-before (position start end)
  "Move a complete rendered block from START to END before POSITION.
Use normal text edits here. Adjacent transpositions followed by a
deletion can misplace multibyte checkmarks in some Emacs builds."
  (let ((block (delete-and-extract-region start end)))
    (goto-char position)
    (insert block)))

(defun bezel-panel--arrange (original task)
  "Scope the layout to one task, before Roost binds commands and restores point."
  (let ((bezel-panel--before-changes
         (and (eq major-mode 'roost-task-info-mode)
              (bezel-chrome--svg-p) (bezel-panel--width)
              'start)))
    (funcall original task)))

(defun bezel-panel--changes (original task columns next)
  "Remember where changes begin. Move only routine actions below them.
Any warning, conflict, permission or unfamiliar next step stays at the top."
  (let* ((start (point)) (result (funcall original task columns next)))
    (when (and (eq bezel-panel--before-changes 'start) (= (point) (point-max)))
      (setq bezel-panel--before-changes start)
      (when (and (> (point) start) (stringp next)
                 (or (equal next "Review and commit its changes in Magit: r")
                     (string-match-p "\\`[#!][0-9]+ has every commit of the task's: P opens it\\'" next)))
        (save-match-data
          (save-excursion
            (goto-char start)
            (when (and (search-backward (concat "\n" next "\n") nil t)
                       (equal (get-text-property (point) 'face) '(:height 0.5))
                       (text-property-any (point) (match-end 0) 'face 'roost-key))
              (let ((end (match-end 0)))
                (cl-decf bezel-panel--before-changes (- end (point)))
                (bezel-panel--move-before (point) end (point-max)))))))
      (goto-char (point-max)))
    result))

(defun bezel-panel--reply (original task columns evidence)
  "Move Roost's own reply, if any, before the changes it describes.
Keep the brief, any blocking question and decisions ahead of it."
  (let* ((start (point)) (result (funcall original task columns evidence)))
    (when (and (integerp bezel-panel--before-changes)
               (< bezel-panel--before-changes start (point)) (= (point) (point-max)))
      (bezel-panel--move-before bezel-panel--before-changes start (point))
      (goto-char (point-max))
      (cl-incf bezel-panel--before-changes (- (point) start)))
    result))

(defun bezel-panel--question (original task)
  "Show the permission request immediately before its terminal action.
Scope the rearrangement to Roost's adjacent, unambiguous prompt and key.
Run before Roost assigns click maps and restores point."
  (let* ((start (point)) (result (funcall original task)))
    (when (and (< start (point)) (= (point) (point-max))
               (eq major-mode 'roost-task-info-mode)
               (display-graphic-p) (image-type-available-p 'svg)
               (>= (or (bezel-panel--width) 0) 255))
      (save-match-data
        (save-excursion
          (goto-char start)
          (forward-line -2)
          (when (and (looking-at "\nAnswer it in its terminal: \\(RET\\)\n\nWaiting for your answer\n")
                     (= start (1+ (match-end 1)))
                     (bezel-panel--has (match-beginning 1) 'roost-key)
                     (bezel-panel--has (+ start 1) 'roost-label)
                     (< (match-end 0) (point-max)))
            (delete-region (1+ start) (match-end 0))
            (put-text-property (1+ start) (point-max) 'bezel-panel-question t)
            (bezel-panel--move-before (point) start (point-max)))))
      (goto-char (point-max)))
    result))

(defun bezel-panel--suggestion (a b width)
  "Style a single Roost command, keeping its binding, help and click map."
  (when (>= width 245)
    (let* ((start (text-property-not-all a b 'roost-key-command nil))
           (cmd (and start (get-text-property start 'roost-key-command)))
           (raw (buffer-substring-no-properties a b))
           (label
            (when (and cmd (not (text-property-not-all start b 'roost-key-command cmd)))
              (cond
               ((and (= start a) (eq cmd 'roost-review)
                     (equal raw "Review and commit its changes in Magit: r"))
                "Review and commit in Magit")
               ((and (= start a) (eq cmd 'roost-open-task)
                     (equal raw "Answer it in its terminal: RET"))
                "Answer in terminal")
               ((and (eq cmd 'roost-pr)
                     (string-match "\\`\\([#!][0-9]+\\) has every commit of the task's: \\(P opens it\\)\\'" raw)
                     (= start (+ a (match-beginning 2)))
                     (not (text-property-not-all a start 'button nil))
                     (not (text-property-not-all a start 'keymap nil)))
                (concat "Open pull request " (match-string 1 raw)))))))
      (when label
        (let* ((w (- width 12))
               (height (if bezel-compact-roomier-tasks 26 23))
               (pr (eq cmd 'roost-pr))
               (ink (bezel-chrome--color (if pr 'fg 'accent)))
               (key (pcase cmd ('roost-review "r") ('roost-pr "P") (_ "RET"))))
          ;; The preceding PR state and the command form one target. Retain
          ;; the state in the buffer and on hover, with Roost's key hint.
          (when pr
            (dolist (prop '(keymap mouse-face pointer roost-key-command))
              (put-text-property a start prop (get-text-property start prop)))
            (put-text-property a b 'help-echo
                               (concat raw "\n" (get-text-property start 'help-echo))))
          (bezel-panel--inset a b)
          (when (and (< b (point-max)) (get-text-property (1+ b) 'roost-toggle))
            (put-text-property b (1+ b) 'line-spacing 10))
          (add-text-properties
           a b (list 'bezel-panel-suggestion w
                     'display
                     (bezel-chrome--image
                      w height
                      (concat
                       (format "<rect width='%d' height='%d' rx='4' fill='%s'/>"
                               w height (bezel-chrome--color (if pr 'bar 'soft)))
                       (bezel-chrome--text label 9 (+ (/ height 2.0) 4) 12.5 ink 500)
                       (bezel-chrome--text key (- w 10) (+ (/ height 2.0) 4)
                                            11.5 (if pr (bezel-chrome--color 'quiet) ink)
                                            500 "end")))))
          t)))))

(defun bezel-panel--action (label key width height primary &optional inset)
  "Draw a single target with a quiet shortcut at the trailing edge."
  (let ((fg (bezel-chrome--color (if primary 'accent 'muted)))
        (hint (bezel-chrome--color (if primary 'accent 'quiet)))
        (mid (+ (/ height 2.0) (or inset 0))))
    (bezel-chrome--image
     width (+ height (* 2 (or inset 0)))
     (concat (bezel-chrome--text label (- width 16) (+ mid 4) 11.5 fg 500 "end")
             (bezel-chrome--text key (- width 1) (+ mid 4) 11 hint 400 "end")))))

(defun bezel-panel--toolbar (a b width)
  "Fit complete commands into one row, using only the active Roost bindings.
Keep the native text and keymaps. Unfamiliar or narrow rows use plain text."
  (let ((pos a) items (gap 4) (height (if bezel-compact-roomier-tasks 22 20)))
    (while (and pos (< pos b))
      (let* ((end (next-single-property-change pos 'roost-key-command nil b))
             (cmd (get-text-property pos 'roost-key-command))
             (label (buffer-substring-no-properties pos end)))
        (if (and cmd (roost--key-at-p pos)
                 (string-match "^[!-~] [A-Za-z]+$" label)
                 (or (= end b) (and (< (+ end 2) b)
                                    (equal (buffer-substring-no-properties end (+ end 2)) "  "))))
            (progn
              (push (list pos end (substring label 2) (substring label 0 1) cmd) items)
              (setq pos (if (= end b) b (+ end 2))))
          (setq pos nil))))
    (when (and pos (cdr items))
      (let* ((n (length items))
             (available (min (- width 5 (* gap (1- n))) (* n 70)))
             (w (/ available n)) (extra (% available n)))
        (when (and (>= w 52)
                   (cl-every (lambda (item)
                               (<= (+ 22 (bezel-panel--measure (+ 2 (car item)) (cadr item) 115)) w))
                             items))
          (pcase-dolist (`(,start ,end ,label ,key ,cmd) (nreverse items))
            (let* ((size (+ w (if (> extra 0) 1 0)))
                   (primary (and (eq cmd 'roost-review)
                                 (text-property-any (point-min) a 'roost-key-command cmd))))
              (cl-decf extra)
              (add-text-properties
               start end (list 'display (bezel-panel--action label key size height primary)
                               'bezel-panel-action size))
              (when (< end b)
                (put-text-property end (+ end 2) 'display (list 'space :width (list gap))))))
          t)))))

(defun bezel-panel--file-hint (a b width)
  "Keep the viewed state separate from the action that changes it."
  (when (and (>= width 255)
             (looking-at "Not looked at yet: \\(.\\) marks it looked at$")
             (eq (get-text-property (match-beginning 1) 'roost-key-command) 'roost-mark-looked))
    (let ((key (match-string-no-properties 1)) (start (match-beginning 1)))
      (bezel-panel--inset a b)
      (bezel-panel--type a (- start 2) 'muted)
      (put-text-property a (- start 2) 'display "Not viewed")
      (put-text-property (- start 2) start 'display (list 'space :align-to (list (- width 101))))
      (put-text-property start b 'display
                         (bezel-panel--action "Mark viewed" key 96
                                               (if bezel-compact-roomier-tasks 20 18) nil))
      t)))

(defun bezel-panel--keys (a b width)
  "Keep Roost's command spans, including the words next to each shortcut."
  (let ((pos a) keys
        (toolbar (and (get-text-property a 'roost-key-command)
                      (bezel-panel--has a 'help-key-binding))))
    (while (< pos b)
      (let* ((cmd (get-text-property pos 'roost-key-command))
             (end (next-single-property-change pos 'roost-key-command nil b)))
        (when cmd
          (let ((k pos))
            (while (and (< k end) (not (roost--key-at-p k))) (cl-incf k))
            ;; Multi-key bindings and non-ASCII glyphs keep the text fallback.
            (when (and (< k end) (or (= (1+ k) end) (not (roost--key-at-p (1+ k))))
                       (<= 33 (char-after k) 126) (not (get-text-property k 'display)))
              (push k keys)
              (when (and toolbar (= k pos)) (bezel-panel--type (1+ k) end 'fg)))))
        (setq pos end)))
    (when (and keys (not toolbar))
      (let* ((height (if (bezel-panel--has a 'roost-dim) 120 130))
             (needed (bezel-panel--measure a b height)))
        (dolist (k keys)
          (cl-incf needed (- 17 (bezel-panel--measure k (1+ k) height))))
        (when (or (<= (+ needed (if (get-text-property a 'line-prefix) 19 3)) width)
                  ;; An inline hint in prose that already wraps can keep its keycap.
                  (and (>= width 250) (> needed (+ width 35))))
          (dolist (k keys)
            (let ((primary (not (bezel-panel--has k 'roost-dim))))
              (put-text-property k (1+ k) 'display
                                 (bezel-panel--key (buffer-substring-no-properties k (1+ k)) primary)))))))))

(defun bezel-panel--join-files (width)
  "Join only a complete, single-group summary to its native disclosure.
Keep any ahead count with its group. Leave unfamiliar metadata alone."
  (when (and (looking-at (concat "^\\([0-9]+ files?\\)\\( \\+[0-9]+ −[0-9]+\\)"
                                 "\\( · [0-9]+ ahead\\)?\n"
                                 "  \\([▸▾]\\) \\(Uncommitted\\|Committed\\|[0-9]+ files?\\)$"))
             (bezel-panel--has (point) 'roost-dim)
             (eq 'files (get-text-property (match-beginning 4) 'roost-toggle))
             (get-text-property (match-beginning 4) 'button))
    (let* ((end (match-end 0))
           (props (text-properties-at (match-beginning 4)))
           (count (match-string-no-properties 1))
           (totals (match-string 2))
           (ahead (match-string-no-properties 3))
           (open (equal (match-string 4) "▾"))
           (group (match-string-no-properties 5))
           (heading (if ahead count (replace-regexp-in-string " file" " changed file" count)))
           (note (concat (when open group) ahead))
           (label (concat count (if open " ▾" " ▸") note)))
      (when (and (or open (equal group count))
                 (< (+ 42 (string-pixel-width (propertize heading 'face
                                           (list :family bezel-sans-family :height 130 :weight 'medium)))
                       (string-pixel-width (propertize note 'face
                                           (list :family bezel-sans-family :height 115)))
                       (string-pixel-width totals)) width))
        (add-text-properties 0 (length label) props label)
        (put-text-property 0 (length label) 'bezel-panel-group t label)
        (put-text-property (length count) (+ 2 (length count)) 'display
                           (bezel-chrome--symbol (if open 'expand 'collapse) 18) label)
        (put-text-property 0 (length count) 'display heading label)
        (delete-region (point) end)
        (insert label totals)))))

(defun bezel-panel--file-rows (start end width)
  "Lay out the visible file rows before Roost restores point by column."
  (let ((removed 15))
    (goto-char start)
    (while (re-search-forward "−[0-9]+$" end t)
      (when (bezel-panel--has (match-beginning 0) 'roost-diff-removed)
        (setq removed (max removed (string-pixel-width (match-string 0))))))
    (goto-char start)
    (while (< (point) end)
      (let* ((a (point)) (b (line-end-position)) (path (+ a 2)))
        (cond
         ((and (looking-at-p "    Committed$") (bezel-panel--has (+ a 4) 'roost-dim))
          ;; Only the first group is a disclosure button.
          (bezel-panel--type a b 'muted 120 'medium)
          (put-text-property a (+ a 4) 'display '(space :width (7))))
         ((and (< path b) (looking-at-p "  ") (bezel-panel--has path 'roost-field)
               (button-at path))
          (let ((help (get-text-property path 'help-echo))
                (gap (next-single-property-change path 'button nil b)))
            (when (and (stringp help) (string-suffix-p "\nmouse-1: show its changes" help)
                       (not (text-property-not-all a path 'keymap nil))
                       (not (text-property-not-all gap b 'keymap nil)))
              (bezel-panel--file a b path width removed))))))
      (forward-line 1))))

(defun bezel-panel--group-files (original task columns)
  "Fit the file list and join its disclosure to the summary for a single group."
  (let* ((start (point)) (result (funcall original task columns))
         (files (alist-get 'files task)))
    (when (and (< start (point)) files (eq major-mode 'roost-task-info-mode)
               (display-graphic-p) (image-type-available-p 'svg))
      (when-let* ((width (bezel-panel--width)))
        (save-excursion
          (save-match-data
            (bezel-panel--file-rows start (point) width)
            (let ((local (lambda (file) (or (alist-get 'uncommitted file) (alist-get 'untracked file)))))
              (when (and (>= width 255)
                         (or (seq-every-p local files) (not (seq-some local files))))
                (goto-char start)
                (forward-line -1)
                (bezel-panel--join-files width)))))))
    result))

(defvar bezel-panel--file-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'bezel-panel--open-change)
    map))

(defun bezel-panel--open-change (event)
  "Forward a click on the icon or statistics to this row's file button."
  (interactive "e")
  (mouse-set-point event)
  (when-let* ((a (line-beginning-position))
              ((eq (get-text-property a 'keymap) bezel-panel--file-map))
              (path (text-property-not-all a (line-end-position) 'button nil))
              (button (button-at path)))
    (button-activate button)))

(defun bezel-panel--fit-path (path end room)
  "Fit the button in ROOM pixels, keeping the filename and original text."
  (when (> (string-pixel-width (buffer-substring path end)) room)
    (let* ((dots (propertize "…" 'face (get-text-property path 'face)))
           (lo path) (hi end))
      (while (> (- hi lo) 1)
        (let ((mid (/ (+ lo hi) 2)))
          (if (<= (string-pixel-width (concat dots (buffer-substring mid end))) room)
              (setq hi mid)
            (setq lo mid))))
      ;; Keep a combining mark with its base character in the hidden prefix.
      (while (and (< hi end) (memq (get-char-code-property (char-after hi) 'general-category)
                                  '(Mn Mc Me)))
        (setq hi (1+ hi)))
      ;; On exceptionally small panes, prefer wrapping to hiding the whole name.
      (when (< hi end)
        (put-text-property path hi 'display dots)))))

(defun bezel-panel--file (a b path width &optional removed)
  "Style the path button.  REMOVED reserves pixels for a file list's deletions."
  (let* ((end (next-single-property-change path 'button nil b))
         (help (get-text-property path 'help-echo)))
    (bezel-panel--type path end 'fg 125)
    (when (and (= (- path a) 2) (or removed (>= width 245)))
      (put-text-property a path 'display '(space :width (7))))
    (when removed
      (let ((props (list 'keymap bezel-panel--file-map 'pointer 'hand 'help-echo help)))
        (add-text-properties a path props)
        (add-text-properties end b props)
        (put-text-property a b 'mouse-face 'highlight)
        (when (< b (point-max)) (put-text-property b (1+ b) 'line-spacing 1))))
    (when (< end b)
      (bezel-panel--counts a b end width 0 removed))
    end))

(defun bezel-panel--counts (a b gap width inset &optional removed)
  "Right-align the counts after GAP in an available WIDTH of pixels.
For a file list, reserve REMOVED pixels for deletions and fit the path."
  (let* ((first (save-excursion (goto-char gap) (skip-chars-forward " " b) (point)))
         (last (next-single-property-change first 'face nil b))
         (negative (and (< (1+ last) b) (= (char-after last) 32)
                        (bezel-panel--has (1+ last) 'roost-diff-removed)))
         (right (- width 5))
         (del (and negative (string-pixel-width (buffer-substring (1+ last) b))))
         ;; The binary label inherits the panel's remapped UI font.
         (amount (if (and removed (bezel-panel--has first 'roost-dim))
                     (bezel-panel--measure first last 120)
                   (string-pixel-width (buffer-substring first last))))
         (start (- right amount (if del (+ 10 (max (or removed 15) del)) 0))))
    (when (and (< gap first b) (or negative (= last b)))
      (when removed
        (let ((path (+ a 2)))
          (bezel-panel--fit-path path gap (- start (string-pixel-width (buffer-substring a path)) 7))))
      (when (< (+ (string-pixel-width (buffer-substring a gap)) inset 6) start)
        (put-text-property gap first 'display `(space :align-to (,start)))
        (add-face-text-property first b (list :foreground (bezel-chrome--color 'muted)))
        (when del
          (put-text-property last (1+ last) 'display `(space :align-to (,(- right del)))))))))

(defun bezel-panel--prose (a b width &optional section)
  "Prefer a sentence break when a short answer fits on two lines."
  (let ((case-fold-search nil)
        (room (- width 12)))
    (bezel-panel--inset a b)
    (when (and section (not (text-property-not-all a b 'keymap nil))
               (not (text-property-not-all a b 'button nil))
               (= b (next-single-property-change a 'face nil b)))
      (bezel-panel--type a b 'fg (if (eq section 'prompts) 125 135)
                         (if (eq section 'question) 'semi-bold 'normal)))
    ;; Only reflow plain prose where both sentences fit independently.
    ;; Leave links, code, styled spans and the actual space untouched.
    (when (and (< (- b a) 150) (= b (next-single-property-change a 'face nil b))
               (not (text-property-not-all a b 'display nil))
               (not (text-property-not-all a b 'keymap nil))
               (not (text-property-not-all a b 'button nil))
               (re-search-forward "[.!?] [[:upper:]]" b t))
      (let* ((break (- (point) 2)) (size (if (memq section '(reply question)) 135 125))
             (total (bezel-panel--measure a b size)))
        (when (and (> total room)
                   (<= (max (bezel-panel--measure a break size)
                            (bezel-panel--measure (1+ break) b size)) room))
          (put-text-property break (1+ break) 'display "\n"))))))

(defun bezel-panel--status (label width role &optional size)
  "Align a compact LABEL to the same right edge as the file totals."
  (let* ((text (propertize label 'bezel-panel-status role
                           'face (list :family bezel-sans-family :height (or size 120)
                                       :foreground (bezel-chrome--color role)
                                       :weight 'normal)))
         (x (- width 5 (string-pixel-width text))))
    (concat (propertize "  " 'display (list 'space :align-to (list x))) text)))

(defun bezel-panel--pr-row (width)
  "Join Roost's number and state to the heading, preserving both buttons.
Leave branch notes, unfamiliar layouts and long identifiers in native form."
  (when (and (looking-at (concat "\n\\(Pull request\\)\n  \\([#!][0-9]\\{1,9\\}\\)"
                                 "\\(?:  \\([^\n]+\\)\\)?\n"
                                 "\\(Open\\|Draft\\|Merged\\|Closed\\)\\( · \\|$\\)"))
             (bezel-panel--has (match-beginning 1) 'roost-label)
             (get-text-property (match-beginning 2) 'button)
             (< (+ 165 (* 8 (length (match-string 2)))) width)
             (or (not (match-beginning 3)) (get-text-property (match-beginning 3) 'button)))
    (let* ((title (match-string 1)) (number (match-string 2))
           (url (match-string 3)) (state (match-string-no-properties 4))
           (tail (/= (match-end 5) (match-end 4))) (end (match-end 5)))
      (add-face-text-property 0 (length number)
                              (list :family bezel-sans-family :height 130 :weight 'medium
                                    :foreground (bezel-chrome--color 'fg)) nil number)
      ;; Keep the original URL selectable, with its native tooltip and action.
      (when url
        (put-text-property 0 (length url) 'display "↗" url)
        (add-face-text-property 0 (length url)
                                (list :foreground (bezel-chrome--color 'muted) :underline nil)
                                nil url))
      (forward-char)
      (delete-region (point) end)
      (insert title "  " number (if url (concat " " url) "")
              (bezel-panel--status state width 'muted))
      (when tail
        (insert "\n")
        (put-text-property (point) (1+ (point)) 'display (upcase (string (char-after))))
        (bezel-panel--type (point) (line-end-position) 'muted)
        (when (< (line-end-position) (point-max))
          (put-text-property (line-end-position) (line-beginning-position 2) 'line-spacing 2))
        (when (re-search-forward "\\bconflicts$" (line-end-position) t)
          (bezel-panel--type (match-beginning 0) (point) 'bad))))))

(defun bezel-panel--check-line (width)
  "Align named checks and keep failures distinct even without colour."
  (when (looking-at "… 1 pending: \\(.+\\)$")
    (let ((name (match-string 1)))
      (save-excursion
        (forward-char 2)
        (delete-region (point) (line-end-position))
        (insert name (propertize " pending" 'line-prefix "  " 'wrap-prefix "  ")))))
  (let* ((a (point)) (b (line-end-position))
         (role (if (eq (char-after) ?✗) 'bad 'muted)))
    (bezel-panel--type (+ a 2) b 'fg 125)
    (cond
     ((and (looking-at "[✗…] \\(.+\\) \\(failed\\|pending\\)$")
           (not (string-match-p "^[0-9]+\\(?: more\\)?$" (match-string 1))))
      (let* ((label (match-beginning 2))
             (word (capitalize (match-string-no-properties 2))))
        (put-text-property a (+ a 2) 'display "")
        (bezel-panel--type label b role 120 (if (eq role 'bad) 'semi-bold 'normal))
        (put-text-property label b 'display word)
        (let ((right (- width 5 (string-pixel-width (buffer-substring label b)))))
          (when (< (+ 18 (bezel-panel--measure (+ a 2) (1- label) 125)) right)
            (put-text-property (1- label) label 'display (list 'space :align-to (list right)))))))
     ((looking-at "… [0-9]+ pending: ")
      (bezel-panel--type (+ a 2) (match-end 0) role))
     (t (bezel-panel--type (+ a 2) b role)))))

(defun bezel-panel--local-check (original task &optional heading)
  "Keep a local run, including multiline commands, output and age, together."
  (let ((start (point)))
    (prog1 (funcall original task heading)
      (when (and bezel-panel--before-changes (< start (point)))
        (put-text-property start (point) 'bezel-panel-local-check t)))))

(defun bezel-panel--checks-row (counts width)
  "Collect counts in the heading. Keep job names, scope and local runs."
  (pcase-let* ((`(,passed ,failed ,pending) counts)
               (parts (delq nil (list (when (> failed 0) (format "%d failed" failed))
                                      (when (> pending 0) (format "%d pending" pending))
                                      (when (> passed 0) (format "%d passed" passed)))))
               (summary (string-join parts "  ·  "))
               (text (propertize summary 'face (list :family bezel-sans-family :height 115))))
    (end-of-line)
    (when (and parts (< (+ 75 (string-pixel-width text)) width))
      (insert (bezel-panel--status summary width 'muted 115))
      ;; A failure named below has its own red status. If no job name was
      ;; supplied, reserve that emphasis for the failure count alone.
      (when (and (> failed 0)
                 (save-excursion (forward-line 1) (looking-at-p "✗ [0-9]+ failed$")))
        (let ((from (- (point) (length summary))))
          (bezel-panel--type from (+ from (length (car parts))) 'bad 115 'medium)))
      (save-excursion
        (forward-line 1)
        (while (and (equal (get-text-property (point) 'line-prefix) "  ")
                    (looking-at "[✓✗…] \\(.*\\)$"))
          (if (member (match-string-no-properties 1) parts)
              (delete-region (point) (line-beginning-position 2))
            (forward-line 1)))))
    (forward-line 1)
    (while (equal (get-text-property (point) 'line-prefix) "  ")
      (cond
       ((looking-at "Run on \\([#!][0-9]+\\) as pushed, not on uncommitted changes$")
        (let* ((raw (match-string-no-properties 0))
               (short (format "Only code pushed to %s was checked." (match-string-no-properties 1))))
          (add-text-properties (point) (line-end-position)
                               (list 'display short 'help-echo raw))
          (bezel-panel--type (point) (line-end-position) 'muted 115)))
       ((looking-at "[✗…✓] ") (bezel-panel--check-line width)))
      (forward-line 1))
    (when (get-text-property (point) 'bezel-panel-local-check)
      (goto-char (next-single-property-change (point) 'bezel-panel-local-check nil (point-max))))))

(defun bezel-panel--review (original task)
  "Keep the PR and its checks together before Roost restores marks and scroll.
Use the rendered worktree PR, including all its original review information."
  (let* ((start (point)) (result (funcall original task)))
    (when (and (> (point) start) (= (point) (point-max)) (eq major-mode 'roost-task-info-mode)
               (bezel-chrome--svg-p))
      (when-let* ((width (bezel-panel--width)))
        (save-match-data
          (let ((case-fold-search nil)
                (counts (roost--pr-checks (roost--pr-view task)))
                (from start))
            (goto-char start)
            (bezel-panel--pr-row width)
            (goto-char start)
            (if (and counts (re-search-backward "^Checks\n[✓✗…] " nil t)
                     (bezel-panel--has (point) 'roost-label)
                     (equal (get-text-property (line-beginning-position 2) 'line-prefix) "  ")
                     (eq (char-before) ?\n))
                (let ((checks (point)) (size (- (point-max) start)))
                  (setq from (1- checks))
                  (bezel-panel--move-before from start (point-max))
                  (goto-char (+ checks size))
                  (bezel-panel--checks-row counts width))
              (goto-char (point-max)))
            (when (and (integerp bezel-panel--before-changes)
                       (< bezel-panel--before-changes from (point)))
              (bezel-panel--move-before bezel-panel--before-changes from (point)))
            (goto-char (point-max))))))
    result))

(defun bezel-panel--task ()
  (when (and (boundp 'roost--buffer-task-key) (boundp 'roost--tasks))
    (gethash roost--buffer-task-key roost--tasks)))

(defun bezel-panel--heading (a b width)
  "Put the agent and brief age opposite the heading when both fit."
  (let* ((end (next-single-property-change a 'face nil b))
         (note (save-excursion (goto-char end) (skip-chars-forward " " b) (point)))
         (title (buffer-substring-no-properties a end))
         (brief (equal title "Where it stands"))
         (reply (equal title "Agent's latest reply"))
         (agent (when-let* ((id (and reply (alist-get 'agent (bezel-panel--task))))
                            ((stringp id))) (roost--agent-name id))))
    (bezel-panel--type a end 'fg (if brief 135 130) 'medium)
    (when (and (< b (point-max)) (>= width 220))
      (put-text-property b (1+ b) 'line-spacing (if brief 5 2)))
    (when (>= width 180)
      (bezel-panel--inset a b)
      (cond
       ((and agent (<= 1 (length agent) 14)
             (equal (buffer-substring-no-properties note b) "its own account"))
        (put-text-property a end 'display "Latest reply")
        (add-text-properties note b (list 'display agent 'help-echo
                                         "The agent’s report is separate from check results.")))
       ((and reply agent (= end b))
        (put-text-property a end 'display (concat "Latest reply from " agent))))
      (when (and (< end note b) (bezel-panel--has note 'roost-dim))
        (bezel-panel--type note b 'muted)
        (let* ((label (buffer-substring-no-properties note b))
               (age (get-text-property (point-min) 'bezel-panel-context))
               (x (- width 5 (string-pixel-width (buffer-substring note b)))))
          ;; Elide the duplicate age only if this really is the current
          ;; update. A missed summary always retains its own timestamp.
          (cond
           ((and brief (stringp age) (string-suffix-p (concat " · " age) label)
                 (not (save-excursion (forward-line 1)
                                      (looking-at-p "No summary in the latest reply\\."))))
            (put-text-property a end 'help-echo label)
            (put-text-property end b 'display ""))
           ((< (+ 18 (string-pixel-width (buffer-substring a end))) x)
            (put-text-property end note 'display `(space :align-to (,x))))
           ;; Keep a stale timestamp together on narrow panels. The agent
           ;; is already named immediately above it in the task context.
           ((and brief (stringp age) (string-match " · \\([0-9smhd]+ ago\\)\\'" label))
            (let* ((start (+ note (match-beginning 1)))
                   (left (- width 5 (string-pixel-width (buffer-substring start b)))))
              (when (< (+ 13 (string-pixel-width (buffer-substring a end))) left)
                (put-text-property a end 'help-echo label)
                (put-text-property end start 'display `(space :align-to (,left))))))))))))


(defconst bezel-panel--value-x 85)
(defconst bezel-panel--edit-width 82)

(defun bezel-panel--field (label value &optional key action)
  "Build one native row before Roost assigns the command to KEY and ACTION."
  (concat (propertize "  " 'bezel-panel-field t 'display '(space :width (7)))
          (propertize label 'face 'roost-dim)
          (propertize "  " 'display (list 'space :align-to (list bezel-panel--value-x)))
          (propertize value 'face (if (equal label "PR follow-up") 'roost-prose 'roost-field))
          (when key (concat "  " key " " action))
          "\n"))

(defun bezel-panel--compact-fields (start width)
  "Reflow only complete, recognized entries. Keep extra branch and agent notes."
  (save-excursion
    (goto-char start)
    (when (re-search-forward (concat "^  Branch\n\\([^,\n]+\\), from \\([^,\n]+\\), "
                                     "merges into \\([^\n]+?\\) (\\(B\\) changes that)\n") nil t)
      (let ((from (match-beginning 0)) (to (match-end 0))
            (branch (match-string-no-properties 1)) (base (match-string-no-properties 2))
            (target (match-string-no-properties 3)) (key (match-string 4))
            (room (- width bezel-panel--value-x 10)))
        (when (and (bezel-panel--has (+ from 2) 'roost-dim)
                   (bezel-panel--has (match-beginning 4) 'roost-key)
                   (cl-every (lambda (pair)
                               (<= (string-pixel-width (propertize (car pair) 'face 'roost-field))
                                   (cdr pair)))
                             (list (cons branch room) (cons base room)
                                   (cons target (- room bezel-panel--edit-width)))))
          (delete-region from to)
          (insert (bezel-panel--field "Branch" branch)
                  (bezel-panel--field "Based on" base)
                  (bezel-panel--field "Merge into" target key "Retarget")))))
    (goto-char start)
    (when (re-search-forward (concat "^  Pull request\n"
                                     "\\(?:waits on you when it needs work (\\(L\\) leaves it to its agent)"
                                     "\\|left to its agent, which Roost tells when it needs work "
                                     "(\\(L\\) takes it back)\\)\n") nil t)
      (let ((key (if (match-beginning 1) 1 2)))
        (when (and (bezel-panel--has (+ (match-beginning 0) 2) 'roost-dim)
                   (bezel-panel--has (match-beginning key) 'roost-key))
          (let ((row (bezel-panel--field "PR follow-up" (if (= key 1) "You" "Agent")
                                          (match-string key) (if (= key 1) "Delegate" "Take back"))))
            (delete-region (match-beginning 0) (match-end 0))
            (insert row)))))))

(defun bezel-panel--fields (original task columns &optional under)
  "Keep the wide panel and narrow text fallback in Roost's original format."
  (let* ((start (point)) (result (funcall original task columns under)))
    (when (and under (= (point) (point-max)) (eq major-mode 'roost-task-info-mode)
               (display-graphic-p) (image-type-available-p 'svg))
      (when-let* ((width (bezel-panel--width)) ((>= width 255)))
        (save-match-data (bezel-panel--compact-fields start width))
        (goto-char (point-max))))
    result))

(defun bezel-panel--field-style (a b width)
  (let ((key (text-property-not-all a b 'roost-key-command nil)))
    (bezel-panel--type (+ a 2) (next-single-property-change (+ a 2) 'face nil b) 'muted)
    (when (and key (memq (get-text-property key 'roost-key-command)
                         '(roost-retarget roost-leave-pull-request))
               (not (text-property-not-all key b 'roost-key-command
                                           (get-text-property key 'roost-key-command))))
      (let ((label (buffer-substring-no-properties (+ key 2) b))
            (shortcut (buffer-substring-no-properties key (1+ key))))
        (put-text-property (- key 2) key 'display
                           (list 'space :align-to (list (- width 5 bezel-panel--edit-width))))
        (add-text-properties
         key b (list 'bezel-panel-action bezel-panel--edit-width
                     'display (bezel-panel--action label shortcut bezel-panel--edit-width
                                                   (if bezel-compact-roomier-tasks 20 18) nil 1)
                     'help-echo (pcase label
                                  ("Retarget" "Change the branch this task merges into (B)")
                                  ("Delegate" "Delegate pull request follow-up to the agent (L)")
                                  (_ "Take back pull request follow-up (L)"))))))))

(defun bezel-panel--detail (a b)
  "Align expanded metadata with the title of its disclosure."
  (cond
   ((and (> (- b a) 2) (looking-at "  ") (bezel-panel--has (+ a 2) 'roost-dim))
    (put-text-property a (+ a 2) 'display '(space :width (7)))
    (when (looking-at-p "  Pull request$")
      (put-text-property (+ a 2) b 'display "Pull request follow-up"))
    (bezel-panel--type (+ a 2) b 'muted))
   ((equal (get-text-property a 'line-prefix) "  ")
    (bezel-panel--inset a b)
    (when (and (looking-at "waits on you when it needs work (\\(L\\) leaves it to its agent)$")
               (get-text-property (match-beginning 1) 'roost-key-command))
      (put-text-property a (match-beginning 1) 'display "You handle feedback   ")
      (put-text-property (match-end 1) b 'display "  Delegate to agent"))
    (when (and (save-excursion (forward-line -1) (looking-at-p "  Branch$"))
               (looking-at "\\([^,\n]+\\), from "))
      (add-face-text-property a (match-end 1)
                              (list :family bezel-mono-family :height 115))))))

(defun bezel-panel--disclosure (a b width section)
  "Use the existing disclosure button for the entire header and preview."
  (let* ((task (bezel-panel--task))
         (open (eq (char-after a) ?▾))
         (prompts (eq section 'prompts))
         (title (if prompts "Prompts" "Details"))
         (height (if bezel-compact-roomier-tasks 20 18))
         (room (- width 98))
         (face (list :family bezel-sans-family :height 115))
         (note (cond ((and prompts (not open))
                      (buffer-substring-no-properties (+ a 2) b))
                     ((and prompts task)
                      (cond ((and (roost--prompt-text task) (roost--latest-prompt task))
                             "Original and latest")
                            ((roost--latest-prompt task) "Latest")
                            (t "Original")))
                     ((not open) (alist-get 'branch task)))))
    (when (and (stringp note) (> (string-pixel-width (propertize note 'face face)) room))
      (let ((lo 0) (hi (length note)))
        (while (> (- hi lo) 1)
          (let* ((mid (/ (+ lo hi) 2))
                 (candidate (concat (substring note 0 mid) "…")))
            (if (<= (string-pixel-width (propertize candidate 'face face)) room)
                (setq lo mid)
              (setq hi mid))))
        (put-text-property a b 'help-echo note)
        (when (and prompts (string-match "\\s-\\S-*$" (substring note 0 (1+ lo)))
                   (< (- lo (match-beginning 0)) 7))
          (setq lo (match-beginning 0)))
        (setq note (concat (string-trim-right (substring note 0 lo)) "…"))))
    (put-text-property
     a b 'display
     (bezel-chrome--image
      (- width 5) height
      (concat (bezel-chrome--icon (if open 'expand 'collapse) (- width 20) (/ (- height 16) 2.0)
                                   (bezel-chrome--color 'muted))
              (bezel-chrome--text title 7 (+ (/ height 2.0) (if prompts 3.5 4.5))
                                   13 (bezel-chrome--color 'fg) 600)
              (when (stringp note)
                (bezel-chrome--text note (- width 25) (+ (/ height 2.0) 3.5)
                                     11.5 (bezel-chrome--color 'muted) 400 "end")))))))

(defun bezel-panel--prompt-pair (a b)
  "Number two plain prompt paragraphs in order under Original and latest.
Keep Roost's heading in the buffer and keep it visible for longer exchanges."
  (let ((first (line-beginning-position -1))
        (last (line-beginning-position 2)))
    (when (and (< first a b last (point-max))
               (eq (char-before (1- a)) ?\n)
               (eq (get-text-property (line-beginning-position -2) 'roost-toggle) 'prompts)
               (bezel-panel--has first 'roost-prose)
               (bezel-panel--has last 'roost-prose)
               (save-excursion (forward-line 2) (eolp))
               (not (text-property-not-all first (line-end-position 2) 'button nil)))
      ;; Redisplay uses the prefix at the start of the hidden heading.
      (put-text-property (1- a) last 'display "")
      (cl-loop for pos in (list first (1- a))
               for end in (list (- a 2) (line-end-position 2))
               for number in '("1" "2")
               for prefix = (bezel-chrome--image
                             23 15 (bezel-chrome--text number 11 11.5 11
                                                        (bezel-chrome--color 'muted)
                                                        500 "middle"))
               do (put-text-property pos end 'line-prefix (propertize " " 'display prefix))
               do (put-text-property pos end 'wrap-prefix (propertize " " 'display '(space :width (23)))))
      t)))

(defun bezel-panel--brief-row (a b width)
  "Align the summary and emphasize only questions identified by Roost.
Keep the agent's prose as ordinary, selectable, naturally wrapped text."
  (when-let* (((bezel-panel--has a 'roost-dim))
              (gap (text-property-not-all a b 'display nil))
              ((eq (car-safe (get-text-property gap 'display)) 'space))
              (value (next-single-property-change gap 'display nil b))
              ((< a gap value b))
              ((bezel-panel--has value 'roost-prose)))
    (let* ((asks (bezel-panel--has value 'roost-status-permission))
           (end (min (1+ b) (point-max)))
           (x (if (>= width 225) bezel-panel--value-x 73))
           (wash (when asks (list :background (bezel-chrome--color 'soft) :extend t))))
      (bezel-panel--type a gap (if asks 'accent 'muted) 120 (if asks 'medium 'normal))
      (bezel-panel--type value b 'fg (if (< width 225) 125 135))
      (when (< b end)
        (put-text-property b end 'line-spacing (if bezel-compact-roomier-tasks 3 2)))
      (when asks
        (add-face-text-property a end wash)
        (add-face-text-property value b '(:weight semi-bold)))
      (when (>= width 165)
        (put-text-property gap value 'display `(space :align-to (,x)))
        (add-text-properties
         a end (list 'line-prefix (propertize " " 'display '(space :width (7)) 'face wash)
                     'wrap-prefix (propertize " " 'display `(space :width (,x)) 'face wash)))))
    t))

(defun bezel-panel--line (a b width details section)
  (let* ((toggle (get-text-property a 'roost-toggle))
         (buttons (text-property-not-all a b 'roost-key-command nil))
         (file (text-property-not-all a b 'button nil))
         (file-row (and file (bezel-panel--has file 'roost-field))))
    (cond
     ((get-text-property a 'bezel-panel-group)
      (let* ((gap (next-single-property-change a 'bezel-panel-group nil b))
             (end (next-single-property-change a 'display nil gap)))
        (bezel-panel--inset a b)
        (bezel-panel--type a end 'fg 130 'medium)
        (bezel-panel--type end gap 'muted 115)
        (when (< b (point-max)) (put-text-property b (1+ b) 'line-spacing 2))
        (bezel-panel--counts a b gap width 7)))
     ((and (= a (point-min)) (bezel-panel--has a 'roost-dim))
      (unless (get-text-property a 'bezel-panel-context)
        (bezel-panel--type a (min (1+ b) (point-max)) 'muted)))
     ((bezel-panel--suggestion a b width))
     ((and (memq toggle '(prompts details)) (>= width 255)
           (memq (char-after a) '(?▸ ?▾)) (button-at a))
      (bezel-panel--disclosure a b width toggle))
     ((and (memq toggle '(reply prompt latest-prompt)) (>= width 255))
      (bezel-panel--type a b 'accent 120 'medium)
      (bezel-panel--inset a b))
     ((and (eq toggle 'files) (looking-at-p "  ▾ \\(Uncommitted\\|Committed\\)$"))
      (bezel-panel--type a b 'muted 120 'medium)
      (put-text-property a (+ a 4) 'display (bezel-chrome--symbol 'expand 19)))
     ((and toggle (memq toggle '(prompts details files)))
      (let ((p (save-excursion (goto-char a) (skip-chars-forward " " b) (point))))
        (when (and (< p b) (memq (char-after p) '(?▸ ?▾)))
          (let ((preview (and (eq toggle 'prompts) (eq (char-after p) ?▸))))
            (bezel-panel--type a b (if preview 'muted 'fg) 120
                                (if preview 'normal 'medium)))
          (put-text-property a (min b (+ p 2)) 'display
                             (bezel-chrome--symbol (if (eq (char-after p) ?▾) 'expand 'collapse) 18)))))
     ((get-text-property a 'bezel-panel-field) (bezel-panel--field-style a b width))
     ((and details (> a details) (>= width 250)) (bezel-panel--detail a b))
     ((bezel-panel--has a 'roost-label) (bezel-panel--heading a b width))
     ((and (eq section 'brief) (bezel-panel--brief-row a b width)))
     ((and (bezel-panel--has a 'roost-prose) (>= width 250)
           (equal (get-text-property a 'line-prefix) "  "))
      (save-excursion
        (goto-char a)
        (bezel-panel--prose a b width (if (get-text-property a 'bezel-panel-question)
                                           'question section))))
     ((and (>= width 180) (equal (get-text-property a 'line-prefix) "  "))
      (bezel-panel--inset a b))
     ;; Other field buttons, such as agent worktrees, use the ordinary layout.
     ((and file-row (not (eq (get-text-property a 'keymap) bezel-panel--file-map)))
      (bezel-panel--file a b file width))
     ((and (bezel-panel--has a 'roost-dim)
           (looking-at "[0-9]+ files? ")
           (bezel-panel--has (match-end 0) 'roost-diff-added))
      (let ((gap (1- (match-end 0))))
        (bezel-panel--type a gap 'fg 130 'medium)
        (when (>= width 220)
          (bezel-panel--inset a b)
          (bezel-panel--counts a b gap width 7)))))
    (when (and buttons (not (get-text-property a 'bezel-panel-suggestion)))
      (unless (or (and (get-text-property a 'roost-key-command)
                       (bezel-panel--has a 'help-key-binding)
                       (bezel-panel--toolbar a b width))
                  (bezel-panel--file-hint a b width))
        (bezel-panel--keys a b width)))))

(defun bezel-panel--style (&rest _)
  "Typeset the completed view after Roost resolves its actions and text buttons."
  (when (and (eq major-mode 'roost-task-info-mode) (display-graphic-p)
             (image-type-available-p 'svg))
    (when-let* ((width (bezel-panel--width)))
      (save-excursion
        (save-match-data
          (with-silent-modifications
            (bezel-panel--identity width)
            (goto-char (point-min))
            (let ((details (text-property-any (point-min) (point-max) 'roost-toggle 'details))
                  section latest)
              (while (< (point) (point-max))
                (cond ((eq (get-text-property (point) 'roost-toggle) 'prompts)
                       (setq section 'prompts))
                      ((bezel-panel--has (point) 'roost-label)
                       (setq section (cond ((looking-at-p "Agent's latest reply") 'reply)
                                           ((looking-at-p "Where it stands  ") 'brief)
                                           ((looking-at-p "Your latest prompt$")
                                            (setq latest (point)) 'prompts))))
                      ((or (eq (point) details) (get-text-property (point) 'roost-key-command))
                       (setq section nil)))
                (if (eolp) (bezel-panel--divider width section)
                  (bezel-panel--line (point) (line-end-position) width details section))
                (forward-line 1))
              (when (and latest (>= width 255))
                (goto-char latest)
                (let ((end (line-end-position)))
                  (unless (bezel-panel--prompt-pair latest end)
                    (put-text-property latest end 'display "Latest prompt")
                    (bezel-panel--inset latest end)
                    (bezel-panel--type latest end 'muted 120 'medium)))))))))))
(provide 'bezel-panel)
;;; bezel-panel.el ends here
