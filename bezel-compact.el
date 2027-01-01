;;; bezel-compact.el --- Compact Native desktop treatment  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

;; Keep native buffers, actions and format strings. Theme specifications
;; also reach faces defined after activation.
(require 'cl-lib)
(require 'bezel-palette)
(require 'bezel-roost)
(require 'bezel-reading)
(require 'bezel-chrome)
(require 'bezel-terminal)
(require 'bezel-magit)
(require 'bezel-dired)
(require 'bezel-conversation)
(require 'bezel-completion)
(require 'bezel-company)
(require 'bezel-menus)
(require 'bezel-clone)
(require 'bezel-reference)
(require 'bezel-writing)
(require 'bezel-markdown)
(require 'bezel-results)
(require 'bezel-utilities)
(require 'tab-line)

(deftheme bezel-compact "Shared desktop colours with the configured text grid.")
(defvar bezel-compact--original nil)
(defvar bezel-compact--busy nil)
(defvar bezel-compact-mode)

(defun bezel-compact--palette (dark)
  "Build theme specifications matching the Native desktop reference."
  (let ((specs nil))
    (cl-labels
        ((color (name) (nth (if dark 2 1) (assq name bezel--colors)))
         (style (face &rest attrs)
           (push (list face (list (list t attrs))) specs))
         (tint (face fg &optional bg)
           (apply #'style face (append (when fg (list :foreground (color fg)))
                                       (when bg (list :background (color bg)))))))
      (dolist (group '((bg fg default fixed-pitch)
                       (bg quiet fringe)
                       (bg quiet line-number)
                       (active accent show-paren-match-expression)
                       (del bad trailing-whitespace)
                       (nil muted font-lock-delimiter-face font-lock-bracket-face font-lock-operator-face)
                       (nil fn font-lock-property-name-face eglot-highlight-symbol-face)
                       (nil bad font-lock-warning-face escape-glyph)
                       (nil key font-lock-regexp-grouping-construct font-lock-regexp-grouping-backslash)
                       (nil muted eglot-inlay-hint)
                       (add good smerge-lower smerge-refined-added)
                       (del bad smerge-upper smerge-refined-removed)
                       (bar muted smerge-base smerge-markers)
                       (wash accent yas-field-highlight mc/region)
                       (accent bg mc/cursor)
                       (active accent line-number-current-line)
                       (active nil hl-line)
                       (bar nil internal-border)
                       (edge edge window-divider window-divider-first-pixel window-divider-last-pixel)
                       (nil edge vertical-border)
                       (nil muted shadow font-lock-comment-face font-lock-comment-delimiter-face
                            roost-dim roost-label roost-status-inactive roost-status-running
                            mode-line-inactive-buffer-id)
                       (nil accent link link-visited font-lock-preprocessor-face
                            magit-section-heading dired-directory
                            roost-title roost-heading roost-key)
                       (nil key font-lock-keyword-face font-lock-type-face font-lock-builtin-face
                            ansi-color-magenta)
                       (nil fn font-lock-function-name-face font-lock-function-call-face
                            font-lock-variable-name-face magit-branch-local ansi-color-blue)
                       (nil str font-lock-string-face font-lock-doc-face magit-branch-remote
                            ansi-color-cyan)
                       (nil num font-lock-constant-face ansi-color-yellow)
                       (nil warn warning roost-status-permission)
                       (nil muted roost-status-ready)
                       (nil good success ansi-color-green roost-diff-added)
                       (nil bad error ansi-color-red roost-status-failed roost-diff-removed)
                       (wash fg highlight secondary-selection)
                       (wash accent tab-line-highlight roost-current)
                       (active fg roost-selection)
                       (del bad tab-line-close-highlight)
                       (bar muted magit-diff-hunk-heading diff-hunk-header)
                       (bar fg magit-diff-hunk-heading-highlight)
                       (sub nil magit-section-highlight)
                       (bg fg magit-diff-context)
                       (sub fg magit-diff-context-highlight)
                       (add good diff-added magit-diff-added magit-diff-added-highlight)
                       (del bad diff-removed magit-diff-removed magit-diff-removed-highlight)))
        (dolist (face (cddr group)) (tint face (nth 1 group) (car group))))
      ;; Plain fills keep the hit area of the row. In particular, do not
      ;; add another bar above the user's existing window-local tabs.
      (dolist (group '((tabs muted 120 1 normal tab-line tab-line-active tab-line-inactive
                            tab-line-tab-inactive tab-line-tab-inactive-alternate)
                       (tabs fg 120 1 medium tab-line-tab-current tab-line-tab)
                       (sub fg 125 4 normal header-line header-line-active header-line-inactive)
                       (bar fg 120 5 normal mode-line mode-line-active)
                       (bar muted 120 5 normal mode-line-inactive)))
        (let ((bg (color (car group))))
          (dolist (face (nthcdr 5 group))
            (style face :family bezel-sans-family :foreground (color (cadr group))
                   :background bg :height (nth 2 group) :weight (nth 4 group)
                   :box (list :line-width (nth 3 group) :color bg)
                   :underline nil :overline nil))))
      ;; Selection and the current line must remain distinct without
      ;; altering cursor shape, glyph metrics, or the editing commands.
      (style 'region :background (if dark "#443d68" "#ded8fa") :extend t)
      (style 'show-paren-match :foreground (color 'accent) :background (color 'wash)
             :weight 'bold :underline t :box nil)
      (style 'show-paren-mismatch :foreground (color 'bad) :background (color 'del)
             :weight 'bold :underline t :box nil)
      (style 'mode-line-emphasis :foreground (color 'accent) :weight 'medium)
      (style 'mode-line-buffer-id :foreground (color 'fg) :weight 'semi-bold)
      (style 'tab-line-tab-modified :foreground (color 'num) :weight 'semi-bold)
      (style 'help-key-binding :foreground (color 'accent) :box nil :inherit nil)
      (style 'roost-key :foreground (color 'accent) :weight 'medium :box nil :inherit nil)
      (style 'tab-line-tab-special :slant 'normal)
      (style 'font-lock-comment-face :foreground (color 'quiet) :slant 'normal)
      (style 'font-lock-doc-face :foreground (color 'str) :slant 'normal)
      (style 'roost-field :family bezel-mono-family :height 115)
      (style 'roost-diff-added :family bezel-mono-family :height 115 :foreground (color 'good))
      (style 'roost-diff-removed :family bezel-mono-family :height 115 :foreground (color 'bad))
      (style 'roost-prose :family bezel-sans-family :height 130)
      (style 'variable-pitch :family bezel-sans-family :height 135 :foreground (color 'fg)))
    (append (bezel-reference--faces dark)
            (bezel-writing--faces dark)
            (bezel-results--faces dark)
            (bezel-utilities--faces dark)
            (bezel-completion--faces dark)
            (bezel-company--faces dark)
            (bezel-menus--faces dark)
            (bezel-terminal--faces dark) specs)))

(defun bezel-compact--apply (&optional theme)
  "Follow the user's light/dark switch without replacing their base theme."
  ;; Enabling a theme also recursively enables `user'.  Refresh the buffers
  ;; and task views once, after the outer theme has taken effect.
  (when (and bezel-compact-mode (not bezel-compact--busy)
             (not (memq theme '(user bezel-compact))))
    (when theme (setq bezel--appearance nil))
    (let ((bezel-compact--busy t)
          (dark (bezel-palette-dark-p)))
      ;; The profile’s appearance switch disables every theme. Rebuild this
      ;; private overlay from scratch, without stale duplicate face entries.
      (unless (memq 'bezel-compact custom-enabled-themes)
        (put 'bezel-compact 'theme-settings nil))
      (apply #'custom-theme-set-faces 'bezel-compact (bezel-compact--palette dark))
      (enable-theme 'bezel-compact)
      (tab-line-force-update t)
      (bezel-compact--sync-buffers)
      (bezel-roost--refresh)
      (force-mode-line-update t))))

(defun bezel-compact--padded-icon (icon)
  "Widen the click target with the same keymap and tooltip as ICON."
  (if (or (not (stringp icon)) (zerop (length icon))) icon
    (let ((spacer (copy-sequence " ")))
      (dolist (key '(keymap local-map mouse-face help-echo follow-link pointer))
        (when-let* ((value (get-text-property 0 key icon)))
          (put-text-property 0 1 key value spacer)))
      (concat spacer icon spacer))))

(defvar-local bezel-compact--cookies nil)
(defvar-local bezel-compact--spacing nil)

(defun bezel-compact--tab (label)
  "Inset the title inside its tab, including its select and split targets."
  (if (or (not (stringp label)) (string-empty-p label)
          (not (buffer-live-p (get-text-property 0 'tab label)))) label
    (concat (apply #'propertize "  " (text-properties-at 0 label)) label)))

(defun bezel-compact--row-spacing ()
  "Apply density until a later local change takes precedence."
  (when (or (null bezel-compact--spacing)
            (and (local-variable-p 'line-spacing)
                 (equal (nth 2 bezel-compact--spacing) line-spacing)))
    (unless bezel-compact--spacing
      (setq bezel-compact--spacing (list (local-variable-p 'line-spacing) line-spacing nil)))
    (let ((value (if bezel-compact-roomier-tasks
                     (if (derived-mode-p 'roost-task-info-mode) 1 3)
                   (nth 1 bezel-compact--spacing))))
      (setq-local line-spacing value)
      (setq bezel-compact--spacing (list (car bezel-compact--spacing)
                                         (nth 1 bezel-compact--spacing) value)))))

(defvar-local bezel-compact--gutter nil)

(defun bezel-compact--utility ()
  "Remove the editor's second numbering column on non-editing surfaces.
Keep the source coordinates supplied by Occur, grep and compilation.
Leave manual adjustments made after applying the style alone."
  (cond
   ((and bezel-compact-mode
         (memq major-mode '(Custom-mode help-mode Info-mode package-menu-mode
                           completion-list-mode occur-mode grep-mode compilation-mode
                           xref--xref-buffer-mode dired-mode)))
    (unless bezel-compact--gutter
      (dolist (name '(display-line-numbers line-prefix))
        (let* ((old (symbol-value name))
               (value (if (eq name 'line-prefix)
                          (propertize " " 'display '(space :width (8))) nil)))
          (when (if (eq name 'line-prefix) (null old) old)
            (push (list name (local-variable-p name) old value) bezel-compact--gutter)
            (set (make-local-variable name) value))))))
   (bezel-compact--gutter
    (pcase-dolist (`(,name ,local ,original ,ours) bezel-compact--gutter)
      (when (and (local-variable-p name) (eq (symbol-value name) ours))
        (if local (set name original) (kill-local-variable name))))
    (setq bezel-compact--gutter nil))))

(defun bezel-compact--style-view ()
  "Refresh the current buffer after a mode or appearance change."
  (bezel-compact--utility)
  (bezel-reference--sync)
  (bezel-writing--sync)
  (bezel-markdown--sync)
  (bezel-results--sync)
  (when (derived-mode-p 'magit-mode) (bezel-magit--sync))
  (when (eq major-mode 'dired-mode) (bezel-dired--style))
  (bezel-conversation--style)
  (bezel-chrome--mode-line)
  (when (or bezel-compact--spacing
            (derived-mode-p 'roost-dashboard-mode 'roost-task-info-mode))
    (mapc #'face-remap-remove-relative bezel-compact--cookies)
    (setq bezel-compact--cookies nil)
    (cond
     (bezel-compact-mode
        (let* ((inspector (eq major-mode 'roost-task-info-mode))
               (background (bezel-chrome--color (if inspector 'panel 'sub))))
          (bezel-compact--row-spacing)
          (when (eq major-mode 'roost-dashboard-mode)
            (dolist (face '(header-line header-line-active header-line-inactive))
              (push (face-remap-add-relative face :box (list :line-width 4 :color background)
                                             :background background :underline nil)
                    bezel-compact--cookies)))
          (when (eq major-mode 'roost-sidebar-list-mode)
            (push (face-remap-add-relative 'roost-current
                                           :background (bezel-chrome--color 'wash)
                                           :foreground (bezel-chrome--color 'accent))
                  bezel-compact--cookies))
          (when (derived-mode-p 'roost-sidebar-list-mode 'roost-task-info-mode)
            (dolist (face '(header-line header-line-active header-line-inactive))
              (push (face-remap-add-relative face :background background :underline nil
                                             :box (list :line-width (if inspector 4 5)
                                                        :color background))
                    bezel-compact--cookies))
            (push (face-remap-add-relative 'default (bezel-compact--ui-font 125))
                  bezel-compact--cookies)
            (push (face-remap-add-relative 'roost-dim (bezel-compact--ui-font 120))
                  bezel-compact--cookies)
            (push (face-remap-add-relative 'roost-title :family bezel-sans-family :height 160
                                           :weight 'semi-bold :foreground (bezel-chrome--color 'fg))
                  bezel-compact--cookies)
            (dolist (face '(default fringe))
              (push (face-remap-add-relative face :background background)
                    bezel-compact--cookies)))))
     (t
      (when bezel-compact--spacing
        (when (and (local-variable-p 'line-spacing)
                   (equal line-spacing (nth 2 bezel-compact--spacing)))
          (if (car bezel-compact--spacing)
              (setq-local line-spacing (nth 1 bezel-compact--spacing))
            (kill-local-variable 'line-spacing)))
        (setq bezel-compact--spacing nil))))))

(defun bezel-compact--sync-buffers ()
  (dolist (buffer (buffer-list))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (save-match-data (bezel-compact--style-view))))))

(defun bezel-compact-toggle-activity ()
  "Switch between Activity and Labels in the Roost dashboard and sidebar."
  (interactive)
  (unless bezel-compact-mode (user-error "Enable bezel-compact-mode first"))
  (setq bezel-sidebar-show-activity (not bezel-sidebar-show-activity))
  (bezel-roost--refresh)
  (run-hooks 'bezel--settings-changed-hook)
  (force-window-update t)
  (message "Roost indicators use %s" (if bezel-sidebar-show-activity "Activity" "Labels")))

(defun bezel-compact-toggle-task-spacing ()
  "Switch just the Roost rows between the original spacing and larger targets."
  (interactive)
  (unless bezel-compact-mode (user-error "Enable bezel-compact-mode first"))
  (setq bezel-compact-roomier-tasks (not bezel-compact-roomier-tasks))
  (bezel-compact--sync-buffers)
  (bezel-roost--refresh)
  (run-hooks 'bezel--settings-changed-hook)
  (force-window-update t)
  (message "Roost uses %s" (if bezel-compact-roomier-tasks
                              "larger task rows" "extra compact task rows")))

(defvar bezel-compact-mode-map (make-sparse-keymap))

(defun bezel-compact--pad-buttons ()
  "Pad available tab buttons and remember the exact strings we install.
Emacs 30 only provides the ordinary close button."
  (setq bezel-compact--original
        (cl-loop for var in '(tab-line-close-button tab-line-close-modified-button)
                 when (boundp var)
                 collect (let* ((old (symbol-value var))
                                (new (bezel-compact--padded-icon old)))
                           (set var new)
                           (list var old new)))))

(defun bezel-compact--restore-buttons ()
  "Leave later changes by the user or another package untouched."
  (pcase-dolist (`(,var ,old ,new) bezel-compact--original)
    (when (and (boundp var) (eq (symbol-value var) new))
      (set var old))))

(defun bezel-compact--enable ()
  "Install the visual treatment once, including on buffers created later."
  (unless (and (display-graphic-p) (image-type-available-p 'svg))
    (user-error "Bezel needs a graphical frame with SVG support"))
  (bezel-compact--pad-buttons)
  (add-hook 'after-change-major-mode-hook #'bezel-compact--style-view 90)
  (add-hook 'enable-theme-functions #'bezel-compact--apply)
  (advice-add 'tab-line-tab-name-format-default :filter-return #'bezel-compact--tab)
  (bezel-clone--install t)
  (bezel-reference--install t)
  (bezel-writing--install t)
  (bezel-markdown--install t)
  (bezel-results--install t)
  (bezel-chrome--install t)
  (bezel-completion--install t)
  (bezel-company--install t)
  (bezel-menus--install t)
  (bezel-magit--install t)
  (bezel-dired--install t)
  (bezel-conversation--install t)
  (bezel-roost--install t)
  (bezel-compact--apply))

(defun bezel-compact--disable ()
  "Remove only our UI changes, including after an interrupted activation."
  (when bezel-compact--original
    (remove-hook 'after-change-major-mode-hook #'bezel-compact--style-view)
    (remove-hook 'enable-theme-functions #'bezel-compact--apply)
    (advice-remove 'tab-line-tab-name-format-default #'bezel-compact--tab)
    (bezel-compact--restore-buttons)
    (setq bezel-compact--original nil bezel--appearance nil)
    ;; An unavailable optional integration must not strand the others.
    (dolist (fn '(bezel-clone--install bezel-results--install bezel-markdown--install
                  bezel-writing--install bezel-reference--install
                  bezel-menus--install bezel-company--install bezel-completion--install
                  bezel-chrome--install bezel-magit--install bezel-dired--install
                  bezel-conversation--install bezel-roost--install))
      (with-demoted-errors "Bezel cleanup failed: %S" (funcall fn nil)))
    (when (memq 'bezel-compact custom-enabled-themes)
      (disable-theme 'bezel-compact))
    (bezel-compact-reset-code-fonts)
    (bezel-compact--sync-buffers)
    (bezel-roost--refresh)
    (run-hooks 'bezel--settings-changed-hook)
    (force-mode-line-update t)))

(define-minor-mode bezel-compact-mode
  "Toggle compact styling globally while preserving the active base theme."
  :global t :keymap bezel-compact-mode-map :group 'faces
  (if bezel-compact-mode
      (unless bezel-compact--original
        (let (done)
          (unwind-protect
              (progn (bezel-compact--enable) (setq done t))
            (unless done
              (setq bezel-compact-mode nil)
              (bezel-compact--disable)))))
    (bezel-compact--disable))
  (tab-line-force-update t))

(provide 'bezel-compact)
;;; bezel-compact.el ends here
