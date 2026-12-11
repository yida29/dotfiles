; =============================================================================
; vim-ime hand-off for Windows (AutoHotkey v2). The Windows counterpart of
; .hammerspoon/init.lua + the iTerm2 "Japanese Input" hotkey window.
;
;   Win+J  -> open the vim-ime pad (bin/vim-ime inside WSL) in its own
;             Windows Terminal window, remembering the window we came from.
;   <CR>   -> (in the pad) .vimrc writes the committed text to
;             ~/.cache/vim-ime/commit and stays alive (resident). We pick
;             that file up, put the text on the clipboard, refocus the
;             remembered window, send Ctrl+V, then minimize the pad so
;             the next hotkey press reopens it instantly.
;
; Quitting the pad without committing (:q) leaves no file, so we only hand
; focus back. Installed and started by setup-vim-ime.ps1; keep this file
; ASCII-only.
; =============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force

PAD_TITLE      := "vim-ime"
PAD_COLS       := 100
PAD_ROWS       := 12
PAD_LAUNCH_SEC := 10    ; how long to wait for the terminal window to appear
POLL_MS        := 50
PASTE_DELAY_MS := 80    ; let the focus change settle before Ctrl+V

; Exact title match, so a terminal tab that merely mentions vim-ime is never
; mistaken for the pad.
SetTitleMatchMode 3

targetHwnd  := 0    ; window to paste into
padHwnd     := 0    ; the pad's terminal window, 0 when closed
handoffPath := ""   ; \\wsl.localhost\<distro>\home\<user>\.cache\vim-ime\commit

#j:: TogglePad()

; Muhenkan+J also opens the pad: the Windows key is awkward to reach.
; Matched by scan code (sc07B), not vk1D: the keyboard hardware is JIS
; but the Windows layout is English, so the key produces no vk1D.
; Muhenkan alone keeps its native behaviour (it fires on release when
; no combination followed).
sc07B & j:: TogglePad()
sc07B:: MuhenkanAlone()

MuhenkanAlone() {
    LogEvent("muhenkan-alone")
    Send "{vk1D}"
}

LogEvent(msg) {
    try FileAppend(FormatTime(, "HH:mm:ss") " " msg "`n",
        "C:\Users\yuto-ida\AppData\Local\Temp\vim-ime-log.txt")
}

TogglePad() {
    global padHwnd
    LogEvent("togglepad")
    if !(padHwnd && WinExist("ahk_id " padHwnd)) {
        ; Adopt a pad left running by an earlier instance of this script
        ; (e.g. after a restart) instead of launching a second one.
        padHwnd := WinExist(PAD_TITLE " ahk_exe WindowsTerminal.exe")
        if padHwnd
            SetTimer WatchPad, POLL_MS
    }
    if padHwnd && WinExist("ahk_id " padHwnd) {
        if WinActive("ahk_id " padHwnd) {
            ; Second press while typing: tuck the pad away, keep its text.
            WinMinimize "ahk_id " padHwnd
            FocusTarget()
        } else {
            RememberTarget()
            WinActivate "ahk_id " padHwnd
        }
        return
    }

    RememberTarget()
    file := HandoffFile()
    if file = ""
        return
    ; A commit left behind by a pad that ran outside this script must not be
    ; pasted now.
    try FileDelete file

    ; --cd ~ plus a relative path: no quoting or shell needed to find the
    ; launcher, and it works whatever the login shell's PATH is.
    try {
        Run "wt.exe -w new --focus --size " PAD_COLS "," PAD_ROWS
            . " new-tab --title " PAD_TITLE " --suppressApplicationTitle"
            . " wsl.exe --cd ~ -e .local/bin/vim-ime"
    } catch {
        Notify("could not start Windows Terminal (wt.exe)")
        return
    }
    padHwnd := WinWait(PAD_TITLE " ahk_exe WindowsTerminal.exe", , PAD_LAUNCH_SEC)
    if !padHwnd {
        Notify("the pad window did not appear")
        return
    }
    PlacePadBottomRight(padHwnd)
    WinActivate "ahk_id " padHwnd
    ImeOff(padHwnd)
    SetTimer WatchPad, POLL_MS
}

; Runs while the pad is open: a commit file means "paste", the window
; disappearing without one means "cancelled".
WatchPad() {
    global padHwnd
    ; The adoption path in TogglePad starts this watcher without going
    ; through the launch path that resolves the handoff file; resolve it
    ; here instead, or commits are never seen.
    if handoffPath = ""
        HandoffFile()
    if FileExist(handoffPath) {
        text := ""
        try text := FileRead(handoffPath, "UTF-8")
        try FileDelete handoffPath
        ; Vim stays alive after a commit (resident pad). Paste first --
        ; that moves focus to the target -- then tuck the pad away. The
        ; watcher keeps running for the next commit.
        Paste(text)
        if padHwnd && WinExist("ahk_id " padHwnd)
            WinMinimize "ahk_id " padHwnd
    } else if !WinExist("ahk_id " padHwnd) {
        SetTimer WatchPad, 0
        padHwnd := 0
        FocusTarget()
    }
}

RememberTarget() {
    global targetHwnd
    active := WinExist("A")
    if active && active != padHwnd
        targetHwnd := active
}

FocusTarget() {
    if !(targetHwnd && WinExist("ahk_id " targetHwnd))
        return false
    WinActivate "ahk_id " targetHwnd
    return WinWaitActive("ahk_id " targetHwnd, , 1) != 0
}

Paste(text) {
    if text = ""
        return
    ; Vim joins lines with LF; Windows clipboards expect CRLF.
    text := StrReplace(StrReplace(text, "`r`n", "`n"), "`n", "`r`n")
    A_Clipboard := text
    ; No target to return to: leave the text on the clipboard rather than
    ; typing it into whatever happens to be focused.
    if !FocusTarget() {
        Notify("copied to the clipboard (the original window is gone)")
        return
    }
    Sleep PASTE_DELAY_MS
    Send "^v"
}

; The commit file lives in WSL; ask WSL once where its home is from the
; Windows side (\\wsl.localhost\...) and cache the answer.
HandoffFile() {
    global handoffPath
    if handoffPath != ""
        return handoffPath
    out := A_Temp "\vim-ime-wsl-home.txt"
    try FileDelete out
    home := ""
    try {
        RunWait A_ComSpec ' /c wsl.exe --cd ~ -e wslpath -w . > "' out '"', , "Hide"
        home := Trim(FileRead(out, "UTF-8"), " `t`r`n")
        FileDelete out
    }
    if SubStr(home, 1, 2) != "\\" {
        Notify("could not locate the WSL home directory")
        return ""
    }
    handoffPath := home "\.cache\vim-ime\commit"
    return handoffPath
}

; SKK inside Vim does the conversion. If the Windows IME is also on in the
; pad, it swallows the keystrokes before Vim sees them, so switch it off
; for this window (WM_IME_CONTROL / IMC_SETOPENSTATUS = 0).
ImeOff(hwnd) {
    try {
        imeWnd := DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
        if imeWnd
            SendMessage 0x283, 0x006, 0, , "ahk_id " imeWnd
    }
}

; The pad lives in the bottom-right corner of the target window's
; monitor (work area, so it sits just above the taskbar).
PlacePadBottomRight(hwnd) {
    try {
        mon := MonitorGetPrimary()
        if targetHwnd && WinExist("ahk_id " targetHwnd) {
            WinGetPos &tx, &ty, &tw, &th, "ahk_id " targetHwnd
            Loop MonitorGetCount() {
                MonitorGetWorkArea A_Index, &l, &t, &r, &b
                cx := tx + tw // 2, cy := ty + th // 2
                if cx >= l && cx < r && cy >= t && cy < b {
                    mon := A_Index
                    break
                }
            }
        }
        MonitorGetWorkArea mon, &l, &t, &r, &b
        WinGetPos , , &w, &h, "ahk_id " hwnd
        WinMove r - w, b - h, , , "ahk_id " hwnd
    }
}

Notify(msg) {
    ToolTip "vim-ime: " msg
    SetTimer () => ToolTip(), -3000
}
