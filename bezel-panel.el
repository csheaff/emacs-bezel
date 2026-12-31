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

(defun bezel-panel--prefix (start end icon)
  (let ((image (bezel-chrome--image
                19 16 (bezel-chrome--icon icon 0 0 (bezel-chrome--color 'accent)))))
    (put-text-property start end 'line-prefix (propertize " " 'display image))))

(defun bezel-panel--key (text primary)
  "Optically centre the key's visible letters in a short keycap."
  (let* ((h (if bezel-compact-roomier-tasks 16 14))
         (bg (if primary (bezel-chrome--color 'wash)
               (if (bezel-palette-dark-p) "#303645" "#e4e8ef")))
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

(defun bezel-panel--context (width elapsed)
  "Keep project, host, agent and age on one quiet line when they fit."
  (save-excursion
    (goto-char (point-min))
    (when (and (bezel-panel--has (point) 'roost-dim)
               (looking-at "\\([^·\n]+\\) · \\([^·\n]+\\) · \\([^·\n]+\\)$"))
      (let* ((end (match-end 0))
             (host (match-string-no-properties 1))
             (project (match-string-no-properties 2))
             (agent (roost--agent-name (match-string-no-properties 3)))
             (where (concat project "  ·  " host "  ·  " agent))
             (age (when elapsed (concat elapsed " ago")))
             (muted (bezel-chrome--color 'muted))
             (measure (lambda (s)
                        (string-pixel-width
                         (propertize s 'face (list :family bezel-sans-family :height 120)))))
             (edge (- width 5))
             (clock (when age (- edge (funcall measure age) 17))))
        (when (and (stringp agent) (< (+ 30 (funcall measure where)) (or clock edge)))
          (add-text-properties
           (point) end
           (list 'bezel-panel-context (or age t)
                 'help-echo (concat where (when age (concat " · Last update " age)))
                 'display
                 (bezel-chrome--image
                  edge 15
                  (concat (bezel-chrome--icon 'folder 0 -0.5 muted)
                          (bezel-chrome--text where 19 11.5 12 muted)
                          (when age
                            (concat (bezel-chrome--icon 'clock clock -0.5 muted)
                                    (bezel-chrome--text age edge 11.5 11.5 muted 400 "end")))))))
          ;; Only an extending face can suppress Roost's rule past the
          ;; newline cell in the gap after the age.
          (when (and age (eq (char-after end) ?\n))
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
  "Keep the native collapse button, full name tooltip and live status light.
Only move elapsed time when the new context row can show it in full."
  (let* ((title (and (listp header-line-format) (nth 2 header-line-format)))
         (state (and title (nth 3 header-line-format))))
    (when (and (stringp title) (> (length title) 0)
               (eq (get-text-property 0 'face title) 'roost-title))
      (add-face-text-property 0 (length title)
                              (list :foreground (bezel-chrome--color 'fg)
                                    :height 130 :weight 'semi-bold) nil title)
      (when (and (>= width 255) (stringp state)
                 (string-match "\\` +\\(●\\) \\([[:alpha:] ]+?\\)\\(?: for \\([0-9smhd]+\\)\\)?\\'" state))
        (let* ((dot (match-string 1 state))
               (word (match-string-no-properties 2 state))
               (elapsed (match-string-no-properties 3 state))
               (face (get-text-property 0 'face dot))
               (label (propertize (pcase word
                                    ("ci failed" "CI failed")
                                    ("permission" "Needs permission")
                                    (_ (capitalize word)))
                                  'face (cons (list :family bezel-sans-family :height 120
                                                    :weight 'medium)
                                              (ensure-list face))))
               (name (copy-sequence title))
               (at (- width 5 (string-pixel-width dot) 4 (string-pixel-width label))))
          (add-face-text-property 0 (length name) '(:height 140 :weight semi-bold) nil name)
          (when (and (< (+ 31 (string-pixel-width name)) at)
                     (bezel-panel--context width elapsed))
            (setf (nth 2 header-line-format) name
                  (nth 3 header-line-format)
                  (concat (propertize " " 'display (list 'space :align-to (list at)))
                          (bezel-panel--header-light dot)
                          (propertize " " 'display '(space :width (4))) label))))))))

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
            (transpose-regions (point) start start (point-max)))))
      (goto-char (point-max)))
    result))

(defun bezel-panel--suggestion (a b width)
  "Draw one complete action only when Roost bound the whole native sentence."
  (when-let* (((>= width 255))
              (cmd (get-text-property a 'roost-key-command))
              ((not (text-property-not-all a b 'roost-key-command cmd)))
              (spec (pcase (cons cmd (buffer-substring-no-properties a b))
                      ('(roost-review . "Review and commit its changes in Magit: r")
                       '(diff "Review and commit in Magit" "r"))
                      ('(roost-open-task . "Answer it in its terminal: RET")
                       '(shell "Answer in terminal" "RET")))))
    (pcase-let* ((`(,icon ,label ,key) spec)
                 (w (- width 5))
                 (h (if bezel-compact-roomier-tasks 22 20))
                 (mid (/ h 2.0))
                 (split (- w (if (= 1 (length key)) 22 36)))
                 (ink (bezel-chrome--color 'accent)))
      ;; Trade part of the existing half-line gaps for a taller click target.
      (dolist (pos (list (1- a) (1+ b)))
        (when (and (eq (char-after pos) ?\n)
                   (equal (get-text-property pos 'face) '(:height 0.5)))
          (put-text-property pos (1+ pos) 'face '(:height 0.25))))
      (add-text-properties
       a b (list 'bezel-panel-suggestion w
                 'display
                 (bezel-chrome--image
                  w h
                  (concat
                   (format "<rect width='%d' height='%d' rx='5' fill='%s'/>"
                           w h (bezel-chrome--color 'wash))
                   (bezel-chrome--icon icon 3 (- mid 8) ink)
                   (bezel-chrome--text label 23 (+ mid (if (eq icon 'shell) 4.5 3)) 12 ink 500)
                   (format "<path d='M%d 4v%d' stroke='%s' stroke-opacity='.28' stroke-width='.7'/>"
                           split (- h 8) ink)
                   (bezel-chrome--text key (/ (+ w split) 2.0)
                                        (+ mid (if (equal key "r") 3 4)) 11 ink 600 "middle")))))
      t)))

(defun bezel-panel--action (label key width height primary &optional inset)
  "Draw a single target with a quiet shortcut at the trailing edge."
  (let* ((dark (bezel-palette-dark-p))
         (bg (if primary (bezel-chrome--color 'wash) (if dark "#2c323f" "#e6eaf1")))
         (fg (bezel-chrome--color (if primary 'accent 'fg)))
         (hint (bezel-chrome--color (if primary 'accent 'muted)))
         (split (- width 17))
         (middle (/ height 2.0))
         (case-fold-search nil))
    (bezel-chrome--image
     width (+ height (* 2 (or inset 0)))
     (concat (when inset (format "<g transform='translate(0 %d)'>" inset))
             (format "<rect width='%d' height='%d' rx='4.5' fill='%s'/>" width height bg)
             (bezel-chrome--text label (/ split 2.0)
                                  (+ middle (if (string-match-p "[gjpqy]" label) 3 4))
                                  11.5 fg 500 "middle")
             (format "<path d='M%d 4v%d' stroke='%s' stroke-opacity='.25' stroke-width='.7'/>"
                     split (- height 8) hint)
             (bezel-chrome--text key (- width 8.5)
                                  (+ middle (if (string-match-p "[acemnorsuvwxz]" key) 3 4))
                                  11 hint 600 "middle")
             (when inset "</g>")))))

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
  "Join an adjacent count and single disclosure, keeping Roost's button.
Keep warnings, extra metadata and unfamiliar sections in their original layout."
  (when (and (looking-at (concat "^\\([0-9]+ files?\\)\\( \\+[0-9]+ −[0-9]+\\)\n"
                                 "  \\([▸▾]\\) \\(Uncommitted\\|Committed\\|[0-9]+ files?\\)$"))
             (bezel-panel--has (point) 'roost-dim)
             (eq 'files (get-text-property (match-beginning 3) 'roost-toggle))
             (get-text-property (match-beginning 3) 'button))
    (let* ((end (match-end 0))
           (props (text-properties-at (match-beginning 3)))
           (count (match-string-no-properties 1))
           (totals (match-string 2))
           (arrow (match-string-no-properties 3))
           (group (match-string-no-properties 4))
           (heading (replace-regexp-in-string " file" " changed file" count))
           (note (if (equal arrow "▾") (concat "  ·  " group) ""))
           (label (concat arrow " " count note)))
      (when (and (or (equal arrow "▾") (equal group count))
                 (< (+ 44 (string-pixel-width (propertize heading 'face
                                          (list :family bezel-sans-family :height 130 :weight 'semi-bold)))
                       (string-pixel-width (propertize note 'face
                                          (list :family bezel-sans-family :height 120)))
                       (string-pixel-width totals)) width))
        (add-text-properties 0 (length label) props label)
        (put-text-property 0 (length label) 'bezel-panel-group t label)
        (put-text-property 0 2 'display
                           (bezel-chrome--symbol (if (equal arrow "▾") 'expand 'collapse) 19) label)
        (put-text-property 2 (+ 2 (length count)) 'display heading label)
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
          (put-text-property a (+ a 4) 'display '(space :width (19))))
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
         (help (get-text-property path 'help-echo))
         (slash (save-excursion (goto-char end) (search-backward "/" path t))))
    (bezel-panel--type path end 'fg 125)
    (when slash (bezel-panel--type path (1+ slash) 'muted 125))
    (when (and (= (- path a) 2) (or removed (>= width 245)))
      (put-text-property a path 'display '(space :width (19))))
    (when removed
      (let ((props (list 'keymap bezel-panel--file-map 'pointer 'hand 'help-echo help)))
        (bezel-panel--type (if slash (1+ slash) path) end 'fg 125 'medium)
        (add-text-properties a path props)
        (add-text-properties end b props)
        (put-text-property a b 'mouse-face 'highlight))
      ;; In narrow panels spend the icon gutter on every filename instead.
      (when (>= width 320)
        (let* ((name (buffer-substring-no-properties path end))
               (kind (cond ((string-match-p "\\(?:^\\|/\\)tests?/" name) 'test)
                           ((string-match-p "\\.el$" name) 'code)
                           (t 'file))))
          (put-text-property a path 'display
                             (bezel-chrome--image 38 15
                               (bezel-chrome--icon kind 19 -0.5 (bezel-chrome--color 'muted)))))))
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
        (when del
          (when (equal (buffer-substring-no-properties (1+ last) b) "−0")
            (add-face-text-property (1+ last) b (list :foreground (bezel-chrome--color 'quiet))))
          (when (equal (buffer-substring-no-properties first last) "+0")
            (add-face-text-property first last (list :foreground (bezel-chrome--color 'quiet))))
          (put-text-property last (1+ last) 'display `(space :align-to (,(- right del)))))))))

(defun bezel-panel--prose (a b width &optional section)
  "Prefer a sentence break when a short answer fits on two lines."
  (let ((indent (propertize
                 " " 'display
                 (if (not section) '(space :width (19))
                   (bezel-chrome--image
                    19 15 (format "<rect x='7.5' width='1.5' height='15' fill='%s' opacity='.55'/>"
                                  (bezel-chrome--color (pcase section
                                                          ('reply 'accent)
                                                          ('question 'num)
                                                          (_ 'muted))))))))
        (case-fold-search nil)
        ;; Reserve the same trailing margin as the checks and command row.
        (room (- width (if section 24 19))))
    (add-text-properties a b (list 'line-prefix indent 'wrap-prefix indent))
    (when (and section (not (text-property-not-all a b 'keymap nil))
               (not (text-property-not-all a b 'button nil))
               (= b (next-single-property-change a 'face nil b)))
      (bezel-panel--type a b 'fg 125))
    ;; Only reflow plain prose where both sentences fit independently.
    ;; Leave links, code, styled spans and the actual space untouched.
    (when (and (< (- b a) 150) (= b (next-single-property-change a 'face nil b))
               (not (text-property-not-all a b 'display nil))
               (not (text-property-not-all a b 'keymap nil))
               (not (text-property-not-all a b 'button nil))
               (re-search-forward "[.!?] [[:upper:]]" b t))
      (let* ((break (- (point) 2)) (size (if section 125 130))
             (total (bezel-panel--measure a b size)))
        (when (and (> total room)
                   (<= (max (bezel-panel--measure a break size)
                            (bezel-panel--measure (1+ break) b size)) room))
          (put-text-property break (1+ break) 'display "\n"))))))

(defun bezel-panel--status (label width role background &optional icon)
  "Align a small status to the same right edge as the file totals."
  (let* ((height (if bezel-compact-roomier-tasks 17 15))
         (fg (bezel-chrome--color role))
         (mark (pcase icon ('close 12) ('check 15) (_ 0)))
         (text (propertize label 'face (list :family bezel-sans-family
                                             :height 115 :weight 'medium)))
         (size (+ 14 mark (string-pixel-width text)))
         (baseline (+ (/ height 2.0) (if (string-match-p "[gjpqy]" label) 3 4)))
         (image (bezel-chrome--image
                 size height
                 (concat (format "<rect width='%d' height='%d' rx='4' fill='%s'/>"
                                 size height (bezel-chrome--color background))
                         (when icon (bezel-chrome--icon icon (if (eq icon 'close) 2.5 4.5)
                                                        (/ (- height 16) 2.0) fg))
                         (bezel-chrome--text label (/ (+ size mark) 2.0) baseline
                                              11.5 fg 500 "middle")))))
    (concat (propertize "  " 'display (list 'space :align-to (list (- width 5 size))))
            (propertize (concat (pcase icon ('check "✓ ") ('close "✗ ") (_ "")) label)
                        'display image 'bezel-panel-status role))))

(defun bezel-panel--pr-row (width)
  "Join Roost's number and state to the heading, preserving both buttons.
Leave branch notes, unfamiliar layouts and long identifiers in native form."
  (when (and (looking-at (concat "\n\\(Pull request\\)\n  \\([#!][0-9]\\{1,9\\}\\)"
                                 "\\(?:  \\([^\n]+\\)\\)?\n"
                                 "\\(Open\\|Draft\\|Merged\\|Closed\\)\\( · \\|$\\)"))
             (bezel-panel--has (match-beginning 1) 'roost-label)
             (get-text-property (match-beginning 2) 'button)
             (< (+ 185 (* 8 (length (match-string 2)))) width)
             (or (not (match-beginning 3)) (get-text-property (match-beginning 3) 'button)))
    (let* ((title (match-string 1)) (number (match-string 2))
           (url (match-string 3)) (state (match-string-no-properties 4))
           (tail (/= (match-end 5) (match-end 4))) (end (match-end 5))
           (active (member state '("Open" "Merged"))))
      (add-face-text-property 0 (length number)
                              (list :family bezel-sans-family :height 130 :weight 'medium
                                    :foreground (bezel-chrome--color 'accent)) nil number)
      ;; Keep the original URL selectable, with its native tooltip and action.
      (when url (put-text-property 0 (length url) 'display "↗" url))
      (forward-char)
      (delete-region (point) end)
      (insert title "  " number (if url (concat " " url) "")
              (bezel-panel--status state width (if active 'accent 'muted)
                                    (if active 'wash 'active)))
      (when tail
        (insert "\n")
        (put-text-property (point) (1+ (point)) 'display (upcase (string (char-after))))
        (bezel-panel--type (point) (line-end-position) 'muted)
        (when (looking-at "approved\\|changes requested")
          (bezel-panel--type (point) (match-end 0) (if (eq (char-after) ?a) 'good 'bad)))
        (when (re-search-forward "\\bconflicts$" (line-end-position) t)
          (bezel-panel--type (match-beginning 0) (point) 'bad))))))

(defun bezel-panel--check-line (width)
  "Give every named job the same starting position and a distinct symbol."
  ;; Put a single pending name in the same order as a failed one. Keep
  ;; Roost's full counts and “and N more” wording for lists of jobs.
  (when (looking-at "… 1 pending: \\(.+\\)$")
    (let ((name (match-string 1)))
      (save-excursion
        (forward-char 2)
        (delete-region (point) (line-end-position))
        (insert name (propertize " pending" 'line-prefix "  " 'wrap-prefix "  ")))))
  (let* ((a (point)) (b (line-end-position))
         (role (pcase (char-after) (?✗ 'bad) (?… 'num) (_ 'good)))
         (icon (pcase (char-after) (?✗ 'close) (?… 'clock) (_ 'check))))
    (put-text-property a (+ a 2) 'display
                       (bezel-chrome--image 19 15
                         (bezel-chrome--icon icon 0 -0.5 (bezel-chrome--color role))))
    (bezel-panel--type (+ a 2) b 'fg)
    (cond ((and (looking-at "[✗…] \\(.+\\) \\(failed\\|pending\\)$")
                (not (string-match-p "^[0-9]+\\(?: more\\)?$" (match-string 1))))
           (let ((label (match-beginning 2)))
             (bezel-panel--type label b role 120 'medium)
             (let ((right (- width 5 (string-pixel-width (buffer-substring label b)))))
               (when (< (+ 46 (bezel-panel--measure (+ a 2) (1- label) 120)) right)
                 (put-text-property (1- label) label 'display (list 'space :align-to (list right)))))))
          ((looking-at "… [0-9]+ pending: ")
           (bezel-panel--type (+ a 2) (match-end 0) role))
          (t (bezel-panel--type (+ a 2) b role)))))

(defun bezel-panel--checks-row (counts width)
  "Show the most urgent CI result first, retaining named checks and local runs."
  (pcase-let* ((`(,passed ,failed ,pending) counts)
               (summary (cond ((> failed 0) (format "%d failed" failed))
                              ((> pending 0) (format "%d pending" pending))
                              (t (format "%d passed" passed))))
               (badge (cond ((> failed 0) (bezel-panel--status summary width 'bad 'del 'close))
                            ((> pending 0) (bezel-panel--status summary width 'num 'active))
                            (t (bezel-panel--status summary width 'good 'add 'check)))))
    (end-of-line)
    ;; A count alone moves into the heading. A named failure or pending job
    ;; stays in the list. Never mistake the local command line for a CI row.
    (when (looking-at (concat "\n[✓✗…] " (regexp-quote summary) "$"))
      (delete-region (point) (match-end 0)))
    (insert badge)
    (forward-line 1)
    (while (equal (get-text-property (point) 'line-prefix) "  ")
      (cond
       ((looking-at "Run on \\([#!][0-9]+\\) as pushed, not on uncommitted changes$")
        (let* ((raw (match-string-no-properties 0))
               (short (format "Only code pushed to %s was checked." (match-string-no-properties 1))))
          (add-text-properties (point) (line-end-position)
                               (list 'display short 'help-echo raw))
          (bezel-panel--type (point) (line-end-position) 'muted)))
       ((looking-at "[✗…✓] ") (bezel-panel--check-line width)))
      (forward-line 1))))

(defun bezel-panel--review (original task)
  "Keep the PR and its checks together before Roost restores marks and scroll.
Use the rendered worktree PR, including all its original review information."
  (let* ((start (point))
         (result (funcall original task))
         (end (point)))
    (when (and (> end start) (= end (point-max)) (eq major-mode 'roost-task-info-mode)
               (display-graphic-p) (image-type-available-p 'svg))
      (when-let* ((width (bezel-panel--width)) ((>= width 250)))
        (save-match-data
          (let ((case-fold-search nil)
                (counts (roost--pr-checks (roost--pr-view task))))
            (goto-char start)
            (bezel-panel--pr-row width)
            (goto-char start)
            (when (and counts (re-search-backward "^Checks\n[✓✗…] " nil t)
                       (bezel-panel--has (point) 'roost-label)
                       (equal (get-text-property (line-beginning-position 2) 'line-prefix) "  ")
                       (eq (char-before) ?\n))
              (let ((checks (point)) (size (- (point-max) start)))
                (transpose-regions (1- checks) start start (point-max))
                (goto-char (+ checks size))
                (bezel-panel--checks-row counts width)))
            (goto-char (point-max))))))
    result))

(defun bezel-panel--task ()
  (when (and (boundp 'roost--buffer-task-key) (boundp 'roost--tasks))
    (gethash roost--buffer-task-key roost--tasks)))

(defun bezel-panel--heading (a b width)
  (let* ((end (next-single-property-change a 'face nil b))
         (note (save-excursion (goto-char end) (skip-chars-forward " " b) (point)))
         (icon (pcase (buffer-substring-no-properties a end)
                 ("Agent's latest reply" 'reply)
                 ("Checks" 'tasks)
                 ("Pull request" 'branch))))
    (when (and (eq icon 'reply) (>= width 250))
      (when-let* ((agent (alist-get 'agent (bezel-panel--task)))
                  ((stringp agent))
                  (name (roost--agent-name agent))
                  ((<= 1 (length name) 14)))
        (cond
         ((and (< note b) (equal (buffer-substring-no-properties note b) "its own account"))
          (let* ((source (concat "Reported by " name))
                 (size (string-pixel-width
                        (propertize source 'face (list :family bezel-sans-family :height 120)))))
            (when (> (- width size) 112)
              (put-text-property a end 'display "Latest reply")
              (put-text-property end note 'display (list 'space :align-to (list (- width 5 size))))
              (bezel-panel--type note b 'muted)
              (add-text-properties note b (list 'display source 'help-echo
                                                "The agent’s report is separate from check results.")))))
         ((= end b)
          (put-text-property a end 'display (concat "Latest reply from " name))))))
    (bezel-panel--type a end 'fg 130 'semi-bold)
    (when (and icon (>= width 220)
               (or (and (eq icon 'reply) (get-text-property a 'display))
                   (get-text-property (1- b) 'bezel-panel-status)
                   (< (+ 30 (string-pixel-width (buffer-substring a b))) width)))
      (bezel-panel--prefix a end icon)
      (when (and (< end note b) (bezel-panel--has note 'roost-dim)
                 (not (get-text-property end 'display)))
        (put-text-property end note 'display
                           `(space :align-to (,(- width 5 (bezel-panel--measure note b 120)))))))))

(defconst bezel-panel--value-x 98)
(defconst bezel-panel--edit-width 82)

(defun bezel-panel--field (label value &optional key action)
  "Build one native row before Roost assigns the command to KEY and ACTION."
  (concat (propertize "  " 'bezel-panel-field t 'display '(space :width (19)))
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
    (put-text-property a (+ a 2) 'display '(space :width (19)))
    (when (looking-at-p "  Pull request$")
      (put-text-property (+ a 2) b 'display "Pull request follow-up"))
    (bezel-panel--type (+ a 2) b 'muted))
   ((equal (get-text-property a 'line-prefix) "  ")
    (let ((indent (propertize " " 'display '(space :width (19)))))
      (add-text-properties a b (list 'line-prefix indent 'wrap-prefix indent)))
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
         (room (- width 88))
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
      (concat (bezel-chrome--icon (if open 'expand 'collapse) 1 (/ (- height 16) 2.0)
                                   (bezel-chrome--color 'muted))
              (bezel-chrome--text title 19 (+ (/ height 2.0) (if prompts 3.5 4.5))
                                   13 (bezel-chrome--color 'fg) 600)
              (when (stringp note)
                (bezel-chrome--text note (- width 5) (+ (/ height 2.0) 3.5)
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
                             19 15 (bezel-chrome--text number 9 11.5 11
                                                        (bezel-chrome--color 'muted)
                                                        500 "middle"))
               do (put-text-property pos end 'line-prefix (propertize " " 'display prefix))
               do (put-text-property pos end 'wrap-prefix (propertize " " 'display '(space :width (19)))))
      t)))

(defun bezel-panel--brief-row (a b width)
  "Align wrapped brief values and preserve Roost's emphasis on open questions."
  (when-let* (((bezel-panel--has a 'roost-dim))
              (gap (text-property-not-all a b 'display nil))
              ((eq (car-safe (get-text-property gap 'display)) 'space))
              (value (next-single-property-change gap 'display nil b))
              ((< a gap value b))
              ((bezel-panel--has value 'roost-prose)))
    (when (>= width 250)
      (put-text-property gap value 'display `(space :align-to (,bezel-panel--value-x)))
      (add-text-properties
       a b (list 'line-prefix (propertize " " 'display '(space :width (19)))
                 'wrap-prefix (propertize " " 'display `(space :width (,bezel-panel--value-x))))))
    (when (bezel-panel--has value 'roost-status-permission)
      (add-face-text-property value b '(:weight semi-bold)))
    t))

(defun bezel-panel--line (a b width details section)
  (let* ((toggle (get-text-property a 'roost-toggle))
         (buttons (text-property-not-all a b 'roost-key-command nil))
         (file (text-property-not-all a b 'button nil))
         (file-row (and file (bezel-panel--has file 'roost-field))))
    (cond
     ((get-text-property a 'bezel-panel-group)
      (let* ((gap (next-single-property-change a 'bezel-panel-group nil b))
             (end (next-single-property-change (+ a 2) 'display nil gap)))
        (bezel-panel--type (+ a 2) end 'fg 130 'semi-bold)
        (bezel-panel--type end gap 'muted)
        (bezel-panel--counts a b gap width 0)))
     ((and (= a (point-min)) (bezel-panel--has a 'roost-dim))
      (bezel-panel--type a (min (1+ b) (point-max)) 'muted))
     ((bezel-panel--suggestion a b width))
     ((and (memq toggle '(prompts details)) (>= width 255)
           (memq (char-after a) '(?▸ ?▾)) (button-at a))
      (bezel-panel--disclosure a b width toggle))
     ((and (memq toggle '(reply prompt latest-prompt)) (>= width 255))
      (bezel-panel--type a b 'accent 120 'medium)
      (put-text-property a b 'line-prefix (propertize " " 'display '(space :width (19)))))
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
     ((and (>= width 250) (equal (get-text-property a 'line-prefix) "  "))
      ;; Check results and pull request state share the file and reply inset.
      (let ((indent (propertize " " 'display '(space :width (19)))))
        (add-text-properties a b (list 'line-prefix indent 'wrap-prefix indent))))
     ;; Other field buttons, such as agent worktrees, use the ordinary layout.
     ((and file-row (not (eq (get-text-property a 'keymap) bezel-panel--file-map)))
      (bezel-panel--file a b file width))
     ((and (bezel-panel--has a 'roost-dim)
           (looking-at "[0-9]+ files? ")
           (bezel-panel--has (match-end 0) 'roost-diff-added))
      (let ((gap (1- (match-end 0))))
        (bezel-panel--type a gap 'fg 130 'semi-bold)
        (when (>= width 220)
          (bezel-panel--prefix a gap 'changes)
          (bezel-panel--counts a b gap width 19)))))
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
                (unless (eolp) (bezel-panel--line (point) (line-end-position) width details section))
                (forward-line 1))
              (when (and latest (>= width 255))
                (goto-char latest)
                (let ((end (line-end-position)))
                  (unless (bezel-panel--prompt-pair latest end)
                    (put-text-property latest end 'display "Latest prompt")
                    (put-text-property latest end 'line-prefix (propertize " " 'display '(space :width (19))))
                    (bezel-panel--type latest end 'muted 120 'medium)))))))))))
(provide 'bezel-panel)
;;; bezel-panel.el ends here
