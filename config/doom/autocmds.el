;;; autocmds.el -*- lexical-binding: t; -*-
;;
;; Autocommands that are NOT Doom defaults.
;; (Doom already provides: save-place-mode, evil-goggles, so-long-mode,
;;  ws-butler for non-destructive trim on touched lines, etc.)

;; ---------- Projectile: search paths for switch-project ----------
(after! projectile
  (setq projectile-project-search-path '("~/Git/" "~/Documents/")))
