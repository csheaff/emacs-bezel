;;; bezel-titles.el --- Dashboard task names and selection -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-sidebar)
(declare-function roost--nesting-indent "roost" (task))
(declare-function bezel-roost--type "bezel-roost" (text start end height &optional weight))

(defvar-local bezel-dashboard--selection nil)
(defvar-local bezel-dashboard--focus nil)
(defvar-local bezel-dashboard--cursor nil)

(defun bezel-dashboard--row-cursor (hide)
  "Replace the caret only while point is on a selected row's first space."
  (cond
   ((and hide cursor-type)
    (setq bezel-dashboard--cursor (cons (local-variable-p 'cursor-type) cursor-type))
    (setq-local cursor-type nil))
   ((and (not hide) bezel-dashboard--cursor)
    (unless cursor-type
      (if (car bezel-dashboard--cursor)
          (setq-local cursor-type (cdr bezel-dashboard--cursor))
        (kill-local-variable 'cursor-type)))
    (setq bezel-dashboard--cursor nil))))

(defun bezel-dashboard--unselect ()
  (when (overlayp bezel-dashboard--selection) (delete-overlay bezel-dashboard--selection))
  (mapc #'delete-overlay bezel-dashboard--focus)
  (setq bezel-dashboard--focus nil bezel-dashboard--selection nil)
  (bezel-dashboard--row-cursor nil))

(defun bezel-dashboard--highlight (start end property value)
  "Decorate START through END only in the selected window."
  (let ((ov (make-overlay start end)))
    (overlay-put ov 'window (selected-window))
    (overlay-put ov property value)
    ov))

(defun bezel-dashboard--follow ()
  "Follow the keyboard row without moving point or changing the open task."
  (if (not (and (eq major-mode 'roost-dashboard-mode)
                (eq (window-buffer) (current-buffer))
                (get-text-property (point) 'roost-task)
                (not (region-active-p))))
      (bezel-dashboard--unselect)
    (let ((a (line-beginning-position)) (b (line-end-position)))
      (unless (and bezel-dashboard--selection
                   (eq (overlay-get bezel-dashboard--selection 'window) (selected-window))
                   (eq (overlay-start bezel-dashboard--selection) a))
        (bezel-dashboard--unselect)
        (setq bezel-dashboard--selection
              (bezel-dashboard--highlight
               a (min (point-max) (1+ b)) 'face
               (list :extend t :background (if (bezel-palette-dark-p)
                                              "#30354c" "#e8ebfc"))))
        (when-let* ((title (text-property-not-all a b 'bezel-dashboard-title nil)))
          (let* ((end (next-single-property-change title 'bezel-dashboard-title nil b))
                 (accent (bezel-chrome--color 'accent))
                 ;; The Activity treatment reserves 28 px in place of a static
                 ;; dot. Otherwise the status light owns the third character.
                 (wide (equal (get-text-property a 'display) '(space :width (28))))
                 (width (if wide 28 7))
                 (height (if bezel-compact-roomier-tasks 15 13)))
            (push (bezel-dashboard--highlight title end 'face (list :foreground accent))
                  bezel-dashboard--focus)
            (push (bezel-dashboard--highlight
                   a (+ a (if wide 4 1)) 'display
                   (bezel-chrome--image
                    width height
                    (format "<rect x='%d' y='%s' width='3' height='%d' rx='1.5' fill='%s'/>"
                            (if wide 8 2) (if bezel-compact-roomier-tasks 1.5 0)
                            (- height 2) accent)))
                  bezel-dashboard--focus))))
      (bezel-dashboard--row-cursor (and bezel-dashboard--focus (= (point) a))))))

(defun bezel-dashboard--branch (width)
  "An inset elbow that ends just before the child name."
  (let* ((h (if bezel-compact-roomier-tasks 15 13))
         (mid (/ h 2.0)) (tip (- width 6)))
    (bezel-chrome--image
     width h
     (format (concat "<g stroke='%s' stroke-width='1.25' stroke-linecap='round' fill='none'>"
                     "<path d='M%d 0 V%s q0 4 4 4 H%d'/><circle cx='%d' cy='%s' r='1.5'/></g>")
             ;; A narrow layout can leave just one space of Roost indent.
             (bezel-chrome--color 'quiet) (max 1 (- width 16)) (- mid 4) (- tip 2) tip mid))))

(defun bezel-dashboard--short-id (id)
  "Use a quiet tag for the literal ID appended by Roost to a duplicate."
  (let* ((h (if bezel-compact-roomier-tasks 15 13))
         (w (+ 11 (bezel-sidebar--measure id 105 'medium))))
    (cons (+ 6 w)
          (bezel-chrome--image
           (+ 6 w) h
           (concat (format "<rect x='6' y='.5' width='%d' height='%d' rx='3.5' fill='%s'/>"
                           w (1- h) (bezel-chrome--color 'bar))
                   (bezel-chrome--text id (+ 6 (/ w 2.0)) (+ (/ h 2.0) 3.5)
                                        10.5 (bezel-chrome--color 'muted) 500 "middle"))))))

(defun bezel-dashboard--title (row task layout end at state waiting urgent)
  "Fit the actual title before AT, preserving native ID and warning suffixes."
  (let* ((name (alist-get 'name task))
         (indent (if (alist-get 'parent task)
                     (min (or (plist-get layout :indent) 0) (length (roost--nesting-indent task)))
                   0))
         (start (+ 4 indent))
         (suffix (and (< start end) (or (text-property-any start end 'face 'roost-dim row) end)))
         (raw (and suffix (substring-no-properties row start suffix)))
         (weight (cond (urgent 'semi-bold) ((and waiting (eql suffix end)) 'medium) (t 'normal)))
         (size (if (eq weight 'medium) 125 130)))
    (when (and raw (stringp name) (< start suffix)
               (or (equal raw name) (and (string-suffix-p "…" raw)
                                         (string-prefix-p (substring raw 0 -1) name))))
      (let* ((id (alist-get 'id task))
             (short (and (stringp id) (substring id 0 (min 6 (length id)))))
             (id-end (and short (+ suffix 1 (length short))))
             (tag (and id-end (<= id-end end)
                       (equal (substring-no-properties row suffix id-end) (concat " " short))
                       (bezel-dashboard--short-id short)))
             (rest (if tag id-end suffix))
             (reserved (+ (or (car tag) 0) (string-pixel-width (substring row rest end))))
             (branch (if (> indent 0) (+ 6 (* 7 indent)) 0))
             (space (- at 28 branch reserved 10)))
        (when (> space 12)
          (let ((shown (bezel-sidebar--fit name space size weight)))
            (bezel-roost--type row start suffix size weight)
            (add-face-text-property start suffix
                                    (list :foreground
                                          (cond ((member state '("stopped" "idle" "offline"))
                                                 (bezel-chrome--color 'muted))
                                                ((and (> indent 0) (not waiting))
                                                 (if (bezel-palette-dark-p)
                                                     "#c6cde0" "#434c60"))
                                                (t (bezel-chrome--color 'fg)))) nil row)
            (put-text-property start suffix 'bezel-dashboard-title name row)
            (unless (equal raw shown)
              (put-text-property start suffix 'display shown row))
            (when (> indent 0)
              (put-text-property 4 start 'display (bezel-dashboard--branch branch) row))
            (when tag
              (put-text-property suffix id-end 'display (cdr tag) row))))))))

(provide 'bezel-titles)
;;; bezel-titles.el ends here
