-- Run with: cd ~/work/dotfiles/.hammerspoon && busted test/
--
-- Pure-Lua tests for lib/ime.lua. No Hammerspoon, no real windows — we
-- pass plain tables that mimic the bits of the hs window/application API
-- the helpers actually touch.

package.path = "./?.lua;" .. package.path

local ime = require("lib.ime")

-- -----------------------------------------------------------------------------
-- Helpers: tiny window/app stubs.
-- -----------------------------------------------------------------------------
local function mkApp(bundleID, name)
  return {
    bundleID = function() return bundleID end,
    name = function() return name or bundleID end,
  }
end

local function mkWin(opts)
  opts = opts or {}
  local app = opts.bundleID and mkApp(opts.bundleID, opts.appName) or nil
  return {
    _id    = opts.id,
    _title = opts.title or "",
    id          = function(self) return self._id end,
    title       = function(self) return self._title end,
    application = function() return app end,
  }
end

local ITERM = "com.googlecode.iterm2"

-- -----------------------------------------------------------------------------
-- looksLikeImeWindow
-- -----------------------------------------------------------------------------
describe("looksLikeImeWindow", function()
  it("rejects nil windows", function()
    assert.is_false(ime.looksLikeImeWindow(nil, nil))
  end)

  it("matches by cached hotkey window id", function()
    local win = mkWin({ id = 42, title = "anything-here" })
    assert.is_true(ime.looksLikeImeWindow(win, 42))
  end)

  it("does not match a different id", function()
    local win = mkWin({ id = 100, title = "tmux" })
    assert.is_false(ime.looksLikeImeWindow(win, 42))
  end)

  it("matches the ime-scratch title", function()
    local win = mkWin({ id = 1, title = "ime-scratch" })
    assert.is_true(ime.looksLikeImeWindow(win, nil))
  end)

  it("matches a path containing ime-scratch", function()
    local win = mkWin({ id = 1, title = "/Users/me/Documents/ime-scratch" })
    assert.is_true(ime.looksLikeImeWindow(win, nil))
  end)

  it("does not mistake ordinary shell/editor windows for the IME", function()
    for _, title in ipairs({ "vim", "nvim", "zsh", "bash", "fish", "open", "" }) do
      local win = mkWin({ id = 1, title = title })
      assert.is_false(ime.looksLikeImeWindow(win, nil),
        "ordinary title '" .. title .. "' must remain a paste target")
    end
  end)

  it("recognizes an identified pad even while its title changes", function()
    for _, title in ipairs({ " ", "  ", "\t", "\n", " \t " }) do
      local win = mkWin({ id = 1, title = title })
      assert.is_false(ime.looksLikeImeWindow(win, nil))
      assert.is_true(ime.looksLikeImeWindow(win, 1))
    end
  end)

  it("recognizes the explicit pad title and profile name", function()
    for _, title in ipairs({ "vim-ime-pad", "vim-ime-pad (vim)", "Japanese Input" }) do
      assert.is_true(ime.looksLikeImeWindow(mkWin({ id = 1, title = title }), nil))
    end
  end)

  it("rejects an ordinary tmux terminal", function()
    local win = mkWin({ id = 1, title = "tmux" })
    assert.is_false(ime.looksLikeImeWindow(win, nil))
  end)

  it("rejects an ordinary app window", function()
    local win = mkWin({ id = 1, title = "Slack — channel" })
    assert.is_false(ime.looksLikeImeWindow(win, nil))
  end)
end)

-- -----------------------------------------------------------------------------
-- chooseTarget
-- -----------------------------------------------------------------------------
describe("chooseTarget", function()
  local function call(opts)
    opts.itermBundle = opts.itermBundle or ITERM
    return ime.chooseTarget(opts)
  end

  it("returns previousWindow when it's set", function()
    local slack = mkWin({ id = 1, title = "Slack", bundleID = "com.tinyspeck.slackmacgap" })
    local target = call({
      previousWindow      = slack,
      previousITermWindow = nil,
      hotkeyWindowId      = nil,
    })
    assert.are.equal(slack, target)
  end)

  it("returns nil when nothing is tracked", function()
    local target = call({
      previousWindow      = nil,
      previousITermWindow = nil,
      hotkeyWindowId      = nil,
    })
    assert.is_nil(target)
  end)

  it("falls back to previousITermWindow when previousWindow is nil", function()
    local tmux = mkWin({ id = 2, title = "tmux", bundleID = ITERM })
    local target = call({
      previousWindow      = nil,
      previousITermWindow = tmux,
      hotkeyWindowId      = nil,
    })
    assert.are.equal(tmux, target)
  end)

  it("rejects previousWindow when it points at the hotkey IME window", function()
    local pad   = mkWin({ id = 1, title = "vim-ime-pad", bundleID = ITERM })
    local tmux  = mkWin({ id = 2, title = "tmux", bundleID = ITERM })
    local target = call({
      previousWindow      = pad,
      previousITermWindow = tmux,
      hotkeyWindowId      = nil,
    })
    assert.are.equal(tmux, target)
  end)

  it("rejects by hotkeyWindowId regardless of title", function()
    local pad = mkWin({ id = 99, title = "tmux", bundleID = ITERM })
    local target = call({
      previousWindow      = pad,
      previousITermWindow = nil,
      hotkeyWindowId      = 99,
    })
    assert.is_nil(target)
  end)

  it("keeps a normal iTerm2 window as previousWindow", function()
    -- A regular iTerm2 window (title "tmux") should pass through; we
    -- only reject iTerm2 windows that look like the IME pad.
    local tmux = mkWin({ id = 1, title = "tmux", bundleID = ITERM })
    local target = call({
      previousWindow      = tmux,
      previousITermWindow = nil,
      hotkeyWindowId      = nil,
    })
    assert.are.equal(tmux, target)
  end)

  it("uses the Cmd+J snapshot after a fast Slack to terminal switch", function()
    local slack = mkWin({ id = 1, title = "Slack", bundleID = "com.tinyspeck.slackmacgap" })
    for _, title in ipairs({ "fish", "nvim", "zsh", "" }) do
      local terminal = mkWin({ id = 2, title = title, bundleID = ITERM })
      assert.are.equal(terminal, call({
        previousWindow = slack,
        captured = true,
        capturedWindow = terminal,
      }))
    end
  end)

  it("keeps the snapshot when a startup window arrives before the poller", function()
    local terminal = mkWin({ id = 2, title = "fish", bundleID = ITERM })
    local startingPad = mkWin({ id = 3, title = "bash", bundleID = ITERM })
    assert.are.equal(terminal, call({
      previousWindow = startingPad,
      previousITermWindow = startingPad,
      captured = true,
      capturedWindow = terminal,
    }))
  end)

  it("does not redirect a missing or closed snapshot to an older app", function()
    local slack = mkWin({ id = 1, title = "Slack", bundleID = "com.tinyspeck.slackmacgap" })
    assert.is_nil(call({ captured = true, previousWindow = slack }))
    assert.is_nil(call({
      captured = true,
      capturedWindow = mkWin({ title = "fish", bundleID = ITERM }),
      previousWindow = slack,
    }))
  end)

  it("rejects an IME or excluded-app snapshot without falling back", function()
    local terminal = mkWin({ id = 2, title = "fish", bundleID = ITERM })
    for _, win in ipairs({
      mkWin({ id = 3, title = "vim-ime-pad", bundleID = ITERM }),
      mkWin({ id = 4, bundleID = "org.hammerspoon.Hammerspoon", appName = "Hammerspoon" }),
    }) do
      assert.is_nil(call({
        captured = true,
        capturedWindow = win,
        previousWindow = terminal,
        excludedApps = { Hammerspoon = true },
      }))
    end
  end)

  it("validates the fallback window too", function()
    assert.is_nil(call({
      previousITermWindow = mkWin({ id = 3, title = "vim-ime-pad", bundleID = ITERM }),
    }))
  end)
end)

describe("sameWindow", function()
  it("compares valid IDs rather than window object identity", function()
    assert.is_true(ime.sameWindow(mkWin({ id = 1 }), mkWin({ id = 1 })))
    assert.is_false(ime.sameWindow(mkWin({ id = 1 }), mkWin({ id = 2 })))
  end)

  it("rejects missing or stale windows", function()
    assert.is_false(ime.sameWindow(nil, mkWin({ id = 1 })))
    assert.is_false(ime.sameWindow(mkWin({ id = 1 }), nil))
    assert.is_false(ime.sameWindow(mkWin(), mkWin()))
  end)
end)
