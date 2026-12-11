# =============================================================================
# Set up the Win+J vim-ime pad (see vim-ime.ahk). Run as the normal user, no
# Administrator needed:
#
#   powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\work\dotfiles\windows\setup-vim-ime.ps1
#
# Installs AutoHotkey v2 if missing, copies vim-ime.ahk to
# %LOCALAPPDATA%\vim-ime (so logon doesn't depend on WSL being up), adds a
# Startup shortcut and (re)starts the script.
# Idempotent; re-run after editing vim-ime.ahk. Keep this file ASCII-only.
# =============================================================================
$ErrorActionPreference = "Stop"

function Find-AutoHotkey {
    foreach ($root in "$env:LOCALAPPDATA\Programs", $env:ProgramFiles) {
        $exe = Join-Path $root "AutoHotkey\v2\AutoHotkey64.exe"
        if (Test-Path $exe) { return $exe }
    }
}

$ahk = Find-AutoHotkey
if (-not $ahk) {
    winget install -e --id AutoHotkey.AutoHotkey --scope user `
        --accept-source-agreements --accept-package-agreements
    $ahk = Find-AutoHotkey
    if (-not $ahk) { throw "AutoHotkey v2 not found after winget install" }
}

$dir = Join-Path $env:LOCALAPPDATA "vim-ime"
$script = Join-Path $dir "vim-ime.ahk"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
Copy-Item -Force (Join-Path $PSScriptRoot "vim-ime.ahk") $script

$lnk = Join-Path ([Environment]::GetFolderPath("Startup")) "vim-ime.lnk"
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$shortcut.TargetPath = $ahk
$shortcut.Arguments = "`"$script`""
$shortcut.WorkingDirectory = $dir
$shortcut.Save()

# #SingleInstance Force in the script replaces an already-running copy.
Start-Process -FilePath $ahk -ArgumentList "`"$script`"" -WorkingDirectory $dir
Write-Host "vim-ime: running; Win+J opens the pad. Startup shortcut: $lnk"
