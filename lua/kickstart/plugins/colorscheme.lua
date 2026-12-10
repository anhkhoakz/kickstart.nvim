-- [[ Colorscheme ]]
--
-- Eager: the visual foundation — applied during startup, before anything
-- renders.

local plugins = require("core.plugins")

plugins.register("colorscheme", {
  spec = { "https://github.com/navarasu/onedark.nvim" },
  setup = function()
    require("onedark").setup({
      style = "darker",
    })
    vim.cmd.colorscheme("onedark")
  end,
})

-- vim: ts=2 sts=2 sw=2 et
