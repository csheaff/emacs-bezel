;;; bezel-dired.el --- Compact directory listings -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-chrome)
(defvar bezel-compact-mode)
(defvar dired-permission-flags-regexp)
(defvar-local bezel-dired--active nil)

(defun bezel-dired--overlay (a b prop value)
  "Decorate one existing span. Dired keeps all text, mouse maps and marks."
  (when (< a b)
    (let ((ov (make-overlay a b nil t nil)))
      (overlay-put ov 'bezel-dired t)
      (overlay-put ov 'evaporate t)
      (overlay-put ov prop value))))

(defun bezel-dired--face (a b role &optional weight fixed)
  (bezel-dired--overlay
   a b 'face
   (append (list :family (if fixed bezel-mono-family bezel-sans-family)
                 :height 120 :weight (or weight 'normal) :slant 'normal)
           (when role (list :foreground (bezel-chrome--color role))))))

(defun bezel-dired--icon (at kind role)
  "Use the existing single space next to the filename, outside its click map."
  (when (and (= (char-after at) 32) (not (get-char-property at 'display)))
    (bezel-dired--overlay
     at (1+ at) 'display
     (bezel-chrome--image
      22 14 (concat "<g transform='translate(4 0) scale(.875)'>"
                    (bezel-chrome--icon kind 0 0 (bezel-chrome--color role)) "</g>")))))

(defun bezel-dired--kind (type name)
  "Classify a listed entry without probing its path, including over TRAMP."
  (let ((ext (downcase (or (file-name-extension name) ""))))
    (cond
     ((eq type ?d) 'folder)
     ((eq type ?l) 'link)
     ((member ext '("md" "txt" "org" "rst")) 'notes)
     ((member ext '("el" "rs" "c" "h" "cpp" "py" "js" "ts" "go" "rb" "html" "css" "json")) 'code)
     (t 'file))))

(defun bezel-dired--entry (a b start)
  (let* ((end (next-single-property-change start 'dired-filename nil b))
         (name (buffer-substring-no-properties start end))
         (type (save-excursion
                 (goto-char a)
                 (when (re-search-forward dired-permission-flags-regexp start t)
                   (char-after (match-beginning 0)))))
         (kind (bezel-dired--kind type name))
         (dot (member name '("." "..")))
         (marked (/= (char-after a) 32)))
    ;; Keep the mark column free. Fixed-width attributes preserve the
    ;; user's ls layout. Dired's own invisibility spec still controls them.
    (bezel-dired--face (1+ a) (1- start) 'muted 'normal t)
    (bezel-dired--icon (1- start) (if (eq kind 'link) 'file kind)
                        (cond (dot 'muted) ((eq kind 'folder) 'accent)
                              ((eq kind 'code) 'fn) ((eq kind 'notes) 'str)
                              ((eq kind 'link) 'key) (t 'muted)))
    (let ((slash (save-excursion (goto-char end) (search-backward "/" start t))))
      (when slash (bezel-dired--face start (1+ slash) (unless marked 'muted)))
      (bezel-dired--face (if slash (1+ slash) start) end
                          (cond (marked nil) (dot 'muted) ((eq kind 'folder) 'accent)
                                ((eq kind 'link) 'key) (t 'fg))
                          (if (and (not dot) (eq kind 'folder)) 'medium 'normal)))))

(defun bezel-dired--heading (a b)
  ;; Retain actual path components and Dired's per-component click maps.
  (when (looking-at "^  /.*\\(:\\)\\(?: (.*)\\)?$")
    (let* ((colon (match-beginning 1))
           (leaf (save-excursion (goto-char colon) (1+ (search-backward "/" a)))))
      (bezel-dired--icon (1+ a) 'folder 'accent)
      (bezel-dired--face (+ a 2) leaf 'muted)
      (bezel-dired--face leaf colon 'fg 'semi-bold)
      (bezel-dired--face colon b 'muted))))

(defun bezel-dired--region (beg end)
  "Refresh whole lines only, including after marking and subtree expansion."
  (when (and bezel-dired--active (eq major-mode 'dired-mode))
    (save-match-data
      (save-excursion
        (goto-char beg)
        (beginning-of-line)
        (let ((limit (save-excursion (goto-char end) (if (bolp) end (line-end-position)))))
          (remove-overlays (point) limit 'bezel-dired t)
          (while (< (point) limit)
            (let* ((a (point)) (b (line-end-position))
                   (start (text-property-any a b 'dired-filename t)))
              (cond ((and start (> start (1+ a))) (bezel-dired--entry a b start))
                    ((not start) (bezel-dired--heading a b))))
            (forward-line 1))))))
  nil)

(defun bezel-dired--clear ()
  (when bezel-dired--active
    (setq bezel-dired--active nil)
    (remove-hook 'jit-lock-functions #'bezel-dired--region t)
    (remove-hook 'dired-after-readin-hook #'bezel-dired--style t)
    (remove-hook 'change-major-mode-hook #'bezel-dired--clear t)
    (save-restriction
      (widen)
      (remove-overlays (point-min) (point-max) 'bezel-dired t))))

(defun bezel-dired--style ()
  "Apply the listing treatment only to ordinary graphical Dired buffers."
  (if (not (and (eq major-mode 'dired-mode) (bound-and-true-p bezel-compact-mode)
                (display-graphic-p) (image-type-available-p 'svg)))
      (bezel-dired--clear)
    (unless bezel-dired--active
      (setq bezel-dired--active t)
      (add-hook 'change-major-mode-hook #'bezel-dired--clear nil t)
      ;; Follow the profile's dired-collapse pass, including after `g'.
      (add-hook 'dired-after-readin-hook #'bezel-dired--style 99 t)
      (add-hook 'jit-lock-functions #'bezel-dired--region 95 t))
    (save-restriction
      (widen)
      (if (and (bound-and-true-p jit-lock-mode) (> (buffer-size) 90000))
          (progn
            (remove-overlays (point-min) (point-max) 'bezel-dired t)
            (font-lock-flush))
        (bezel-dired--region (point-min) (point-max))))))

(defun bezel-dired--install (on)
  "Arrange for new listings to use the compact treatment while ON."
  (if on (add-hook 'dired-mode-hook #'bezel-dired--style 95)
    (remove-hook 'dired-mode-hook #'bezel-dired--style)
    (dolist (buf (buffer-list))
      (when (buffer-local-value 'bezel-dired--active buf)
        (with-current-buffer buf (bezel-dired--clear))))))
(provide 'bezel-dired)
;;; bezel-dired.el ends here
