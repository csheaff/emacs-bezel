;;; bezel-toolbar.el --- Dock Roost's compact actions  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'bezel-chrome)
(defvar roost-task-info-mode-map)
(declare-function roost--quit-questions-here "roost" (function))

;; Only the window parameter changes.  An undocked copy of the task
;; keeps the user's mode line.  Never put task data in a format string.
(defconst bezel-toolbar--format '("" bezel-toolbar--line))
(defvar-local bezel-toolbar--line nil)
(put 'bezel-toolbar--line 'risky-local-variable t)

(defun bezel-toolbar--target (command label key)
  "Give LABEL and KEY a shared target for COMMAND in the clicked panel."
  (let* ((panel (current-buffer))
         (map (make-sparse-keymap))
         (face (list :family bezel-sans-family :weight 'medium :height 115
                     :foreground (bezel-chrome--color 'muted)))
         (hint (list :family bezel-mono-family :height 105 :weight 'normal
                     :foreground (bezel-chrome--color 'quiet))))
    (define-key map [mode-line down-mouse-1] #'ignore)
    (define-key map [mode-line mouse-1]
                (lambda (event)
                  (interactive "e")
                  (let ((window (posn-window (event-start event))))
                    (when (and (window-live-p window) (eq panel (window-buffer window)))
                      (select-window window)
                      (let ((run (lambda () (call-interactively command))))
                        (roost--quit-questions-here run)
                        (funcall run))))))
    (propertize (concat (propertize (concat " " label " ") 'face face)
                        (propertize (concat key " ") 'face hint))
                'local-map map 'pointer 'hand 'mouse-face 'highlight
                'help-echo (format "mouse-1 or %s" key) 'roost-key-command command)))

(defun bezel-toolbar--layout (actions width)
  "Fit all ACTIONS in WIDTH pixels, or return nil for Roost's inline row."
  (let ((targets
         (mapcar (lambda (action)
                   (when-let* ((command (car action))
                               ((commandp command))
                               (keys (where-is-internal command roost-task-info-mode-map t))
                               (key (key-description keys))
                               ;; A remap can resolve to a different command's key.
                               ((eq command (ignore-errors (keymap-lookup roost-task-info-mode-map key)))))
                     (bezel-toolbar--target command (cdr action) key)))
                 actions)))
    (when (and targets (not (memq nil targets)))
      (let* ((inset (propertize "   " 'face (list :family bezel-sans-family :height 135)))
             (room (- width (string-pixel-width (apply #'concat inset targets))))
             (gap (min 20 (/ (- room 9) (max 1 (1- (length targets)))))))
        (when (>= gap 2)
          (concat inset
                  (mapconcat #'identity targets
                             (propertize " " 'display `(space :width (,gap))))))))))

(defun bezel-toolbar--show (actions)
  "Dock ACTIONS only if every window showing the buffer can display them."
  (let ((windows (get-buffer-window-list (current-buffer) nil t)))
    (when (and (eq major-mode 'roost-task-info-mode) windows
               (cl-every (lambda (win)
                           (and (display-graphic-p (window-frame win))
                                (eq (window-parameter win 'window-side) 'right)
                                (eq (window-parameter win 'mode-line-format) 'none)))
                         windows))
      (when-let* ((width (apply #'min (mapcar #'window-pixel-width windows)))
                  (line (bezel-toolbar--layout actions width)))
        (setq bezel-toolbar--line line)
        (dolist (win windows)
          (set-window-parameter win 'mode-line-format bezel-toolbar--format))
        t))))

(defun bezel-toolbar--clear ()
  "Release our toolbar before Roost renders, even for a retired task."
  (when bezel-toolbar--line
    (setq bezel-toolbar--line nil)
    (dolist (win (get-buffer-window-list (current-buffer) nil t))
      (when (eq (window-parameter win 'mode-line-format) bezel-toolbar--format)
        (set-window-parameter win 'mode-line-format 'none)))))

(provide 'bezel-toolbar)
;;; bezel-toolbar.el ends here
