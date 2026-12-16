# =============================================================================
# One-time setup (run in an *Administrator* PowerShell) so other fleet hosts
# can ssh into this PC's WSL over Tailscale:
#
#   powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\work\dotfiles\windows\setup-ssh-server.ps1
#
# Prerequisite inside WSL: openssh-server installed and enabled (see README).
# Idempotent; re-run after editing update-wsl-portproxy.ps1.
#
# Port: the forwarded port must match sshd's port inside WSL and must not
# collide with Windows' own OpenSSH server. Default 2222 is the TTG PC
# scheme (Windows OpenSSH on 22, WSL sshd on 2222). On home2 (ROG Ally)
# it is the other way round (WSL sshd on 22, Windows OpenSSH on 2222),
# so run this with -Port 22 there.
# =============================================================================
#Requires -RunAsAdministrator
param([int]$Port = 2222)

$ErrorActionPreference = "Stop"

$taskName = "Update WSL portproxy"
$script = "C:\Scripts\update-wsl-portproxy.ps1"

New-Item -ItemType Directory -Force -Path C:\Scripts | Out-Null
Copy-Item -Force (Join-Path $PSScriptRoot "update-wsl-portproxy.ps1") $script

# Inbound $Port, only from Tailscale's address range (100.64.0.0/10), so
# the portproxy isn't reachable from the office LAN.
$ruleName = "WSL SSH via Tailscale ($Port)"
Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow `
    -Protocol TCP -LocalPort $Port -RemoteAddress 100.64.0.0/10 | Out-Null

$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $script -Port $Port"
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Force | Out-Null

Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 8
netsh interface portproxy show v4tov4
Get-Content C:\Scripts\wsl-portproxy.log -Tail 3
