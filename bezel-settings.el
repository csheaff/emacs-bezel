;;; bezel-settings.el --- Native controls for Bezel  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'bezel-chrome)
(defvar bezel-compact-roomier-tasks)
(defvar bezel-sidebar-show-activity)
(defvar bezel-compact-mode)
(declare-function bezel-startup-enabled-p "bezel-init" ())
(require 'button)
(declare-function vertico-mouse-mode "vertico-mouse" (&optional arg))
(defvar-local bezel-settings--width nil)
(defvar-local bezel-settings--focused nil)
(defvar bezel-settings--buffers nil)
(defvar bezel-settings--pressing nil)

(defun bezel-settings--focus ()
  "Use a small selection rail beside the active button in graphical views."
  (let* ((button (button-at (point)))
         (next (and button (button-start button)))
         (active (and next (get-text-property next 'bezel-settings-icon) next)))
    (unless (eq active bezel-settings--focused)
      (with-silent-modifications
        (when bezel-settings--focused
          (let ((old bezel-settings--focused))
            (put-text-property old (1+ old) 'display
                               (bezel-chrome--symbol (get-text-property old 'bezel-settings-icon) 26))))
        (when active
          (let ((accent (bezel-chrome--color 'accent)))
            (put-text-property
             active (1+ active) 'display
             (bezel-chrome--image
              26 16 (concat (format "<rect x='0' y='1' width='3' height='14' rx='1.5' fill='%s'/>" accent)
                            (bezel-chrome--icon (get-text-property active 'bezel-settings-icon) 6 0 accent))))))
        (setq bezel-settings--focused active)))
    (setq-local cursor-type (unless active 'bar))))

(defun bezel-settings--mouse ()
  "Toggle Vertico's own click and wheel handling for this session."
  (interactive)
  (unless (require 'vertico-mouse nil t)
    (user-error "The Vertico mouse extension is unavailable"))
  (vertico-mouse-mode (if (bound-and-true-p vertico-mouse-mode) -1 1)))

(declare-function bezel--roost-available-p "bezel" ())

(defun bezel-settings--rows ()
  "Offer controls for the tools present in this profile."
  (let ((dark (bezel-palette-dark-p)))
    (append
     (list
      "Appearance"
      (list "Bezel styling" 'sliders "Apply throughout this session" bezel-compact-mode
            'bezel-mode)
      (list "Dark appearance" (if dark 'moon 'sun)
            (if bezel-appearance-function "Switch the current theme" "Use a dark palette for this session")
            dark (and (or bezel-appearance-function bezel-compact-mode) 'bezel-toggle-appearance))
      (list "Enable at startup" 'clock "Start with Bezel in future sessions"
            (bezel-startup-enabled-p) 'bezel-toggle-startup))
     (when (bezel--roost-available-p)
       (list
        "Roost"
        (list "Extra compact rows" 'density "Fit more tasks in the sidebar and dashboard"
              (not bezel-compact-roomier-tasks) (and bezel-compact-mode 'bezel-compact-toggle-task-spacing))
        (list "Activity indicators" 'tasks "Show time since the last update"
              bezel-sidebar-show-activity (and bezel-compact-mode 'bezel-compact-toggle-activity))))
     (when (and (bound-and-true-p vertico-mode)
                (or (featurep 'vertico-mouse) (locate-library "vertico-mouse")))
       (list
        "Navigation"
        (list "Mouse in completions" 'menu "Click a Vertico result or scroll the list"
              (bound-and-true-p vertico-mouse-mode) 'bezel-settings--mouse))))))

(defun bezel-settings--face (role size &optional weight)
  (list :family bezel-sans-family :height size :weight (or weight 'normal)
        :foreground (bezel-chrome--color role)))

(defun bezel-settings--at (x)
  (insert (propertize " " 'display (list 'space :align-to (list x)))))

(defun bezel-settings--switch (on available)
  "Draw only the track and thumb. The state is also present as text."
  (let ((fill (bezel-chrome--color (cond ((not available) 'line) (on 'accent) (t 'quiet)))))
    (bezel-chrome--image
     36 30 (format (concat "<rect x='2' y='5.5' width='32' height='19' rx='9.5' fill='%s'/>"
                           "<circle cx='%s' cy='15' r='7.5' fill='%s'/>")
                   fill (if on 24.5 11.5)
                   (if (and on available) (bezel-chrome--color 'bg) "#ffffff")))))

(defun bezel-settings--press (button)
  "Invoke the original command behind BUTTON and preserve keyboard focus."
  (let ((bezel-settings--pressing t)
        (cmd (button-get button 'bezel-command))
        (buffer (current-buffer)))
    (call-interactively cmd)
    (when (buffer-live-p buffer)
      (with-current-buffer buffer (bezel-settings--render cmd)))))

(defun bezel-settings--row (row left width graphic)
  (pcase-let* ((`(,name ,icon ,detail ,on ,cmd) row)
               (begin (point))
               (state (if on "On" "Off"))
               (wide (and graphic (>= width 590)))
               (role (if cmd 'fg 'muted)))
    (when graphic
      (bezel-settings--at left)
      (setq begin (point))
      (when (>= width 280)
        (insert (propertize " " 'bezel-settings-icon icon 'display (bezel-chrome--symbol icon 26)))))
    (insert (propertize name 'face (bezel-settings--face role 135 'medium)))
    (when wide
      (bezel-settings--at (+ left 202))
      (insert (propertize (if cmd detail "Turn on Bezel styling first")
                          'face (bezel-settings--face 'muted 125))))
    (cond
     ((and graphic (>= width 240))
      (bezel-settings--at (- (+ left width) 65))
      (insert (propertize state 'face (bezel-settings--face (if (and on cmd) 'accent 'muted) 120 'medium)))
      (bezel-settings--at (- (+ left width) 36))
      (insert (propertize " " 'display (bezel-settings--switch on cmd))))
     (t (insert "  " state)))
    ;; The profile's button face underlines spaces. Style every span,
    ;; including the variable-width gaps and the switch, before linking.
    (add-face-text-property begin (point) '(:underline nil :box nil) t)
    (if cmd
        (make-text-button begin (point) 'mouse-face 'highlight 'follow-link t
                          'help-echo (concat name " — " detail) 'bezel-command cmd
                          'action #'bezel-settings--press)
      (put-text-property begin (point) 'help-echo "Turn on Bezel styling first"))
    (insert "\n")))

(defun bezel-settings--render (&optional selected)
  "Refresh the settings panel, preserving the current control SELECTED."
  (let* ((inhibit-read-only t)
         (graphic (bezel-chrome--svg-p))
         (available (window-body-width (get-buffer-window (current-buffer)) t))
         (width (min 650 (max 1 (- available 36))))
         (left (max 0 (/ (- available width) 2)))
         (old (or selected (get-text-property (point) 'bezel-command)))
         (target nil))
    (setq bezel-settings--width available bezel-settings--focused nil)
    (erase-buffer)
    (when graphic (insert "\n") (bezel-settings--at left))
    (insert (propertize "Bezel" 'face (bezel-settings--face 'fg 225 'bold)) "\n")
    (dolist (row (bezel-settings--rows))
      (cond
       ((stringp row)
        (insert "\n")
        (when graphic (bezel-settings--at left))
        (insert (propertize row 'face (bezel-settings--face 'accent 135 'semi-bold)))
        (when (and graphic (> width 200))
          (bezel-settings--at (+ left 102))
          (insert (propertize " " 'display
                              (bezel-chrome--image
                               (- width 102) 15
                               (format "<rect y='7' width='100%%' height='1' fill='%s'/>"
                                       (bezel-chrome--color 'line))))))
        (insert "\n"))
       (t
        (bezel-settings--row row left width graphic))))
    (insert "\n")
    (when graphic (bezel-settings--at left))
    (dolist (pair '(("Tab" "Move") ("Return" "Change") ("g" "Refresh") ("q" "Close")))
      (insert (propertize (car pair) 'face (bezel-settings--face 'fg 120 'medium))
              (propertize (concat "  " (cadr pair) "      ") 'face (bezel-settings--face 'muted 120))))
    (insert "\n")
    (when old (setq target (text-property-any (point-min) (point-max) 'bezel-command old)))
    (goto-char (or target (point-min)))
    (unless target (forward-button 1))
    (bezel-settings--focus)
    (set-buffer-modified-p nil)))

(defun bezel-settings--resize (window)
  (when (and (eq (window-buffer window) (current-buffer))
             (= (window-body-width window t) (window-body-width (get-buffer-window) t))
             (not (equal bezel-settings--width (window-body-width window t))))
    (bezel-settings--render)))

(defun bezel-settings--refresh ()
  (interactive)
  (bezel-settings--render))

(defun bezel-settings--sync (&optional theme)
  "Refresh existing panels after an external command or change of THEME.
Button actions already redraw with the mouse or keyboard target selected."
  (unless (or bezel-settings--pressing (eq theme 'user)
              (and theme bezel-compact-mode (not (eq theme 'bezel-compact))))
    (save-match-data
      (dolist (buffer bezel-settings--buffers)
        (when (buffer-live-p buffer)
          (with-current-buffer buffer
            (when (eq major-mode 'bezel-settings-mode)
              (bezel-settings--render))))))))

(defun bezel-settings--detach ()
  "Stop observing changes when the last settings buffer goes away."
  (setq bezel-settings--buffers (delq (current-buffer) bezel-settings--buffers))
  (unless bezel-settings--buffers
    (remove-hook 'bezel--settings-changed-hook #'bezel-settings--sync)
    (remove-hook 'enable-theme-functions #'bezel-settings--sync)
    (remove-hook 'vertico-mouse-mode-hook #'bezel-settings--sync)))

(defvar-keymap bezel-settings-mode-map
  :parent special-mode-map
  "g" #'bezel-settings--refresh
  "TAB" #'forward-button "<backtab>" #'backward-button
  "n" #'forward-button "p" #'backward-button
  "<down>" #'forward-button "<up>" #'backward-button)

(define-derived-mode bezel-settings-mode special-mode "Appearance"
  "Change the interface with native Emacs buttons."
  (setq-local truncate-lines nil
              cursor-type 'bar
              button-wrap t)
  (cl-pushnew (current-buffer) bezel-settings--buffers)
  (add-hook 'bezel--settings-changed-hook #'bezel-settings--sync)
  (add-hook 'enable-theme-functions #'bezel-settings--sync 95)
  (add-hook 'vertico-mouse-mode-hook #'bezel-settings--sync)
  (add-hook 'kill-buffer-hook #'bezel-settings--detach nil t)
  (add-hook 'change-major-mode-hook #'bezel-settings--detach nil t)
  (add-hook 'post-command-hook #'bezel-settings--focus 95 t)
  (add-hook 'window-size-change-functions #'bezel-settings--resize nil t))

(defun bezel-settings-open ()
  "Open or refresh the settings panel without changing any preference."
  (let ((name "*Bezel*"))
    ;; Avoid erasing a user's buffer that happens to share the name.
    (when-let* ((existing (get-buffer name))
                ((not (eq (buffer-local-value 'major-mode existing) 'bezel-settings-mode))))
      (setq name (generate-new-buffer-name name)))
    (pop-to-buffer-same-window name))
  (unless (eq major-mode 'bezel-settings-mode)
    (bezel-settings-mode)
    ;; Globalized mode hooks run after the mode's body.
    (when (bound-and-true-p display-line-numbers-mode) (display-line-numbers-mode -1)))
  (bezel-settings--render))

(provide 'bezel-settings)
;;; bezel-settings.el ends here
