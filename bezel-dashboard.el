;;; bezel-dashboard.el --- Dense Roost task list -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-panel)
(require 'bezel-sidebar)
(require 'bezel-actions)
(require 'bezel-titles)
(defvar roost--tasks)
(declare-function roost--agent-name "roost" (agent))
(declare-function roost--tint "roost" (face &optional amount))
(declare-function roost--attention-status "roost" (task))
(declare-function roost--status-word-face "roost" (status))
(declare-function roost--waiting-p "roost" (task))
(defvar-local bezel-dashboard--totals nil)
(defvar-local bezel-dashboard--saved-header nil
  "Original and rendered header as a pair while this view owns the header.")
(declare-function roost--current-task-p "roost" (task))
(declare-function bezel-roost--type "bezel-roost" (text start end height &optional weight))

(defun bezel-dashboard--clear ()
  (remove-hook 'post-command-hook #'bezel-dashboard--follow t)
  (bezel-dashboard--unselect)
  (mapc #'delete-overlay bezel-dashboard--totals)
  ;; Keep any replacement installed by the user since the previous draw.
  (when (and bezel-dashboard--saved-header
             (eq header-line-format (cdr bezel-dashboard--saved-header)))
    (setq header-line-format (car bezel-dashboard--saved-header)))
  (setq bezel-dashboard--totals nil
        bezel-dashboard--saved-header nil))

(defun bezel-dashboard--group-info ()
  "Count actual rows beneath this heading. Offers do not count as tasks."
  (let ((count 0) (waiting 0) active)
    (save-excursion
      (forward-line)
      (while (and (< (point) (point-max))
                  (or (get-text-property (point) 'roost-task)
                      (get-text-property (point) 'roost-offer)))
        (when-let* ((key (get-text-property (point) 'roost-task)))
          (cl-incf count)
          (when (get-text-property (point) 'bezel-dashboard-waiting) (cl-incf waiting))
          (when-let* ((task (gethash key roost--tasks))
                      ((roost--current-task-p task)))
            (setq active t)))
        (forward-line)))
    (list count waiting active)))

(defun bezel-dashboard--total (b width occupied count waiting)
  "Line up counts on the right, with a faint rule after the project path."
  (let* ((tasks (format "%d task%s" count (if (= count 1) "" "s")))
         (wait (format "%d waiting" waiting))
         (h (if bezel-compact-roomier-tasks 15 13))
         (w (+ 14 (bezel-sidebar--measure wait 110 'medium)))
         (right (- width 10))
         (badge (- right w))
         (left (- badge 12 (bezel-sidebar--measure tasks 115)))
         (begin (+ occupied 16))
         (rule (- left begin 14))
         (muted (bezel-chrome--color 'muted)))
    (when (and (> count 0) (> rule 10))
      (let* ((ov (make-overlay (1- b) b))
             (info (concat tasks "   ·   " wait))
             (image
              (bezel-chrome--image
               (- right begin) 15
               (concat
                (format "<path d='M0 7.5h%d' stroke='%s' stroke-width='.6'/>"
                        rule (bezel-chrome--color 'line))
                (bezel-chrome--text tasks (- badge begin 12) 11.5
                                     11.5 muted 400 "end")
                (format "<rect x='%d' y='%d' width='%d' height='%d' rx='4' fill='%s'/>"
                        (- badge begin) (/ (- 15 h) 2) w h (bezel-chrome--color (if (> waiting 0) 'wash 'sub)))
                (bezel-chrome--text wait (+ (- badge begin) (/ w 2.0)) 10
                                     10.5 (if (> waiting 0) (bezel-chrome--color 'accent) muted)
                                     500 "middle")))))
        (overlay-put ov 'evaporate t)
        (overlay-put ov 'after-string
                     (concat (propertize " " 'display `(space :align-to (,begin)))
                             (propertize info 'display image)))
        (push ov bezel-dashboard--totals)))))

(defun bezel-dashboard--group (a b width)
  "Lead with the project. Keep Roost's directory binding and native path."
  (let* ((end (next-single-property-change a 'face nil b))
         (label (buffer-substring-no-properties a end))
         (path-end (if (and (< end b) (bezel-panel--has end 'roost-dim))
                       (next-single-property-change end 'face nil b) end)))
    (add-face-text-property a (min (point-max) (1+ b)) '(:underline nil))
    (bezel-panel--type a end 'fg 135 'semi-bold)
    (bezel-panel--type end path-end 'muted 115)
    ;; Long, ambiguous and unreachable headings retain all native annotations.
    (when (and (> width 350) (= path-end b)
               (get-text-property a 'roost-directory)
               (string-match "\\`\\([^·\n]+\\) · \\([^·\n]+\\)\\'" label))
      (let* ((host (match-string 1 label)) (project (match-string 2 label))
             (info (bezel-dashboard--group-info))
             (active (nth 2 info))
             (muted (bezel-chrome--color 'muted))
             (ink (bezel-chrome--color (if active 'accent 'fg)))
             (host-x (+ 43 (bezel-sidebar--measure project 135 'semi-bold)))
             (w (+ host-x (bezel-sidebar--measure host 115) 6))
             (used (+ w (bezel-panel--measure end b 115))))
        (when (< used (- width 12))
          (add-text-properties
           a end
           (list 'bezel-dashboard-project project
                 'display
                 (bezel-chrome--image
                  w 19
                  (concat (bezel-chrome--icon 'folder 3 2.5 (if active ink muted))
                          (bezel-chrome--text project 28 15 13.5 ink 600)
                          (format "<circle cx='%d' cy='10.5' r='1' fill='%s'/>" (- host-x 7) muted)
                          (bezel-chrome--text host host-x 15 11.5 muted)))))
          (when (> width 600)
            (bezel-dashboard--total b width used (car info) (cadr info))))))))

(defconst bezel-dashboard--order '("prompt" "permission" "failed" "ready" "running" "stopped" "seen"))

(defun bezel-dashboard--counts (text)
  "Read the displayed counts, declining unfamiliar summaries as a whole."
  (let ((case-fold-search nil) counts)
    (catch 'unsupported
      (dolist (item (split-string (string-trim text) " · "))
        (unless (string-match "\\`\\([1-9][0-9]*\\) \\(.+\\)\\'" item)
          (throw 'unsupported nil))
        (let ((word (match-string 2 item)))
          (unless (and (member word bezel-dashboard--order) (not (assoc word counts)))
            (throw 'unsupported nil))
          (push (cons word (string-to-number (match-string 1 item))) counts)))
      counts)))

(defun bezel-dashboard--summary-item (word n h)
  "Return the measured width and SVG for a single status count."
  (let* ((plural (and (> n 1) (member word '("prompt" "permission"))))
         (label (format "%d %s%s" n word (if plural "s" "")))
         (mid (/ h 2.0))
         (icon (if (equal word "seen")
                   "<path d='M1 6Q6 -1 11 6Q6 13 1 6Z'/><circle cx='6' cy='6' r='1.4'/>"
                 (bezel-sidebar--symbol word))))
    (if icon
        (let ((color (bezel-chrome--color
                      (pcase word ("running" 'fn) ("ready" 'good) (_ 'muted)))))
          (cons (+ 15 (bezel-sidebar--measure label 115 'medium))
                (concat (bezel-sidebar--glyph icon mid color)
                        (bezel-chrome--text label 15 (+ mid 3.5) 11.5 color 500))))
      (let* ((face (roost--status-word-face word))
             (bg (roost--tint face))
             (size (if (< h 15) 10.5 11))
             (offset (if (equal word "failed") 4 3))
             (w (+ 14 (bezel-sidebar--measure label 110 'medium))))
        (cons w (concat
                 (when bg
                   (format "<rect width='%d' height='%d' rx='4' fill='%s'/>" w h bg))
                 (bezel-chrome--text label (/ w 2.0) (+ mid offset (- size 11))
                                      size (face-foreground face nil t) 500 "middle")))))))

(defun bezel-dashboard--summary (a b width)
  "Place related counts together without adding a line or changing the text."
  (when-let* ((counts (bezel-dashboard--counts (buffer-substring-no-properties a b))))
    (let* ((total (apply #'+ (mapcar #'cdr counts)))
           (title (format "%d task%s" total (if (= total 1) "" "s")))
           (h (if bezel-compact-roomier-tasks 15 13))
           (x (bezel-sidebar--measure title 135 'semi-bold))
           (section nil)
           (parts (list (bezel-chrome--text title 0 (+ (/ h 2.0) 4.5) 13.5
                                             (bezel-chrome--color 'fg) 600))))
      (dolist (word bezel-dashboard--order)
        (when-let* ((n (cdr (assoc word counts)))
                    (item (bezel-dashboard--summary-item word n h)))
          (let ((group (if (member word '("running" "stopped" "seen")) 'work 'attention)))
            (if (eq section group)
                (cl-incf x (if (bezel-sidebar--symbol word) 13 6))
              (cl-incf x 13)
              (push (format "<path d='M%d 1v%d' stroke='%s'/>"
                            x (- h 2) (bezel-chrome--color 'line)) parts)
              (cl-incf x 13)
              (setq section group)))
          (push (format "<g transform='translate(%d 0)'>%s</g>" x (cdr item)) parts)
          (cl-incf x (car item))))
      (when (< (+ x 8) width)
        ;; The two spacings share a 17 px line box with a different inset.
        (let ((image (bezel-chrome--image
                      (+ x 4) 17
                      (format "<g transform='translate(0 %d)'>%s</g>"
                              (/ (- 17 h) 2) (apply #'concat (nreverse parts))))))
          (add-text-properties a b (list 'bezel-dashboard-summary counts 'display image)))
        t))))

(defun bezel-dashboard--style (&rest _)
  "Restyle dashboard chrome after the package has restored point and mark."
  (when (eq major-mode 'roost-dashboard-mode)
    (bezel-dashboard--clear)
    (when-let* (((display-graphic-p)) ((image-type-available-p 'svg))
                (width (bezel-panel--width)))
      (save-excursion
        (save-match-data
          (with-silent-modifications
            (let ((before header-line-format))
              (bezel-dashboard--header width)
              (setq bezel-dashboard--saved-header (cons before header-line-format)))
            (goto-char (point-min))
            (while (< (point) (point-max))
              (let ((a (point)) (b (line-end-position)))
                (cond
                 ((bezel-panel--has a 'roost-heading)
                  (bezel-dashboard--group a b width))
                 ((and (get-text-property a 'bezel-dashboard-summary-row) (> width 400)
                       (not (bezel-dashboard--summary a b width))
                       (looking-at-p " *[0-9]+ ") (not (get-text-property a 'roost-task))
                       (< (+ 70 (string-pixel-width (buffer-substring a b))) width))
                  (put-text-property
                   a b 'line-prefix
                   (propertize "Tasks    " 'face
                               (list :family bezel-sans-family :height 130 :weight 'semi-bold
                                     :foreground (bezel-chrome--color 'fg)))))))
              (forward-line 1)))))
      (add-hook 'post-command-hook #'bezel-dashboard--follow nil t)
      (bezel-dashboard--follow))))

(defun bezel-dashboard--end (row start cols)
  "Find the end of COLS display columns from START, including the separator.
A check mark, CJK text or a composed glyph may occupy more than one cell."
  (let ((end start) (limit (length row)))
    (while (and (> cols 0) (< end limit))
      (cl-decf cols (char-width (aref row end)))
      (cl-incf end))
    (when (and (zerop cols) (>= (- end start) 2)
               (eq (aref row (1- end)) 32) (eq (aref row (- end 2)) 32))
      end)))

(defun bezel-dashboard--align (row start end x)
  (put-text-property start end 'display `(space :align-to (,x)) row))

(defun bezel-dashboard--pr (row start end width)
  "Pair the native open PR number with its check result, if present.
Keep draft faces, review annotations and closed or merged text intact."
  (let ((marker (string-trim-right (substring-no-properties row start end))))
    (when (and (memq 'roost-pr-open (ensure-list (get-text-property start 'face row)))
               (display-graphic-p) (image-type-available-p 'svg)
               (string-match "\\`\\([#!][0-9]+\\)\\(?: \\([✓✗…]\\)\\)?\\'" marker))
      (let* ((number (match-string 1 marker))
             (result (match-string 2 marker))
             (check (pcase result ("✓" '(check good)) ("✗" '(close bad)) ("…" '(clock num))))
             (h (if bezel-compact-roomier-tasks 15 13))
             (mid (/ h 2.0))
             ;; Use the column width for two- and three-digit numbers. A
             ;; long "merged" marker elsewhere need not widen each badge.
             (w (min (- width (if check 22 7)) (max 34 (+ 10 (* 6 (length number))))))
             ;; Helvetica Neue's final 1 leaves extra ink space on the right.
             (center (+ (/ w 2.0) (if (and (equal bezel-sans-family "Helvetica Neue")
                                           (string-suffix-p "1" number)) 1 0))))
        (when (>= w (+ 6 (bezel-sidebar--measure number 115 'medium)))
          ;; Absorb Roost's padding up to its two-space separator. Otherwise
          ;; a shorter number pushes the agent one character to the right.
          (put-text-property
           start (if check (+ start (length number)) (- end 2)) 'display
           (bezel-chrome--image
            w h (concat (format "<rect width='%d' height='%d' rx='4' fill='%s'/>"
                                w h (bezel-chrome--color 'wash))
                        (bezel-chrome--text number center (+ mid 4) 11.5
                                             (bezel-chrome--color 'accent) 500 "middle")))
           row)
          (when check
            (put-text-property
             (+ start (length number)) (- end 2) 'display
             (bezel-chrome--image
              17 h (format "<g transform='translate(2 %s) scale(.875)'>%s</g>" (- mid 7)
                           (bezel-chrome--icon (car check) 0 0
                                                (bezel-chrome--color (cadr check)))))
             row)))))))

(defun bezel-dashboard--diff-count (label role h)
  "Align the units digit of signed LABEL, keeping zero less prominent."
  (bezel-chrome--image
   33 h (bezel-chrome--text label 32 (+ (/ h 2.0) 3.5) 11.5
                             (bezel-chrome--color
                              (if (equal (substring label 1) "0") 'quiet role))
                             500 "end")))

(defun bezel-dashboard--changes (row start end x)
  "Align file and line counts, preserving Roost's uncommitted marker."
  (let* ((plain (substring-no-properties row start end))
         (width (* (frame-char-width) (- end start))))
    (add-face-text-property start end (list :foreground (bezel-chrome--color 'muted)) t row)
    ;; Files take 40 px, each signed count 34, with 4 px before the message.
    (when (and (>= width 112)
               (display-graphic-p) (image-type-available-p 'svg)
               (string-match (concat "\\`\\([0-9]\\{1,2\\}\\) \\(files?\\) "
                                     "\\(\\+[0-9]\\{1,3\\}\\) \\(−[0-9]\\{1,3\\}\\)"
                                     "\\( · uncommitted\\)? *\\'") plain)
               (or (not (match-beginning 5))
                   (>= width (+ 116 (save-match-data
                                      (bezel-sidebar--measure (match-string 5 plain) 115))))))
      (let* ((count (match-string 1 plain))
             (unit (match-string 2 plain))
             (add (match-string 3 plain)) (del (match-string 4 plain))
             (files (+ start (match-end 2)))
             (plus (+ start (match-end 3)))
             (suffix (and (match-beginning 5) (+ start (match-beginning 5))))
             (h (if bezel-compact-roomier-tasks 15 13))
             (baseline (+ (/ h 2.0) 3.5)))
        (put-text-property
         start files 'display
         (bezel-chrome--image
          39 h (concat (bezel-chrome--text count 13 baseline 11.5 (bezel-chrome--color 'fg) 500 "end")
                       (bezel-chrome--text unit 17 baseline 11.5 (bezel-chrome--color 'muted))))
         row)
        (bezel-dashboard--align row files (1+ files) (+ x 40))
        (put-text-property (1+ files) plus 'display (bezel-dashboard--diff-count add 'good h) row)
        (bezel-dashboard--align row plus (1+ plus) (+ x 74))
        (put-text-property (1+ plus) (or suffix (- end 2)) 'display
                           (bezel-dashboard--diff-count del 'bad h) row)
        (when suffix (bezel-roost--type row suffix (- end 2) 115))))))

(defconst bezel-dashboard--agents
  '(("codex" fn "M3 3 0.75 6 3 9 M7 1.5 5 10.5 M9 3 11.25 6 9 9")
    ("claude" num "M6 1.5v9 M1.5 6h9 M2.75 2.75l6.5 6.5 M2.75 9.25l6.5-6.5")
    ("pi" str "M1.5 4q.5-1 1.5-1h7.5 M4.5 3q0 5-1.5 6.5 M8 3v5q0 2 2 1")
    ("opencode" muted "M1.75 1.75h8.5v8.5h-8.5z M5 5h2v2H5z"))
  "Small identifying marks for supported agents.")

(defun bezel-dashboard--agent (row start end width)
  "Use Roost's display name and preserve the agent ID in the row text."
  (let* ((id (string-trim-right (substring-no-properties row start end)))
         (spec (assoc id bezel-dashboard--agents))
         (h (if bezel-compact-roomier-tasks 15 13))
         ;; A small baseline adjustment aligns the 12 pt agent cell
         ;; with the signed counts in Roost's fixed-width cells.
         (mid (+ (/ h 2.0) 0.5)))
    (bezel-roost--type row start (- end 2) 120)
    (when (and spec (display-graphic-p) (image-type-available-p 'svg))
      (let* ((name (roost--agent-name id))
             (size (bezel-sidebar--measure name 115 'medium))
             (inset (if (<= (+ 22 size) width) 16 0)))
        (when (<= (+ size 6) width)
          (add-text-properties
           start (- end 2)
           (list 'bezel-dashboard-agent name
                 'display
                 (bezel-chrome--image
                  (+ size inset 2) h
                  (concat (when (> inset 0)
                            (bezel-sidebar--glyph
                             (format "<path d='%s' opacity='.82'/>" (nth 2 spec))
                             mid (bezel-chrome--color (nth 1 spec))))
                          (bezel-chrome--text name inset (+ mid 4) 11.5
                                               (bezel-chrome--color 'muted) 500))))
           row))))))

(defun bezel-dashboard--message (row start width state waiting urgent)
  "Style Roost's own one-line summary without changing its contents."
  (let* ((end (length row))
         (column (string-width (substring-no-properties row 0 start)))
         (room (* (frame-char-width) (- width column 1)))
         (message (substring-no-properties row start))
         (weight (if urgent 'medium 'normal))
         (ink (bezel-chrome--color (if waiting 'fg 'muted)))
         (fits (<= (bezel-sidebar--measure message 125 weight) room)))
    (bezel-roost--type row start end (if fits 125 120) (if fits weight 'normal))
    (add-face-text-property start end (list :foreground ink) nil row)
    ;; Use the existing gap for a cue. All text still begins at the same x.
    (when (and urgent (display-graphic-p) (image-type-available-p 'svg)
               (>= start 2) (eq (aref row (1- start)) 32) (eq (aref row (- start 2)) 32))
      (let* ((h (if bezel-compact-roomier-tasks 15 13))
             (role (if (member state '("prompt" "permission")) 'num 'bad)))
        (bezel-dashboard--align row (- start 2) (1- start) (- (* column (frame-char-width)) 10))
        (put-text-property
         (1- start) start 'display
         (bezel-chrome--image
          10 h (format "<rect x='1' y='.5' rx='1' width='2' height='%d' fill='%s'/>"
                       (- h 2) (bezel-chrome--color role))) row)))))

(defun bezel-dashboard--metadata (row start layout)
  "Lay out optional fields without changing their text or keymaps."
  (let* ((pr (or (plist-get layout :pr) 0)) (changes (or (plist-get layout :changes) 0))
         (step (frame-char-width))
         (x (* step (string-width (substring-no-properties row 0 start)))))
    (dolist (field (list '(age . 6)
                         (when (> pr 0) (cons 'pr pr))
                         (when (plist-get layout :agent) '(agent . 8))
                         (when (> changes 0) (cons 'changes changes))))
      (when (and start field)
        (let* ((cols (+ 2 (cdr field))) (end (bezel-dashboard--end row start cols)))
          (when end
            (pcase (car field)
              ('changes (bezel-dashboard--changes row start end x))
              ('pr (bezel-dashboard--pr row start end (* cols step)))
              ('agent (bezel-dashboard--agent row start end (* cols step)))
              (_ (bezel-roost--type row start (- end 2) 120)))
            (cl-incf x (* cols step))
            (bezel-dashboard--align row (- end 2) end x))
          (setq start end))))
    start))

(defun bezel-dashboard--age (row start)
  "Read Roost's six-character time field.  Never recalculate it on redraw."
  (when-let* ((end (bezel-dashboard--end row start 8))
              (age (string-trim-right (substring-no-properties row start (- end 2)))))
    (let ((case-fold-search nil))
      (when (string-match-p "\\`[0-9]+\\(?:[smd]\\|h[0-9][0-9]m\\)\\'" age)
        age))))

(defun bezel-dashboard--age-image (age)
  "Typeset AGE with tabular figures and quieter units in the existing column."
  (let* ((h (if bezel-compact-roomier-tasks 15 13))
         (base (+ (/ h 2.0) 4))
         (x 0) parts)
    (save-match-data
      (dolist (ch (string-to-list age))
        (let* ((digit (<= ?0 ch ?9))
               (step (cond (digit 6.5) ((eq ch ?m) 10) (t 7))))
          (push (bezel-chrome--text
                 (char-to-string ch) (+ x (/ step 2.0)) base (if digit 11.5 10.5)
                 (bezel-chrome--color (if digit 'muted 'quiet))
                 (if digit 500 400) "middle")
                parts)
          (cl-incf x step)
          (when (eq ch ?h) (cl-incf x 2)))))
    (bezel-chrome--image (ceiling x) h (apply #'concat (nreverse parts)))))

(defun bezel-dashboard--mark (word)
  "Return the 12-pixel line symbol for WORD. Keep the sidebar's state shapes."
  (or (bezel-sidebar--symbol word)
      (pcase word
        ("prompt" (concat "<path d='M3.3 1.7h5.4q1.7 0 1.7 1.7v3.2q0 1.7-1.7 1.7H6"
                          "l-2.7 2.1V8.3q-1.7 0-1.7-1.7V3.4q0-1.7 1.7-1.7Z M4.5 5h3'/>"))
        ("permission" (concat "<rect x='2' y='5' width='8' height='5.2' rx='1.4'/>"
                              "<path d='M3.6 5v-.9a2.4 2.4 0 0 1 4.8 0V5 M6 7.1v1'/>"))
        ((or "failed" "crashed" "ci failed" "error")
         "<circle cx='6' cy='6' r='4.5'/><path d='M4.5 4.5l3 3 M7.5 4.5l-3 3'/>"))))

(defun bezel-dashboard--indicator (word tint)
  "Place every state symbol on the same vertical axis, just before the age."
  (let* ((h (if bezel-compact-roomier-tasks 15 13))
         (mid (/ h 2.0))
         (bg (and tint (roost--tint tint)))
         (fg (if tint (face-foreground tint nil t)
               (bezel-chrome--color
                (pcase word ("running" 'fn) ("ready" 'good) (_ 'muted)))))
         (label (unless (equal word "running")
                  (if (equal word "ci failed") "CI failed" (capitalize word))))
         (size (if (and bg (not bezel-compact-roomier-tasks)) 10.5 11))
         ;; The frame rounds half-point text down when measuring. Keep
         ;; equal ink insets around the entire label and symbol at both sizes.
         (w (if label (+ (if (< size 11) 26 23)
                         (bezel-sidebar--measure label (round (* size 10)) 'medium))
              17)))
    (cons w
          (bezel-chrome--image
           w h
           (concat
            (when bg
              (format "<rect width='%d' height='%d' rx='4' fill='%s'/>" w h bg))
            (when label
              (bezel-chrome--text label (- w 19) (+ mid (if (string-match-p "[gjpqy]" label) 3 4))
                                   size fg 500 "end"))
            (format "<g transform='translate(%d 0)'>%s</g>" (- w 17)
                    (bezel-sidebar--glyph (bezel-dashboard--mark word) mid fg)))))))

(defun bezel-dashboard--activity (row label end state)
  "Return a recognized Activity indicator, keeping unfamiliar states native."
  (when (and bezel-sidebar-show-activity (display-graphic-p)
             (image-type-available-p 'svg) (bezel-dashboard--end row end 8))
    (let ((word (string-trim-right (substring-no-properties row label end))))
      (cond
       ((or (and (equal word "running") (bezel-dashboard--age row end))
            (member word '("ready" "stopped")))
        (bezel-dashboard--indicator word nil))
       ((and (member word '("permission" "prompt" "failed" "crashed" "ci failed" "error"))
             (eq (car-safe (get-text-property label 'display row)) 'image))
        (bezel-dashboard--indicator word (roost--status-word-face state)))))))

(defun bezel-dashboard--place-activity (row name-end label end age-x icon)
  "Right-align ICON beside the existing age. Preserve all text and row maps."
  (let* ((word (string-trim-right (substring-no-properties row label end)))
         (age (bezel-dashboard--age row end))
         (at (- age-x (car icon) 4)))
    ;; A static status dot is redundant here. Keep animated lights in
    ;; Roost's own margin, and keep the original width of the title prefix.
    (when (and (eq (aref row 2) ?●)
               (eq (car-safe (get-text-property 2 'display row)) 'image))
      (put-text-property 0 4 'display '(space :width (28)) row))
    (bezel-dashboard--align row name-end label at)
    (add-text-properties label (1- end)
                         (list 'display (cdr icon) 'bezel-dashboard-status word) row)
    (when age
      (add-text-properties end (+ end (length age))
                           (list 'display (bezel-dashboard--age-image age)
                                 'bezel-dashboard-age age) row))
    at))

(defun bezel-dashboard--row (original task layout width)
  "Emphasize requests and failures, keeping Roost's original one-line row."
  (let* ((row (funcall original task layout width))
         (n (length row))
         (cell (text-property-not-all 0 n 'bezel-roost-cell nil row))
         (end (and cell (next-single-property-change cell 'bezel-roost-cell row))))
    (when (and cell end (> cell 4) (< end n) (= (aref row cell) 32) (= (aref row (1- end)) 32))
      (let* ((state (roost--attention-status task))
             (waiting (roost--waiting-p task))
             (urgent (and waiting (member state '("prompt" "permission" "failed" "crashed" "error" "ci failed"))))
             (label (+ cell 2))
             (image (eq (car-safe (get-text-property label 'display row)) 'image))
             (name-end (length (string-trim-right (substring row 0 cell))))
             (step (frame-char-width))
             (x (* step (string-width (substring-no-properties row 0 label))))
             (age-x (* step (string-width (substring-no-properties row 0 end))))
             (summary (bezel-dashboard--metadata row end layout))
             (activity (bezel-dashboard--activity row label end state)))
        (when waiting (put-text-property 0 1 'bezel-dashboard-waiting t row))
        (put-text-property 0 1 'display '(space :width (7)) row)
        (let ((at (if activity
                      (bezel-dashboard--place-activity row name-end label end age-x activity)
                    (let ((left (if image (- x 6) x)))
                      (bezel-dashboard--align row name-end label left)
                      left))))
          (when (> name-end 4)
            (bezel-dashboard--title row task layout name-end at state waiting urgent)))
        (when (and waiting (equal state "ready"))
          (add-face-text-property label (1- end) (list :foreground (bezel-chrome--color 'good)
                                                       :weight 'medium) nil row))
        (bezel-dashboard--align row (1- end) end age-x)
        (when (and summary (< summary n))
          (bezel-dashboard--message row summary width state waiting urgent))))
    row))

(provide 'bezel-dashboard)
;;; bezel-dashboard.el ends here
