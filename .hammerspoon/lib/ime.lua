-- =============================================================================
-- Pure helpers for the IME hotkey-window logic. Kept separate from init.lua
-- so they can be unit-tested without booting Hammerspoon.
--
-- Everything here takes window-like values as parameters; nothing reaches
-- out to global state or hs.* APIs.
-- =============================================================================

local M = {}

-- A window object passed in here only needs two methods: id() and title().
function M.looksLikeImeWindow(win, hotkeyWindowId)
  if not win then return false end
  if hotkeyWindowId and win:id() == hotkeyWindowId then return true end
  local title = win:title() or ""
  -- Generic shell/editor titles also belong to ordinary terminal windows.
  return title:find("vim-ime-pad", 1, true) ~= nil
    or title:find("ime-scratch", 1, true) ~= nil
    or title == "Japanese Input"
end

local function usable(win, opts)
  if not win or not win:id() then return false end
  local app = win:application()
  if not app then return false end
  local name = app.name and app:name() or ""
  if opts.excludedApps and opts.excludedApps[name] then return false end
  return not (app:bundleID() == opts.itermBundle
    and M.looksLikeImeWindow(win, opts.hotkeyWindowId))
end

-- A Cmd+J snapshot wins over delayed focus events, even when it is no
-- longer usable: sending to an older, unrelated app would be unsafe.
function M.chooseTarget(opts)
  if opts.captured then
    if usable(opts.capturedWindow, opts) then return opts.capturedWindow end
    return nil
  end
  for _, key in ipairs({ "previousWindow", "previousITermWindow" }) do
    if usable(opts[key], opts) then return opts[key] end
  end
  return nil
end

function M.sameWindow(a, b)
  if not a or not b then return false end
  local id = a:id()
  return id ~= nil and id == b:id()
end

return M
