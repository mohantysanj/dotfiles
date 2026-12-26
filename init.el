;;; init.el --- Minimal Emacs configuration -*- lexical-binding: t -*-

;;; Commentary:
;; A focused writing and research environment with Vertico completion,
;; Org-mode integration, NIH grant support, and Scrivener-style two-pane editing.
;;
;; Portable: Works on any machine with Emacs 28+
;; Dependencies installed automatically via use-package
;;
;; First-run notes:
;; - Packages are installed automatically on first launch (requires network)
;; - Run M-x nerd-icons-install-fonts once after initial setup for proper icons
;; - Customize my/org-directory and my/bibliography-file for your paths

;;; Code:

;;;; ============================================================
;;;;                    EARLY INIT / PERFORMANCE
;;;; ============================================================

;; Increase GC threshold during startup, reset after init
(setq gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 16 1024 1024)  ; 16MB
                  gc-cons-percentage 0.1)
            (message "Emacs ready in %.2f seconds with %d garbage collections."
                     (float-time (time-subtract after-init-time before-init-time))
                     gcs-done)))

;;;; ============================================================
;;;;                    PACKAGE MANAGEMENT
;;;; ============================================================

(require 'package)
;; package-archives is set in early-init.el so Emacs 27+ auto-initialization
;; uses MELPA.  package-initialize is omitted: it runs automatically before
;; init.el in Emacs 27+, and an explicit call causes a startup warning in 29+.

;; Defined before use so the refresh guard below can call it.
(defvar my/package-refreshed nil
  "Flag to avoid multiple refreshes in one session.")

(defun my/ensure-package-refresh ()
  "Refresh package contents once per session if needed."
  (unless my/package-refreshed
    (package-refresh-contents)
    (setq my/package-refreshed t)))

(unless (package-installed-p 'use-package)
  (my/ensure-package-refresh)
  (package-install 'use-package))

(require 'use-package)
(setq use-package-always-ensure t)

;;;; ============================================================
;;;;                    NATIVE COMPILATION
;;;; ============================================================

(when (and (fboundp 'native-comp-available-p)
           (native-comp-available-p))
  (setq native-comp-async-report-warnings-errors nil)
  (if (boundp 'native-comp-jit-compilation)
      (setq native-comp-jit-compilation t)
    (setq native-comp-deferred-compilation t)))

;;;; ============================================================
;;;;                    USER PATHS (CUSTOMIZE THESE)
;;;; ============================================================

(defgroup my/paths nil
  "User-specific paths for org files and bibliography."
  :group 'convenience
  :prefix "my/")

(defcustom my/org-directory "~/Sync/Documents/org"
  "Directory for org files. Change this to match your setup."
  :type 'directory
  :group 'my/paths)

(defcustom my/bibliography-file "~/Sync/Documents/bib/references.bib"
  "Path to bibliography file. Change this to match your setup."
  :type 'file
  :group 'my/paths)

(defcustom my/notes-directory "~/Sync/Documents/notes/"
  "Directory for Denote notes."
  :type 'directory
  :group 'my/paths)

;; Create org directory if it doesn't exist
(unless (file-exists-p my/org-directory)
  (make-directory my/org-directory t))

(unless (file-exists-p my/notes-directory)
  (make-directory my/notes-directory t))

;;;; ============================================================
;;;;                    UI: CLEAN VISUAL ENVIRONMENT
;;;; ============================================================

(menu-bar-mode -1)
(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))
(setq inhibit-startup-screen t)
(setq-default line-spacing 0.2)
(global-visual-line-mode t)

;; Frame configuration — fullscreen applied after init to avoid WM race on width
(setq initial-frame-alist '((top . 1) (width . 85) (internal-border-width . 40)))
(setq default-frame-alist '((top . 1) (width . 85) (internal-border-width . 40)))

;; WSL's window layer ignores `fullheight', so frames there are maximized instead.
(defconst my/wsl-p
  (and (eq system-type 'gnu/linux)
       (string-match-p "[Mm]icrosoft" (or operating-system-release "")))
  "Non-nil when Emacs is running under WSL.")

(defun my/size-frame (&optional frame)
  "Maximize FRAME on WSL; elsewhere center it and use the full height."
  (if my/wsl-p
      (set-frame-parameter frame 'fullscreen 'maximized)
    (my/center-frame frame)
    (set-frame-parameter frame 'fullscreen 'fullheight)))

;; Center frame horizontally on the display
(defun my/center-frame (&optional frame)
  "Center FRAME (or current frame) horizontally on the display."
  (interactive)
  (let ((frame (or frame (selected-frame))))
    (when (display-graphic-p frame)
      (let* ((display-width (display-pixel-width))
             (frame-width (frame-pixel-width frame))
             (left (max 0 (/ (- display-width frame-width) 2))))
        (set-frame-parameter frame 'left left)))))

;; Typography - with fallbacks for portability
(defun my/set-fonts ()
  "Set fonts with fallbacks for different systems."
  (when (display-graphic-p)
    ;; Monospace is the default so code and columns line up; mixed-pitch-mode
    ;; switches prose buffers to the variable-pitch font.
    (let ((mono-fonts '("JetBrains Mono" "Fira Code" "Source Code Pro" "Consolas" "DejaVu Sans Mono" "Monospace")))
      (cl-loop for font in mono-fonts
               when (member font (font-family-list))
               do (progn
                    (set-face-attribute 'default nil :family font :height 140)
                    (set-face-attribute 'fixed-pitch nil :family font :height 1.0)
                    (cl-return))))
    (let ((prose-fonts '("Inter" "SF Pro Text" "Helvetica Neue" "Arial" "DejaVu Sans")))
      (cl-loop for font in prose-fonts
               when (member font (font-family-list))
               do (progn
                    (set-face-attribute 'variable-pitch nil :family font :height 1.0)
                    (cl-return))))))

;; Set fonts, center, and apply full height after init (daemon mode compatible).
;; fullscreen is applied here rather than in frame-alist to avoid a WM race
;; condition that could cause the initial frame to appear at the wrong width.
(if (daemonp)
    (add-hook 'after-make-frame-functions
              (lambda (frame)
                (with-selected-frame frame
                  (my/set-fonts)
                  (my/size-frame frame))))
  (add-hook 'after-init-hook #'my/set-fonts)
  ;; On WSL, wait until fonts are set and the window is up before maximizing.
  (add-hook (if my/wsl-p 'window-setup-hook 'after-init-hook) #'my/size-frame t)
  ;; Cinnamon doesn't focus new Emacs windows, so ask for focus once startup is done.
  (add-hook 'window-setup-hook
            (lambda ()
              (when (display-graphic-p)
                (select-frame-set-input-focus (selected-frame))))
            t))

;; Themes: dark Gruvbox by default, warm light Modus for daytime (F5 switches)
(defvar my/dark-theme 'doom-gruvbox)
(defvar my/light-theme 'modus-operandi-tinted)

(defun my/scale-org-headings ()
  "Make the top Org headings slightly larger than body text."
  (when (facep 'org-level-1)
    (set-face-attribute 'org-level-1 nil :height 1.3)
    (set-face-attribute 'org-level-2 nil :height 1.15)
    (set-face-attribute 'org-level-3 nil :height 1.05)))

(defun my/load-theme (theme)
  "Load THEME on its own and reapply fringe color and heading sizes."
  (mapc #'disable-theme custom-enabled-themes)
  (load-theme theme :no-confirm)
  ;; Blend the fringes into the padding around the text.
  (set-face-attribute 'fringe nil :background (face-background 'default))
  (my/scale-org-headings))

(defun my/toggle-theme ()
  "Switch between the dark and light themes."
  (interactive)
  (my/load-theme (if (memq my/dark-theme custom-enabled-themes)
                     my/light-theme
                   my/dark-theme)))

(global-set-key (kbd "<f5>") #'my/toggle-theme)
(with-eval-after-load 'org (my/scale-org-headings))

(use-package modus-themes :defer t)

(use-package doom-themes
  :config
  (my/load-theme my/dark-theme)
  (doom-themes-org-config))

;;;; ============================================================
;;;;                    FILES AND SESSION MEMORY
;;;; ============================================================

(global-auto-revert-mode 1)  ; reload files changed on disk (e.g. by Sync)
(savehist-mode 1)            ; minibuffer history
(save-place-mode 1)          ; cursor position in each file
(recentf-mode 1)             ; recent files, listed in C-x b

;;;; ============================================================
;;;;                    COMPLETION FRAMEWORK
;;;; ============================================================

(use-package vertico
  :init (vertico-mode))

(use-package marginalia
  :init (marginalia-mode))

(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides '((file (styles basic partial-completion)))))

(use-package consult
  :bind (("C-s" . consult-line)
         ("M-i" . consult-imenu)
         ("M-y" . consult-yank-pop)
         ("C-x b" . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x 5 b" . consult-buffer-other-frame)
         ("C-c r" . consult-ripgrep))
  :config
  (setq consult-preview-key 'any)
  ;; Narrow to subtree only after consult-imenu jumps, not all consult commands
  (advice-add 'consult-imenu :after
              (lambda (&rest _)
                (when (derived-mode-p 'org-mode)
                  (org-narrow-to-subtree)))))

(use-package embark
  :bind (("C-." . embark-act)))

(use-package embark-consult
  :after (embark consult))

(use-package which-key
  :init (which-key-mode))

(use-package nerd-icons-completion
  :after marginalia
  :config
  (nerd-icons-completion-mode)
  (add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup)
  ;; Install Nerd Fonts on first use, deferred so it doesn't block startup
  (when (and (display-graphic-p)
             (not (find-font (font-spec :name "Symbols Nerd Font Mono"))))
    (run-with-idle-timer 2 nil (lambda () (nerd-icons-install-fonts t)))))

;;;; ============================================================
;;;;                    WRITING MODES
;;;; ============================================================

(use-package mixed-pitch
  :hook (org-mode . mixed-pitch-mode))

;; Measured in monospace columns; proportional prose fits more characters per line.
(defcustom my/prose-width 62
  "Width of the text column in Org and writeroom buffers."
  :type 'integer
  :group 'convenience)

(use-package visual-fill-column
  :hook (org-mode . visual-fill-column-mode)
  :custom
  (visual-fill-column-width my/prose-width)
  (visual-fill-column-center-text t))

;; Spell-check prose; M-$ corrects the word at point
(use-package flyspell
  :ensure nil
  :if (or (executable-find "aspell") (executable-find "hunspell"))
  :hook (org-mode . flyspell-mode)
  :custom (flyspell-issue-message-flag nil)
  :config
  ;; Leave C-. to embark-act
  (define-key flyspell-mode-map (kbd "C-.") nil))

(use-package centered-cursor-mode
  :commands centered-cursor-mode)

(use-package wc-mode
  :commands wc-mode
  :config
  (setq-default wc-word-goal 200)
  (setq wc-modeline-format " Words [%W/%w] | Goal [%gw] "))

(use-package writeroom-mode
  :bind ("C-c z" . writeroom-mode)
  :config
  (setq writeroom-width my/prose-width
        writeroom-mode-line t)
  :hook
  ;; writeroom-mode-hook also runs on exit, so use the enable/disable hooks
  ((writeroom-mode-enable  . mixed-pitch-mode)
   (writeroom-mode-enable  . centered-cursor-mode)
   (writeroom-mode-enable  . wc-mode)
   (writeroom-mode-disable . (lambda ()
                               (centered-cursor-mode -1)
                               (wc-mode -1)))))

(use-package logos
  :after org
  :custom
  (logos-outlines-are-pages t)
  (logos-hide-mode-line t)
  (logos-hide-header-line t)
  (logos-variable-pitch t)
  :bind (("<f9>" . logos-focus-mode)
	 :map logos-focus-mode-map
	 ("<next>" . logos-forward-page-dwim)
	 ("<prior>" . logos-backward-page-dwim)))

;;;; ============================================================
;;;;                    ORG MODE
;;;; ============================================================

(use-package org
  :ensure nil  ;; Built-in; don't pull from ELPA (avoids version conflicts)
  :custom
  (org-todo-keywords '((sequence "TOREAD(t)" "READING(r)" "PAUSED(p@)" "TODO(o)" "|" "DONE(d)" "ABORTED(a@)")))
  (org-hide-leading-stars t)
  (org-hide-emphasis-markers t)
  (org-directory my/org-directory)
  (org-agenda-files (list my/org-directory))
  (org-cite-global-bibliography (list my/bibliography-file))
  (org-cite-insert-processor 'citar)
  (org-cite-follow-processor 'citar)
  (org-cite-activate-processor 'citar)
  :bind (("C-c c" . org-capture)
         ("C-c a" . org-agenda)
         ("C-c l" . org-store-link))
  :config
  ;; Capture templates using the customizable path
  (setq org-capture-templates
        `(("j" "Journal" entry (file+datetree ,(expand-file-name "journal.org" my/org-directory))
           "* %?\n %U\n")
          ("n" "Note" entry (file+headline ,(expand-file-name "notes.org" my/org-directory) "Notes")
           "* %?\n %U\n")
          ("t" "Task" entry (file+headline ,(expand-file-name "tasks.org" my/org-directory) "Tasks")
           "* TODO %?\n %U\n")
          ("b" "Book" entry (file+headline ,(expand-file-name "booklist.org" my/org-directory) "Books")
           "** TOREAD %^{Title} / %^{Author} (%^{Year})\n  Notes: %?")))
)
;;;; ============================================================
;;;;                    LOCAL LLM (GPTEL + OLLAMA)
;;;; ============================================================

(use-package gptel
  :ensure t
  :bind (("C-c o" . my/ollama-chat) ; open chat buffer (C-c g is the NIH prefix in Org)
         ("C-c G" . gptel-send)     ; send region or buffer (C-u first for the menu)
         ("C-c R" . gptel-rewrite)) ; revise the selected text
  :config
  ;; Register Ollama as a backend
  (gptel-make-ollama "Ollama"
    :host "localhost:11434"
    :stream t                        ; stream tokens as they arrive
    :request-params '(:keep_alive "2h") ; stay loaded while idle; loading is slow
    :models '(gemma4:12b gpt-oss:20b))

  ;; Set defaults
  (setq gptel-backend (gptel-get-backend "Ollama")
        gptel-model   'gemma4:12b
        gptel-default-mode 'org-mode  ; chat buffers open as org files
        gptel-include-reasoning "*gptel-reasoning*") ; keep thinking out of the text

  (defun my/ollama-chat ()
    "Open the Ollama chat, starting a new one with any selected text."
    (interactive)
    (gptel "*Ollama*" nil
           (and (use-region-p)
                (buffer-substring (region-beginning) (region-end)))
           t))

  ;; Follow the answer as it arrives, then move to the next prompt
  (add-hook 'gptel-post-stream-hook #'gptel-auto-scroll)
  (add-hook 'gptel-post-response-functions #'gptel-end-of-response)

  (defun my/gptel-rewrite-style ()
    "Style rules for rewriting prose.  Code keeps gptel's own prompt."
    (unless (derived-mode-p 'prog-mode)
      "You are a light-touch editor. Follow my instruction and return only the revised text, with no commentary. Keep my wording where possible. Do not change meaning or add claims. Use plain sentences. No em dashes or rhetorical flourishes. Preserve citations and Org markup exactly."))
  (add-hook 'gptel-rewrite-directives-hook #'my/gptel-rewrite-style)

  ;; Start every prompt with core.md, read fresh each time so edits apply at once
  (defun my/gptel-with-core (prompt)
    "Return a function that puts core.md in front of PROMPT."
    (lambda ()
      (let ((core (expand-file-name "~/projects/me/core.md")))
        (if (file-readable-p core)
            (concat (with-temp-buffer
                      (insert-file-contents core)
                      (buffer-string))
                    "\n\n# Your task\n\n" prompt)
          (message "gptel: core.md not found, continuing without it")
          prompt))))

  ;; Named system prompts — your "projects" equivalent
  (setq gptel-directives
        `((default . ,(my/gptel-with-core "You are a helpful assistant. Be concise and precise."))
          (grant   . ,(my/gptel-with-core "You are helping with NIH grant applications. Use standard scientific conventions. Be precise about claims and flag where evidence is needed."))
          (writing . ,(my/gptel-with-core "You are a writing assistant for academic biomedical writing. Improve clarity and flow without changing meaning or adding claims."))))
  ;; Use the default prompt above in new chats
  (setq-default gptel--system-message (alist-get 'default gptel-directives)))
;;;; ============================================================
;;;;                    RESEARCH & KNOWLEDGE MANAGEMENT
;;;; ============================================================

(use-package deft
  :commands deft
  :custom
  (deft-directory my/org-directory)
  (deft-use-filename-as-title t)
  (deft-recursive t))

(use-package denote
  :demand t
  :bind ("C-c n n" . denote)
  :custom
  (denote-directory my/notes-directory)
  (denote-known-keywords '("research" "books"))
  (denote-templates
   '((research . "* What it shows\n\n* For my work\n\n* Next action\n\n")
     (book     . "* Summary\n\n* Key ideas worth keeping\n\n* How it changes my thinking\n\n* What does this connect to if anything\n\n"))))

(use-package consult-denote
  :after denote
  :demand t  ; bind keys at startup; this loads consult too
  :bind
  (("C-c n f" . consult-denote-find)
   ("C-c n g" . consult-denote-grep))
  :config
  (consult-denote-mode 1))

(use-package citar
  :demand t
  :custom
  (citar-bibliography (list my/bibliography-file)))

(use-package citar-embark
  :after (citar embark)
  :no-require
  :config (citar-embark-mode))

(use-package citar-denote
  :after (citar denote)
  :demand t
  :config (citar-denote-mode))

(defun my/booklist-done-hook ()
  "When a book is marked DONE in booklist.org, optionally create a Denote note linked back."
  (when (and (buffer-file-name)
             (string-match-p "booklist\\.org$" (buffer-file-name))
             (string= org-state "DONE")
             (y-or-n-p "Create book note? "))
    (let* ((heading (org-get-heading t t t t))
           (title (replace-regexp-in-string " / .*$" "" heading))
           (note-title (read-string "Book note title: " title))
           ;; Capture file + heading text before buffer switch
           (src-file (buffer-file-name))
           (src-heading heading))
      (run-with-idle-timer
       0 nil
       (lambda ()
         (let ((path (denote note-title '("books") nil nil nil 'book)))
           (with-current-buffer (find-file-noselect path)
             (goto-char (point-min))
             (when (re-search-forward "^#\\+identifier:" nil t)
               (end-of-line)
               (insert "\n#+booklist-entry: [[file:" src-file "][" src-heading "]]"))
             (save-buffer))))))))

(add-hook 'org-after-todo-state-change-hook
          #'my/booklist-done-hook)

;;;; ============================================================
;;;;                    NIH GRANT SUPPORT
;;;; ============================================================

;; PDF viewing - graceful fallback if pdf-tools can't compile
(use-package pdf-tools
  :mode ("\\.pdf\\'" . pdf-view-mode)
  :init
  (add-hook 'pdf-view-mode-hook
            (lambda () (display-line-numbers-mode -1)))
  :config
  (setq pdf-view-display-size 'fit-width)
  ;; Try to install, but don't error if it fails
  (unless (and (boundp 'pdf-info-epdfinfo-program)
               pdf-info-epdfinfo-program
               (file-executable-p pdf-info-epdfinfo-program))
    (condition-case nil
        (pdf-tools-install t)
      (error (message "pdf-tools: epdfinfo not available, using doc-view")))))

;; Load NIH grant setup after org
(with-eval-after-load 'org
  (let ((nih-file (expand-file-name "nih-grant-setup.el" user-emacs-directory)))
    (when (file-exists-p nih-file)
      (load nih-file t))))

;; Pandoc for DOCX export
(use-package ox-pandoc
  :after org)

;;;; ============================================================
;;;;                    SCRIVENER-STYLE TWO-PANE EDITING
;;;; ============================================================

(defgroup my/scrivener nil
  "Scrivener-style two-pane Org writing environment."
  :group 'org
  :prefix "my/scrivener-")

(defcustom my/scrivener-default-heading "Story"
  "Default heading to narrow to when entering Scrivener view."
  :type 'string
  :group 'my/scrivener)

(defcustom my/scrivener-binder-width 0.25
  "Width of the binder pane as a fraction of the frame."
  :type 'float
  :group 'my/scrivener)

(defcustom my/scrivener-sync-delay 0.15
  "Delay in seconds before syncing outline to prose pane."
  :type 'float
  :group 'my/scrivener)

(defvar my/scrivener-saved-window-config nil)
(defvar my/scrivener-sync-timer nil)
(defvar my/scrivener-prose-window nil)
(defvar my/scrivener-outline-window nil)
(defvar my/scrivener-prose-buffer nil)
(defvar my/scrivener-outline-buffer nil)
(defvar my/scrivener-binder-map nil)

;; Declare org functions for byte-compiler
(declare-function org-at-heading-p "org")
(declare-function org-get-heading "org")
(declare-function org-narrow-to-subtree "org")
(declare-function org-fold-show-entry "org-fold")
(declare-function org-show-entry "org")
(declare-function outline-hide-entry "outline")
(declare-function org-edit-headline "org")
(declare-function org-insert-heading-respect-content "org")
(declare-function org-next-visible-heading "org")
(declare-function org-previous-visible-heading "org")
(declare-function org-forward-heading-same-level "org")
(declare-function org-backward-heading-same-level "org")
(declare-function org-overview "org")
(declare-function org-content "org")
(declare-function outline-up-heading "outline")

(defun my/org-scrivener-sync ()
  "Project the heading under point from the Outline to the Prose pane."
  (interactive)
  (require 'org)
  (when (and (derived-mode-p 'org-mode)
             (org-at-heading-p)
             my/scrivener-prose-window
             (window-live-p my/scrivener-prose-window))
    ;; Both panes are indirect clones of one buffer, so positions match exactly.
    (let ((pos (line-beginning-position)))
      (with-selected-window my/scrivener-prose-window
        (widen)
        (goto-char pos)
        (org-narrow-to-subtree)
        (if (fboundp 'org-fold-show-entry)
            (org-fold-show-entry)
          (with-no-warnings (org-show-entry)))
        (recenter-top-bottom 0)
        (unless (bound-and-true-p centered-cursor-mode)
          (centered-cursor-mode 1))))))

(defun my/org-scrivener-sync-debounced ()
  "Debounced version of sync to avoid excessive updates."
  (when my/scrivener-sync-timer
    (cancel-timer my/scrivener-sync-timer))
  (setq my/scrivener-sync-timer
        (run-with-idle-timer my/scrivener-sync-delay nil #'my/org-scrivener-sync)))

(defun my/scrivener-goto-heading ()
  "Navigate to heading under point and sync to prose pane."
  (interactive)
  (require 'org)
  (when (org-at-heading-p)
    (my/org-scrivener-sync)))

(defun my/scrivener-section-word-count ()
  "Show the word count of the text in the prose pane."
  (interactive)
  (unless (buffer-live-p my/scrivener-prose-buffer)
    (user-error "Not in Scrivener view"))
  (my/scrivener-goto-heading)  ; catch up if the delayed sync hasn't run yet
  (with-current-buffer my/scrivener-prose-buffer
    (message "%s: %d words"
             (if (buffer-narrowed-p) "Section" "Whole file")
             (count-words (point-min) (point-max)))))

(defun my/scrivener-count-all-words (&rest _)
  "Count words in the whole file, so the goal survives changing sections."
  (save-restriction
    (widen)
    (count-words (point-min) (point-max))))

;; Plain letters are commands in the binder, so titles are typed in the minibuffer.
(defun my/scrivener-rename-section ()
  "Rename the section at point."
  (interactive)
  (org-edit-headline (read-string "Rename: " (org-get-heading t t t t)))
  (beginning-of-line))

(defun my/scrivener-new-section (title)
  "Add a section called TITLE after the current one, at the same level."
  (interactive "sNew section: ")
  (org-insert-heading-respect-content)
  (insert title)
  (beginning-of-line))

(defun my/scrivener-setup-binder-map ()
  "Initialize the binder keymap after org-mode is available."
  (require 'org)
  (unless my/scrivener-binder-map
    (setq my/scrivener-binder-map (make-sparse-keymap))
    (set-keymap-parent my/scrivener-binder-map org-mode-map)
    ;; Stop stray typing here from editing the manuscript.
    (suppress-keymap my/scrivener-binder-map t)
    (dolist (key '("DEL" "<delete>" "<deletechar>" "|"))
      (define-key my/scrivener-binder-map (kbd key) #'undefined))
    (define-key my/scrivener-binder-map (kbd "RET") #'my/scrivener-goto-heading)
    (define-key my/scrivener-binder-map (kbd "n") #'org-next-visible-heading)
    (define-key my/scrivener-binder-map (kbd "p") #'org-previous-visible-heading)
    (define-key my/scrivener-binder-map (kbd "u") #'outline-up-heading)
    (define-key my/scrivener-binder-map (kbd "f") #'org-forward-heading-same-level)
    (define-key my/scrivener-binder-map (kbd "b") #'org-backward-heading-same-level)
    (define-key my/scrivener-binder-map (kbd "w") #'my/scrivener-section-word-count)
    (define-key my/scrivener-binder-map (kbd "r") #'my/scrivener-rename-section)
    (define-key my/scrivener-binder-map (kbd "a") #'my/scrivener-new-section))
  my/scrivener-binder-map)

(defvar-local my/scrivener-last-tick nil
  "Buffer modification count when the outline was last refolded.")

;; The panes share text but fold separately, so new text would show in the binder.
(defun my/scrivener-hide-body-in-outline ()
  "Keep the section being written folded in the outline pane."
  (let ((tick (buffer-chars-modified-tick))
        (pos (point)))
    (unless (eql tick my/scrivener-last-tick)
      (setq my/scrivener-last-tick tick)
      (when (buffer-live-p my/scrivener-outline-buffer)
        (with-current-buffer my/scrivener-outline-buffer
          (save-excursion
            (save-restriction
              (widen)
              (goto-char pos)
              ;; Search the text, since Org's cache can be stale in shared buffers.
              ;; Text above the first heading has no heading to fold under.
              (end-of-line)
              (when (re-search-backward "^\\*+ " nil t)
                (outline-hide-entry)))))))))

;; `C-x 1' and similar can close a pane, so clean up by buffer, not by window.
(defun my/scrivener-kill-panes ()
  "Kill both pane buffers and forget the view's state."
  (when my/scrivener-sync-timer
    (cancel-timer my/scrivener-sync-timer))
  (when (buffer-live-p my/scrivener-prose-buffer)
    (with-current-buffer my/scrivener-prose-buffer
      (when (bound-and-true-p writeroom-mode)
        (writeroom-mode -1))))
  (dolist (buf (list my/scrivener-outline-buffer my/scrivener-prose-buffer))
    (when (buffer-live-p buf)
      (kill-buffer buf)))
  (setq my/scrivener-sync-timer nil
        my/scrivener-outline-buffer nil
        my/scrivener-prose-buffer nil
        my/scrivener-outline-window nil
        my/scrivener-prose-window nil))

(defun my/scrivener-toggle-binder ()
  "Hide the outline pane, or bring it back at the section being written."
  (interactive)
  (unless (and (buffer-live-p my/scrivener-outline-buffer)
               (buffer-live-p my/scrivener-prose-buffer))
    (user-error "Not in Scrivener view"))
  ;; Find the prose pane again if its window was closed or reused.
  (unless (and (window-live-p my/scrivener-prose-window)
               (eq (window-buffer my/scrivener-prose-window)
                   my/scrivener-prose-buffer))
    (setq my/scrivener-prose-window
          (or (get-buffer-window my/scrivener-prose-buffer)
              (display-buffer my/scrivener-prose-buffer))))
  (select-window my/scrivener-prose-window)
  (if (window-live-p my/scrivener-outline-window)
      (delete-window my/scrivener-outline-window)
    (let ((pos (with-current-buffer my/scrivener-prose-buffer (point-min)))
          (width (truncate (* (window-total-width) my/scrivener-binder-width))))
      (setq my/scrivener-outline-window
            (split-window my/scrivener-prose-window (- width) 'left))
      (set-window-buffer my/scrivener-outline-window my/scrivener-outline-buffer)
      (set-window-point my/scrivener-outline-window pos)
      (set-window-dedicated-p my/scrivener-outline-window t))))

(defun my/scrivener-enable ()
  "Enable Scrivener two-pane view."
  (require 'org)
  (unless (derived-mode-p 'org-mode)
    (user-error "Scrivener view only works in Org buffers"))
  (when (buffer-base-buffer)
    (user-error "Already in an indirect buffer"))
  (my/scrivener-kill-panes)

  (let ((base-name (buffer-name)))
    (setq my/scrivener-saved-window-config (current-window-configuration))
    (let* ((outline-buf (clone-indirect-buffer (concat base-name "-outline") nil))
           (prose-buf (clone-indirect-buffer (concat base-name "-prose") nil)))
      (delete-other-windows)
      (let* ((left-win (selected-window))
             (right-win (split-window-right
                         (truncate (* (window-total-width) my/scrivener-binder-width)))))
        (setq my/scrivener-outline-window left-win
              my/scrivener-prose-window right-win
              my/scrivener-outline-buffer outline-buf
              my/scrivener-prose-buffer prose-buf)

        ;; Setup binder (left)
        (set-window-buffer left-win outline-buf)
        (with-selected-window left-win
          (with-current-buffer outline-buf
            (org-overview)
            (org-content)
            (display-line-numbers-mode -1)
            (visual-fill-column-mode -1)
            (setq-local cursor-type 'bar)
            (setq-local mode-line-format '(" BINDER  " (:eval (let ((base (or (buffer-base-buffer) (current-buffer))))
                                                         (abbreviate-file-name
                                                          (or (buffer-file-name base) (buffer-name base)))))))
            (face-remap-add-relative 'default :height 0.9)
            (use-local-map (my/scrivener-setup-binder-map))
            (add-hook 'post-command-hook #'my/org-scrivener-sync-debounced nil t))
          (set-window-dedicated-p left-win t))

        ;; Setup prose (right)
        (select-window right-win)
        (set-window-buffer right-win prose-buf)
        (with-current-buffer prose-buf
          (setq-local writeroom-maximize-window nil)
          (setq-local writeroom-width my/prose-width)
          (setq-local wc-count-words-function #'my/scrivener-count-all-words)
          (writeroom-mode 1)
          (setq-local mode-line-format
                      '((:eval (if (buffer-modified-p) " Unsaved " " Saved "))
                        (:eval (bound-and-true-p wc-buffer-stats))))
          (add-hook 'post-command-hook #'my/scrivener-hide-body-in-outline nil t)

          ;; Initial heading
          (widen)
          (goto-char (point-min))
          (let ((heading-re (concat "^\\* " (regexp-quote my/scrivener-default-heading))))
            (if (re-search-forward heading-re nil t)
                (org-narrow-to-subtree)
              (message "Heading '* %s' not found." my/scrivener-default-heading))))

        (run-with-idle-timer 0.1 nil
                             (lambda ()
                               (when (window-live-p my/scrivener-prose-window)
                                 (with-selected-window my/scrivener-prose-window
                                   (centered-cursor-mode 1)))))
        (message "Scrivener view: n/p=navigate, a=add, r=rename, w=word count, C-c b=hide/show")))))

(defun my/scrivener-disable ()
  "Disable Scrivener view and restore previous window configuration."
  (let ((base-buf (and (buffer-live-p my/scrivener-prose-buffer)
                       (buffer-base-buffer my/scrivener-prose-buffer)))
        (saved-config my/scrivener-saved-window-config))
    (unless base-buf
      (setq base-buf (and (buffer-live-p my/scrivener-outline-buffer)
                          (buffer-base-buffer my/scrivener-outline-buffer))))
    (setq my/scrivener-saved-window-config nil)
    (if saved-config
        (set-window-configuration saved-config)
      (delete-other-windows)
      (when base-buf (switch-to-buffer base-buf)))
    (my/scrivener-kill-panes)
    (when base-buf
      (with-current-buffer base-buf (widen)))
    (message "Exited Scrivener view.")))

(define-minor-mode my/scrivener-mode
  "Minor mode for Scrivener-style two-pane Org editing."
  :lighter " Scriv"
  :global t
  (if my/scrivener-mode
      (my/scrivener-enable)
    (my/scrivener-disable)))

(defun my/org-scrivener-view ()
  "Toggle Scrivener two-pane view."
  (interactive)
  (if (or (buffer-live-p my/scrivener-outline-buffer)
          (buffer-live-p my/scrivener-prose-buffer))
      (my/scrivener-mode -1)
    (my/scrivener-mode 1)))

(with-eval-after-load 'org
  (define-key org-mode-map (kbd "C-c s") #'my/org-scrivener-view)
  (define-key org-mode-map (kbd "C-c b") #'my/scrivener-toggle-binder))

;;;; ============================================================
;;;;                    CUSTOM FILE (KEEP SETTINGS SEPARATE)
;;;; ============================================================

;; Store customizations in a separate file
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file t))

;;; init.el ends here
