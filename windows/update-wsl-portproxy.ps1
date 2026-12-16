# =============================================================================
# Forward a Windows port to sshd inside WSL (NAT mode), so other fleet hosts
# can `ssh <alias>` over Tailscale straight into WSL.
#
# -Port must match sshd's port inside WSL and must not collide with
# Windows' own OpenSSH server. Default 2222 is the TTG PC scheme (Windows
# OpenSSH on 22, WSL sshd on 2222); home2 (ROG Ally) uses -Port 22.
#
# WSL's NAT IP changes on every boot, so this runs at logon (scheduled task
# "Update WSL portproxy", registered by setup-ssh-server.ps1): it looks up the
# current IP, rewrites the portproxy rule, makes sure sshd is up, and keeps
# the WSL VM alive so it doesn't idle out under incoming sessions.
# =============================================================================
param([string]$Distro = "Ubuntu", [int]$Port = 2222)

$ErrorActionPreference = "Stop"
$logFile = "C:\Scripts\wsl-portproxy.log"
try {
    wsl -d $Distro -- true | Out-Null
    Start-Sleep -Seconds 2
    $raw = wsl -d $Distro -- ip -4 -o addr show eth0
    $ipMatch = [regex]::Match($raw, '(\d+\.\d+\.\d+\.\d+)/')
    if (-not $ipMatch.Success) { throw "WSL IP not found in: $raw" }
    $wslIp = $ipMatch.Groups[1].Value
    netsh interface portproxy delete v4tov4 listenport=$Port listenaddress=0.0.0.0 2>$null | Out-Null
    netsh interface portproxy add v4tov4 listenport=$Port listenaddress=0.0.0.0 connectport=$Port connectaddress=$wslIp | Out-Null
    # -u root: no sudo password prompt from a scheduled task.
    wsl -d $Distro -u root -- systemctl start ssh 2>$null | Out-Null

    # Keep WSL from idling out: hold a background `sleep infinity`.
    Start-Process -WindowStyle Hidden -FilePath "wsl.exe" -ArgumentList "-d",$Distro,"--","sleep","infinity"

    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') OK -> $wslIp (keepalive launched)" | Out-File -Append $logFile
} catch {
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ERROR: $_" | Out-File -Append $logFile
    throw
}
