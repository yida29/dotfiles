; =============================================================================
; cursor-keys (AutoHotkey v2): global Ctrl+P / Ctrl+N cursor movement.
;
;   Ctrl+N       -> Down
;   Ctrl+P       -> Up
;   Ctrl+Shift+N -> Shift+Down (extend the selection)
;   Ctrl+Shift+P -> Shift+Up   (extend the selection)
;
; No per-app exceptions: these work in every application, terminals and
; editors included. Standalone on purpose: unrelated to vim-ime.ahk.
; Installed and started by setup-cursor-keys.ps1; keep this file ASCII-only.
; =============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force

^n::Send "{Down}"
^+n::Send "+{Down}"
^p::Send "{Up}"
^+p::Send "+{Up}"
