-- denops.vim (used by skkeleton) looks up the deno binary in PATH at startup.
-- ~/.local/bin joins PATH only via .zshrc, so nvim launched from a
-- non-interactive context fails with "deno is not executable".
-- Point denops at the installed binary directly; the guard keeps
-- machines without deno (or with deno elsewhere in PATH) untouched.
for _, candidate in ipairs({ "~/.deno/bin/deno", "~/.local/bin/deno" }) do
  local deno_path = vim.fn.expand(candidate)
  if vim.fn.executable(deno_path) == 1 then
    vim.g["denops#deno"] = deno_path
    break
  end
end

require("config.clipboard")

if vim.g.neovide then
  require("config.neovide")
end
