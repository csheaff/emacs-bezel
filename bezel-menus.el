;;; bezel-menus.el --- Compact command menus and key hints  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

;; Keep the packages' own menu buffers, semantic key colors, page boundaries
;; and text buttons.  All additional layout is local to the rendered buffer.
(require 'cl-lib)
(require 'face-remap)
(require 'bezel-chrome)

(defvar transient--buffer)
(defvar transient-align-variable-pitch)
(defvar transient-force-fixed-pitch)
(defvar which-key--buffer)
(defvar-local bezel-menus--cursor nil)
(defvar-local bezel-menus--cookies nil)
(defvar-local bezel-menus--overlays nil)

(defconst bezel-menus--keys
  '((transient-key . accent) (transient-key-exit . accent)
    (transient-key-stay . good) (transient-key-return . num)
    (transient-key-recurse . fn) (transient-key-stack . key)
    (transient-key-noop . muted) (transient-unreachable-key . muted)
    (which-key-key-face . accent) (which-key-special-key-face . key))
  "Keep the distinction between exiting, continuing and opening a submenu.")

(defun bezel-menus--faces (dark)
  "Return theme face specifications for menus in the DARK or light palette."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (name role &rest attrs)
           (push (list name (list (list t (append (list :foreground (color role)) attrs))))
                 specs)))
      (dolist (key bezel-menus--keys)
        (style (car key) (cdr key) :inherit nil :weight 'medium
               :box nil :underline nil :inverse-video nil))
      (dolist (name '(transient-heading which-key-group-description-face
                      embark-verbose-indicator-title embark-collect-group-title))
        (style name 'fg :weight 'semi-bold :box nil :underline nil :overline nil))
      (dolist (name '(transient-inactive-argument transient-inactive-value
                      transient-inapt-suffix transient-inapt-argument transient-unreachable
                      which-key-docstring-face which-key-note-face
                      embark-verbose-indicator-documentation embark-verbose-indicator-shadowed
                      embark-collect-annotation))
        (style name 'muted :slant 'normal :weight 'normal))
      (dolist (name '(transient-argument transient-value embark-keybinding-repeat))
        (style name 'good :weight 'medium))
      (dolist (name '(transient-delimiter which-key-separator-face embark-collect-group-separator))
        (style name 'quiet))
      (dolist (name '(which-key-command-description-face which-key-local-map-description-face))
        (style name 'fg :weight 'normal))
      (dolist (name '(embark-keybinding embark-keymap))
        (style name 'accent :weight 'medium :slant 'normal :box nil))
      (dolist (name '(which-key-highlighted-command-face transient-active-infix
                      embark-target embark-selected))
        (style name 'accent :background (color 'wash)))
      (style 'tooltip 'fg :background (color 'sub) :family bezel-sans-family
             :height 125 :box nil))
    specs))

(defun bezel-menus--reset ()
  (remove-hook 'change-major-mode-hook #'bezel-menus--reset t)
  (when bezel-menus--cursor
    (when (equal cursor-in-non-selected-windows '(bar . 1))
      (if (car bezel-menus--cursor)
          (setq-local cursor-in-non-selected-windows (cdr bezel-menus--cursor))
        (kill-local-variable 'cursor-in-non-selected-windows)))
    (setq bezel-menus--cursor nil))
  (mapc #'delete-overlay bezel-menus--overlays)
  (mapc #'face-remap-remove-relative bezel-menus--cookies)
  (setq bezel-menus--overlays nil bezel-menus--cookies nil))

(defun bezel-menus--put (start end prop value)
  (let ((ov (make-overlay start end nil t nil)))
    (overlay-put ov 'evaporate t)
    (overlay-put ov prop value)
    (push ov bezel-menus--overlays)))

(defun bezel-menus--key (label role width)
  "Center LABEL inside WIDTH pixels, reserving the final pixels as a gap."
  (let* ((case-fold-search nil)
         (small (= (length label) 1))
         (w (min (- width 1) (if small 16 (+ 5 (* 6 (length label))))))
         (x (min 2 (/ (- width w) 2)))
         (baseline (cond ((string-match-p "[gjpqy]" label) 9.5)
                         ((string-match-p "[acemnorsuvwxz]" label) 10.0)
                         (t 11.0)))
         (fill (pcase role ('accent 'wash) ('good 'add) (_ 'active))))
    (bezel-chrome--image
     width 14
     (concat (format "<rect x='%d' width='%d' height='14' rx='4' fill='%s'/>"
                     x w (bezel-chrome--color fill))
             (bezel-chrome--text label (+ x (/ w 2.0)) baseline (if small 11.5 10)
                                  (bezel-chrome--color role) 600 "middle")))))

(defun bezel-menus--plain-p (a b)
  "Do not obscure another package's display objects or invisible text."
  (and (not (text-property-not-all a b 'display nil))
       (not (text-property-not-all a b 'invisible nil))
       (not (cl-some (lambda (ov) (or (overlay-get ov 'display)
                                     (overlay-get ov 'invisible)))
                     (overlays-in a b)))))

(defun bezel-menus--hints ()
  "Use the key and first separator space, preserving which-key's exact grid."
  (let ((a (point-min)) (step (frame-char-width)))
    (while (< a (point-max))
      (let* ((b (next-single-property-change a 'face nil (point-max)))
             (face (get-text-property a 'face))
             (role (cdr (assq face bezel-menus--keys))))
        (when (and role (<= (- b a) 9)
                   (eq (char-after b) ?\s)
                   (eq (get-text-property b 'face) 'which-key-separator-face)
                   (bezel-menus--plain-p a (1+ b))
                   (string-match-p "\\`[!-~]+\\'" (buffer-substring-no-properties a b)))
          (bezel-menus--put a (1+ b) 'display
                             (bezel-menus--key (buffer-substring-no-properties a b)
                                                role (* step (1+ (- b a))))))
        (setq a b)))))

(defun bezel-menus--label (start end heading &optional delta)
  "Use interface type where the label fits its existing column.
DELTA is the change in the key's width, in pixels.
Only stretch the empty space between columns. Never rewrite a button,
its boundaries or any text that Transient uses to navigate the menu."
  (let* ((limit (line-end-position))
         (gap (save-excursion (goto-char end) (skip-chars-forward " " limit)
                              (if (and (< (point) limit) (get-text-property (point) 'button-data))
                                  (1- (point)) (point))))
         (face (list :family bezel-sans-family :height (if heading 130 125)
                     :weight (if heading 'semi-bold 'normal)))
         (label (propertize (buffer-substring-no-properties start end) 'face face)))
    (when (and (or (= end limit) (> gap end))
               (bezel-menus--plain-p start gap)
               (or heading (not (text-property-not-all
                                 start end 'face (get-text-property start 'face))))
               (<= (+ (or delta 0) (string-pixel-width label))
                   (+ (if (= gap limit)
                          ;; The final cell has no neighbour to displace.
                          ;; Allow a little extra width if it fits the window.
                          (let ((edge (* (frame-char-width)
                                         (string-width (buffer-substring-no-properties
                                                        (line-beginning-position) gap)))))
                            (min 14 (max 0 (- (window-body-width (get-buffer-window) t)
                                               edge 2))))
                        -4)
                      (* (frame-char-width) (- gap start)))))
      (bezel-menus--put start end 'face face)
      (when (and (> gap end) (< gap limit))
        (let ((x (* (frame-char-width)
                    (string-width (buffer-substring-no-properties (line-beginning-position) gap)))))
          (bezel-menus--put end gap 'display `(space :align-to (,x)))))
      t)))

(defun bezel-menus--context ()
  "Style the selected task and next action above Roost's command groups."
  (save-excursion
    (goto-char (point-min))
    (when (text-property-any (point) (line-end-position) 'face 'roost-title)
      (bezel-menus--put (point) (line-end-position) 'face
                         (list :family bezel-sans-family :height 130 :weight 'medium))
      (forward-line 1)
      (when (text-property-any (point) (line-end-position) 'face 'roost-key)
        (let ((limit (line-end-position)))
          (while (< (point) limit)
            (let ((end (next-single-property-change (point) 'face nil limit)))
              (unless (get-text-property (point) 'face)
                (bezel-menus--put (point) end 'face
                                   (list :family bezel-sans-family :height 120
                                         :foreground (bezel-chrome--color 'muted))))
              (goto-char end))))))))

(defun bezel-menus--commands ()
  "Style standard Transient suffixes, leaving custom formats intact."
  (unless (or (bound-and-true-p transient-align-variable-pitch)
              (bound-and-true-p transient-force-fixed-pitch))
    (goto-char (point-min))
    ;; Transient sets a solid box here. Keep a thin focus indicator for
    ;; keyboard navigation without painting over the initial heading.
    (when (eq cursor-in-non-selected-windows 'box)
      (setq bezel-menus--cursor (cons (local-variable-p 'cursor-in-non-selected-windows)
                                      cursor-in-non-selected-windows))
      (setq-local cursor-in-non-selected-windows '(bar . 1)))
    (bezel-menus--context)
    (while (< (point) (point-max))
      (let* ((a (point))
             (button (get-text-property a 'button-data))
             (next (next-single-property-change a 'button-data nil (point-max)))
             (b (if button next (next-single-property-change a 'face nil next))))
        (cond
         ((eq (get-text-property a 'face) 'transient-heading)
          (when (<= b (line-end-position))
            (bezel-menus--label a b t)))
         ((and button (eq (char-after a) ?\s) (<= b (line-end-position)))
          (let* ((role (cdr (assq (get-text-property (1+ a) 'face) bezel-menus--keys)))
                 (end (next-single-property-change (1+ a) 'face nil b)))
            (when (and role (< (1+ a) end) (< (1+ end) b)
                       (eq (char-after end) ?\s) (bezel-menus--plain-p a (1+ end)))
              (let ((label (buffer-substring-no-properties (1+ a) end)))
                (when (string-match-p "\\`[!-~]\\{1,3\\}\\'" label)
                  (let* ((span (* (frame-char-width) (- (1+ end) a)))
                         ;; Align RET and single-letter shortcuts. Only
                         ;; borrow space from a label if it actually fits.
                         (width (if (bezel-menus--label (1+ end) b nil (- 26 span))
                                    26 span)))
                    (bezel-menus--put a (1+ end) 'display
                                       (bezel-menus--key label role width)))))))))
        (goto-char b)))))

(defun bezel-menus--decorate (buffer renderer)
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (bezel-menus--reset)
      (when (and (bezel-chrome--svg-p) (>= (frame-char-width) 7))
        (save-excursion
          (save-match-data
            (add-hook 'change-major-mode-hook #'bezel-menus--reset nil t)
            (dolist (face '(default fringe))
              (push (face-remap-add-relative face :background (bezel-chrome--color 'sub))
                    bezel-menus--cookies))
            (funcall renderer)))))))

(defun bezel-menus--transient (&rest _)
  (bezel-menus--decorate (bound-and-true-p transient--buffer) #'bezel-menus--commands))

(defun bezel-menus--which-key (&rest _)
  (bezel-menus--decorate (bound-and-true-p which-key--buffer) #'bezel-menus--hints))

(defun bezel-menus--refresh (theme)
  (when (eq theme 'bezel-compact)
    (bezel-menus--transient)
    (bezel-menus--which-key)))

(defun bezel-menus--install (on)
  "Toggle menu decoration after layout and before window fitting."
  (if on
      (progn
        (advice-add 'transient--insert-menu :after #'bezel-menus--transient)
        (advice-add 'which-key--show-popup :before #'bezel-menus--which-key)
        (add-hook 'enable-theme-functions #'bezel-menus--refresh 90))
    (advice-remove 'transient--insert-menu #'bezel-menus--transient)
    (advice-remove 'which-key--show-popup #'bezel-menus--which-key)
    (remove-hook 'enable-theme-functions #'bezel-menus--refresh)
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (when (or bezel-menus--cookies bezel-menus--overlays)
          (bezel-menus--reset))))))

(provide 'bezel-menus)
;;; bezel-menus.el ends here
