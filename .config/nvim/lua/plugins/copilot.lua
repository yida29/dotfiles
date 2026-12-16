return {
  "github/copilot.vim",
  lazy = false,
  init = function()
    -- Force copilot.vim to use the language-server that ships with the
    -- plugin (currently 1.408.0) instead of npx-installing the newest
    -- one. The latest 1.485.0 + Node 24+ combo trips a JsonParseError
    -- ("Response content-type is missing") inside Device Flow stage 1
    -- — the bundled version doesn't.
    -- The server is spawned with a bare `node`, whose version depends on
    -- the spawning context: Volta falls back to its default (18.x) when
    -- the process starts outside a pinned project, and Copilot requires
    -- Node >= 22 ("Node.js 22.0 is required ... but found 18.15.0").
    -- Prefer the newest Volta-installed Node >= 22; machines without
    -- Volta keep the PATH `node` as before.
    local node_cmd = "node"
    local best = nil
    for _, p in ipairs(vim.fn.glob("~/.volta/tools/image/node/*/bin/node", false, true)) do
      local major, minor, patch = p:match("node/(%d+)%.(%d+)%.(%d+)/bin/node")
      if major and tonumber(major) >= 22 and vim.fn.executable(p) == 1 then
        local v = tonumber(major) * 10000 + tonumber(minor) * 100 + tonumber(patch)
        if not best or v > best.v then
          best = { v = v, path = p }
        end
      end
    end
    if best then
      node_cmd = best.path
    end
    local bundled = vim.fn.stdpath("data")
      .. "/lazy/copilot.vim/copilot-language-server/dist/language-server.js"
    if vim.fn.filereadable(bundled) == 1 then
      vim.g.copilot_command = { node_cmd, bundled, "--stdio" }
    end
  end,
}
