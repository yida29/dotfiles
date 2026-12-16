-- =============================================================================
-- Hammerspoon config
--
-- Pairs with ~/.vimrc (used as a SKK Japanese-input pad). The pad runs in
-- iTerm2's hotkey window; on commit it yanks the line into the system
-- clipboard, opens hammerspoon://nvim-ime-commit, and quits. The iTerm2
-- profile closes the window on session end, so all this URL handler has to
-- do is refocus the window the user came from and replay Cmd+V there.
--
-- (The URL is still named nvim-ime-commit for compatibility; the pad
-- itself migrated from Neovim to plain Vim a while ago.)
-- =============================================================================

-- EmmyLua Spoon writes ~/.hammerspoon/Spoons/EmmyLua.spoon/annotations/ on
-- load; lua_ls picks those up as a library (see .luarc.json) so hs.* gets
-- proper completion and warnings.
hs.loadSpoon("EmmyLua")

-- -----------------------------------------------------------------------------
-- Constants.
-- -----------------------------------------------------------------------------
local ITERM_BUNDLE  = "com.googlecode.iterm2"
local POLL_INTERVAL = 0.5
local PASTE_DELAY   = 0.15
local COMMIT_URL    = "nvim-ime-commit"
local log = hs.logger.new("vim-ime", "warning")

-- Apps whose windows should never be treated as a paste target. They are
-- typically opened only momentarily for inspection (Hammerspoon Console
-- etc.) and shouldn't clobber the real previous window.
local EXCLUDED_APPS = {
  ["Hammerspoon"] = true,
}

-- The pure helper logic lives in lib/ime.lua so it can be unit-tested
-- without Hammerspoon (run `busted test/` from this directory).
local ime = require("lib.ime")

-- -----------------------------------------------------------------------------
-- Window tracking:
--   previousWindow      : most recent focused window across all apps that
--                         we'd consider a valid paste target.
--   previousITermWindow : most recent normal (non-IME) iTerm2 window. Used
--                         as a fallback when no hotkey snapshot exists.
-- capturedWindow          : focused window immediately before Cmd+J.
-- -----------------------------------------------------------------------------
local previousWindow      = nil
local previousITermWindow = nil
local hotkeyWindowId      = nil
local captured            = false
local capturedWindow      = nil

local function looksLikeImeWindow(win)
  return ime.looksLikeImeWindow(win, hotkeyWindowId)
end

local function rememberWindow(focused)
  if not focused then return end
  local app = focused:application()
  if not app then return end
  local appName = app:name() or ""
  if EXCLUDED_APPS[appName] then return end
  if app:bundleID() == ITERM_BUNDLE and looksLikeImeWindow(focused) then
    hotkeyWindowId = focused:id()
    return
  end
  previousWindow = focused
  if app:bundleID() == ITERM_BUNDLE then
    previousITermWindow = focused
  end
end

local function refreshTracking()
  rememberWindow(hs.window.focusedWindow())
end

-- The watchers must outlive this file's load. Hammerspoon's lua may GC
-- unused locals at any time (the `---@diagnostic disable-next-line` only
-- quiets the linter, it doesn't change Lua's behaviour), and we did see
-- the watchers fall silent mid-session when they were locals. Pinning
-- them on _G gives them a strong reference for the entire process.
_G.imeAppWatcher = hs.application.watcher.new(function(_, eventType, _)
  if eventType == hs.application.watcher.activated then
    refreshTracking()
  end
end)
_G.imeAppWatcher:start()

_G.imeWindowWatcher = hs.window.filter.new()
_G.imeWindowWatcher:subscribe(hs.window.filter.windowFocused, rememberWindow)

-- Polling remains a fallback, not the source of the hotkey's paste target.
_G.imeWindowPoller = hs.timer.doEvery(POLL_INTERVAL, refreshTracking)
refreshTracking()

_G.imeHotkeyWatcher = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
  if event:getKeyCode() == hs.keycodes.map.j
    and event:getFlags():containExactly({ "cmd" }) then
    if _G.imePasteTimer then
      _G.imePasteTimer:stop()
      _G.imePasteTimer = nil
    end
    local focused = hs.window.focusedWindow()
    local app = focused and focused:application()
    -- Cmd+J inside the pad hides it; do not replace its original target.
    if not (app and app:bundleID() == ITERM_BUNDLE and looksLikeImeWindow(focused)) then
      captured = true
      capturedWindow = focused
      rememberWindow(focused)
    end
  end
  return false -- iTerm2 still handles the shortcut.
end)
_G.imeHotkeyWatcher:start()

-- -----------------------------------------------------------------------------
-- URL handler: hammerspoon://<COMMIT_URL>
-- -----------------------------------------------------------------------------
local function chooseTarget()
  return ime.chooseTarget({
    previousWindow      = previousWindow,
    previousITermWindow = previousITermWindow,
    hotkeyWindowId      = hotkeyWindowId,
    itermBundle         = ITERM_BUNDLE,
    excludedApps        = EXCLUDED_APPS,
    captured            = captured,
    capturedWindow      = capturedWindow,
  })
end

local function refusePaste(reason)
  log.w(reason)
  hs.alert.show("IME: paste cancelled; text is still on the clipboard")
end

hs.urlevent.bind(COMMIT_URL, function()
  if _G.imePasteTimer then _G.imePasteTimer:stop() end
  local target = chooseTarget()
  captured = false
  capturedWindow = nil
  if not target then
    refusePaste("No usable paste target")
    return
  end

  -- Focus first, then paste. Vim-ime is concurrently quitting and the
  -- iTerm2 profile closes the window on session end, so the hotkey
  -- window fades out by itself; if we focus the target before that
  -- fade completes the user mostly doesn't see any iTerm2 flash.
  target:focus()

  -- Small delay so macOS finishes settling the focus change before the
  -- synthetic Cmd+V; without it the keystroke can be delivered to the
  -- still-vanishing hotkey window.
  _G.imePasteTimer = hs.timer.doAfter(PASTE_DELAY, function()
    _G.imePasteTimer = nil
    if not ime.sameWindow(target, hs.window.focusedWindow()) then
      refusePaste("Focus did not settle on the intended target")
      return
    end
    hs.eventtap.keyStroke({ "cmd" }, "v", 0)
  end)
end)

-- -----------------------------------------------------------------------------
-- Auto-reload when this file changes. We watch BOTH paths because
-- ~/.hammerspoon/ is just a symlink to the dotfiles tree on most hosts;
-- macOS pathwatcher follows the symlink for ~/.hammerspoon, but doesn't
-- pick up `git pull` modifications to the underlying repo unless we also
-- watch the dotfiles path explicitly. Pinned on _G to survive Lua GC.
local function reloadOnLua(files)
  for _, file in ipairs(files) do
    if file:match("%.lua$") then
      hs.reload()
      return
    end
  end
end

local configPath = hs.configdir
_G.imeConfigWatcher = hs.pathwatcher.new(configPath, reloadOnLua)
_G.imeConfigWatcher:start()

local dotfilesPath = assert(hs.fs.pathToAbsolute(configPath),
  "Unable to resolve Hammerspoon config directory")
if dotfilesPath ~= configPath then
  _G.imeDotfilesWatcher = hs.pathwatcher.new(dotfilesPath, reloadOnLua)
  _G.imeDotfilesWatcher:start()
end

hs.alert.show("Hammerspoon ready")
