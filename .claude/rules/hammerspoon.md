---
paths:
  - ".hammerspoon/**"
---

# Hammerspoon gotchas

Things that broke once and we'd rather not rediscover.

## Performance

- **Don't call `hs.window.get(id)` on hot paths.** It enumerates every
  window in the system. On a host with lots of Chrome tabs we measured
  ~1.8s per call from inside the URL handler. Trust the cached window
  handle (`focus()` is fine to call on a stale one — worst case it's a
  no-op).

## Lua GC

- **Watchers and timers must be reachable from a strong root.** Storing
  them in file-local variables silently breaks: Lua may GC them at any
  time. We've seen `appWatcher` stop firing mid-session. Pin them on
  `_G` (e.g. `_G.imeAppWatcher = ...`). The `---@diagnostic
  disable-next-line: unused-local` annotation only quiets the linter,
  it does not extend the variable's lifetime.

## pathwatcher and symlinks

- **`hs.pathwatcher` doesn't follow symlinks transparently.** macOS will
  resolve a symlink to its target for the *initial* path, but writes
  that happen via the original path (e.g. a `git pull` into
  `~/work/dotfiles/.hammerspoon/`) need a watcher on the actual target.
  `init.lua` resolves `hs.configdir` (normally `~/.hammerspoon/`) with
  `hs.fs.pathToAbsolute` instead of assuming a checkout path, so a
  `DOTFILES_DIR` override works too. Preserve an existing real
  `~/.hammerspoon` directory with the installer's backup helper before
  replacing it with the directory symlink; never nest a link inside it.

## iTerm2 hotkey window title

- **Do not classify generic shell/editor titles as the IME.** Ordinary
  terminal windows also have titles like `fish`, `nvim`, or an empty
  string. The scratch Vim sets `vim-ime-pad` explicitly; only that
  marker, the legacy `ime-scratch` title, the `Japanese Input` profile
  name, or an already identified window ID identify the pad. The cached
  ID keeps it recognizable during title transitions.

## Window-focus tracking

- **Capture the target before the hotkey changes focus.** A non-consuming
  Cmd+J event tap records the focused window. This snapshot takes priority
  over delayed app/window events and the polling fallback. Pressing Cmd+J
  inside the pad must not replace its original target.
- **Use window-focus events as well as app activation.** Switching
  between two windows of the same app does not activate a new app.
  `hs.window.filter.windowFocused` tracks those switches immediately;
  the poller is only a fallback.
- **Check the focused window again before sending Cmd+V.** A failed
  focus change must cancel the paste with a notification, not send text
  to whichever app happens to be frontmost. An unusable hotkey snapshot
  must not fall back to an older app such as Slack.

## Reloading

- **`hs.allowAppleScript(true)` is not enabled and the `hs` IPC module
  is not loaded.** That means there is no remote way to trigger
  `hs.reload()`: not via `osascript`, not via the `hs` CLI. Reloading
  must come from the menubar Reload Config item or pathwatcher
  detecting a `.lua` change on disk.

- **Reloads aren't always visible.** If the user just `git pull`-ed a
  change to this very file, the *new* pathwatcher / reload behaviour
  only takes effect after one manual Reload Config — until then,
  whatever was running before is still running. Tell the user to do
  that the first time.

## Testing

- **Pure helpers go in `lib/`, tests in `test/`.** We test with busted
  (`brew install lua@5.4 luarocks && luarocks install busted`) and pass
  in plain table stubs for windows / apps. Anything that touches `hs.*`
  is *not* covered by tests; verify those manually.

  ```sh
  cd ~/work/dotfiles/.hammerspoon && busted test/
  ```

- **Don't try to mock `hs.*` to test wider areas.** The Hammerspoon API
  surface is too large and the bugs we hit (GC, symlinks, focus
  ordering) live in glue code that wouldn't survive mocking anyway. Keep
  tests on the truly pure parts; trust manual verification for the rest.
