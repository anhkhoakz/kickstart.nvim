-- [[ Colorscheme ]]

vim.pack.add({
  "https://github.com/navarasu/onedark.nvim",
})

require("onedark").setup({
  style = "darker",
})

vim.cmd.colorscheme("onedark")

-- vim: ts=2 sts=2 sw=2 et
