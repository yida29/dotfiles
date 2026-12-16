return {
  {
    "w0ng/vim-hybrid",
    init = function()
      -- テンプレートの色を役割で決める（vim-hybrid の色に対応づけ）
      --   要素名（構造）→ Statement（青）、属性名（名前）→ Identifier（紫）
      --   属性値の文字列は String（緑）、true などの定数は Constant（赤）のまま
      local roles = {
        ["@tag"] = "Statement",
        ["@tag.vue"] = "Statement",
        ["@tag.attribute"] = "Identifier",
      }
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "hybrid",
        callback = function()
          for group, target in pairs(roles) do
            vim.api.nvim_set_hl(0, group, { link = target })
          end
        end,
      })
    end,
  },
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "hybrid",
    },
  },
}
