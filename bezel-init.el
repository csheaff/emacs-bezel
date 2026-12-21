;;; bezel-init.el --- Optional profile integration  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

;; Loading this small file registers commands. The styling itself loads lazily.
(add-to-list 'load-path (file-name-directory (or load-file-name buffer-file-name)))
(autoload 'bezel-settings "bezel" "Open Bezel settings." t)
(autoload 'bezel-mode "bezel" "Toggle the Bezel interface." t)
(autoload 'bezel-toggle-startup "bezel" "Toggle Bezel styling at startup." t)

(defun bezel--startup-file ()
  (expand-file-name "var/bezel-startup" user-emacs-directory))

(defun bezel-startup-enabled-p ()
  "Return non-nil if this profile opts into automatic styling."
  (file-regular-p (bezel--startup-file)))

(defun bezel--start (&optional frame)
  "Enable in a graphical session if requested. Ignore terminal-only startup."
  (when (and (bezel-startup-enabled-p)
             (display-graphic-p frame) (not (frame-parent frame)))
    (remove-hook 'after-make-frame-functions #'bezel--start)
    (with-selected-frame (or frame (selected-frame))
      (with-demoted-errors "Bezel startup failed: %S" (bezel-mode 1)))))

(when (and (not noninteractive) (bezel-startup-enabled-p))
  (if (daemonp)
      (add-hook 'after-make-frame-functions #'bezel--start 95)
    (add-hook 'window-setup-hook #'bezel--start 95)))

(provide 'bezel-init)
;;; bezel-init.el ends here
