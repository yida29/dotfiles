# dotfiles

Personal configuration files for Vim, Neovim, Fish shell, tmux, and other development tools.

## Features

- Self-contained LazyVim configuration for Neovim
- Vim SKK input pad; IME commit/autosave/startup apply only to `~/Documents/ime-scratch`
- Fish shell with Starship prompt
- tmux with custom keybindings
- Language support for Go, Vue.js, Ruby, PHP, Python, and more
- Neovim LSP integration
- GitHub Copilot support

## Network monitor (macOS)

Run `netwatch` in Fish; stop with Ctrl-C. It checks HTTPS access to
`https://www.apple.com/`, falling back to `https://www.google.com/` if the
first request fails. Each request has a 2-second connection timeout and a
3-second total timeout; HTTP errors count as failures and curl config is
ignored. Two consecutive successful iterations confirm online status;
three consecutive iterations where both requests fail confirm offline
status. Confirmed state changes are printed with timestamps. Sosumi plays
on every offline iteration (including the first successful recovery probe),
and Glass plays once recovery is confirmed. Each iteration then sleeps
0.5 seconds; sound playback is synchronous. This monitors HTTPS access to
these endpoints, not connectivity to every site.

## Install

Prerequisites: Git, curl, Python 3, fish, tmux, and a Neovim version
supported by current LazyVim. The SKK pad needs Vim ≥ 9.1.1646 and Deno
(the installer installs Deno). On macOS, install Xcode Command Line Tools,
Homebrew, and iTerm2 first; on Debian/Ubuntu, have `apt`, sudo access, and
archive tools (`tar`, `gzip`, `unzip`) available. The installer does **not**
install every prerequisite.
The macOS hotkey profile expects Homebrew Vim at `/opt/homebrew/bin/vim`.

On a fresh host, review `install.sh` before running it: it installs tools
and plugins, links configs, starts docserver, and changes global Git/CLI
settings. Preserve existing configs and work first. On macOS, save active
iTerm2 sessions and quit with the user's approval before installation:
it writes iTerm2 preferences. Never edit/pull its plist while iTerm2 runs.

```sh
mkdir -p ~/work &&
git clone https://github.com/yida29/dotfiles.git ~/work/dotfiles &&
cd ~/work/dotfiles && bash install.sh
```

If that checkout already exists, inspect its status instead of cloning
over it; never automatically stash or reset dirty work. For a different
checkout location, run `DOTFILES_DIR="$PWD" bash install.sh` from its root.

The installer links tracked Neovim entry/bootstrap/options files and
backs up replaced local configs (including conflicting `init.vim`) at
`<target>.backup.XXXXXX/original`. No separate LazyVim template or manual
`options.lua` edits are needed. The existing iTerm2 command
`~/.config/vim-ime/vimrc` is a compatibility entry sourcing `~/.vimrc`;
ordinary Vim editing does not use the pad's commit/autosave behavior.

Fleet membership comes from `config/sshs/hosts.json` (`local` means the
current machine, not an SSH alias). Add registry entries and SSH aliases
on relevant clients before onboarding. See `.claude/skills/add-host/SKILL.md`
and `.claude/skills/deploy/SKILL.md` for fresh-host setup and safe updates.
Existing hosts may need targeted installer links/bootstrap for new files;
do not blindly rerun the full installer during deployment.

Claude settings are seeded from `.claude/settings.json.example`, not
symlinked. SKK learning is per-host; `.skk/userJisyo` is ignored, not shared.

## Windows (WSL)

Windows Terminal is the terminal. Its settings (iTerm2 Dark colors,
JetBrainsMonoNL Nerd Font Mono 14, acrylic, `Alt+1`..`Alt+8` tab jumps,
`Alt+9` last tab, `Alt+T` new tab) live in Windows Terminal's own
`settings.json` on the Windows side, not in dotfiles. Install the font
on the Windows side, then run `install.sh` inside WSL (Ubuntu):

```powershell
winget install -e --id DEVCOM.JetBrainsMonoNerdFont
```

Windows Terminal opens the `Ubuntu` WSL distro by default, where tmux
starts fish.

`Win+J` opens the vim-ime SKK pad in its own Windows Terminal window, the
counterpart of the macOS `Cmd+J` hotkey window. Enter writes the line to
`~/.cache/vim-ime/commit` inside WSL; `windows/vim-ime.ahk` (AutoHotkey v2)
picks it up, refocuses the window you came from and pastes with Ctrl+V.
Set it up once from a normal (non-Administrator) PowerShell, and re-run it
after editing the `.ahk`:

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\work\dotfiles\windows\setup-vim-ime.ps1
```

It installs AutoHotkey if missing, copies the script to
`%LOCALAPPDATA%\vim-ime\` and adds a Startup shortcut. Pasting into an
elevated (Administrator) window is not possible from the unelevated script.

`sshs` opens one tmux window per host; windows are colored from
`hosts.json`. Reaching the hosts needs Tailscale on Windows and
`Host <alias>` entries in `~/.ssh/config`.

To accept `ssh` from other hosts (same scheme as `home2`: WSL stays in NAT
mode, Windows forwards :22 into WSL), inside WSL:

```sh
sudo apt install -y openssh-server
echo 'PasswordAuthentication no' | sudo tee /etc/ssh/sshd_config.d/10-keys-only.conf
sudo systemctl enable --now ssh
```

then, in an Administrator PowerShell, run `windows/setup-ssh-server.ps1`. It
installs `C:\Scripts\update-wsl-portproxy.ps1`, registers it as the logon task
"Update WSL portproxy" (WSL's NAT IP changes every boot), and opens inbound
TCP 22 from Tailscale addresses only.

## Offline IME schema

`.skk/jisyo.schema.v0.0.0.json` is an unmodified local copy of the
[upstream JISYO schema](https://cdn.jsdelivr.net/gh/skk-dict/jisyo/schema/jisyo.schema.v0.0.0.json)
(Git blob `7574ef731a2b915d7cf12c36b036539c97025d08`).
Denops' import-map transformer fetches HTTP imports directly, independently
of Deno's module cache. The installer changes only skkeleton's `jisyo/schema`
import to this local file so starting the IME does not fetch the schema.

On existing hosts, run from the checkout without running the full installer:

```sh
python3 bin/setup-skkeleton-schema
```

Restart the IME Vim afterward. The script preserves the previous plugin
config at `deno.json.backup.*/original` and is a no-op when already configured.
This intentionally changes the installed skkeleton clone's `deno.json`;
review that local change before updating the plugin and rerun the script if
an update restores the remote URL. Unknown schema URLs are rejected rather
than silently overwritten. Other Deno dependencies still need to be cached
before using the IME offline.

## Local uncensored model for OpenCode

`yida-MS-7E80` serves the uncensored Qwen3.8-27B through llama-swap at
`http://100.75.7.46:8080/v1`. It is reachable only over Tailscale; the model
list and launch flags live in `/home/yida/llama-swap/config.yaml` there.

Every host can expose it to its own OpenCode with:

```sh
bin/opencode-local-llm
```

The script inserts a `providers.llama-swap` entry into
`~/.config/opencode/opencode.json(c)`, keeps other settings and JSONC
comments intact, writes a timestamped backup, and is a no-op when the
provider is already present. Restart OpenCode (or `opencode reload`) and pick
`llama-swap/qwen3.8-27b-uncensored`.

`stb` runs tailscaled with `--tun=userspace-networking`, so it cannot route
the Tailscale address. It points at a local SSH tunnel instead:

```sh
bin/opencode-local-llm --base-url http://127.0.0.1:18080/v1
```

`config/launchd/com.yida.opencode-llama-tunnel.plist` keeps
`127.0.0.1:18080` forwarded to llama-swap over `ssh ubuntu` (ProxyJump
`home`); install it in `~/Library/LaunchAgents/` and bootstrap it with
`launchctl`. That host can then use the model without a VPN interface.
