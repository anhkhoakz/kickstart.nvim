-- Highlight todo, notes, etc in comments
--
-- Deferred to the first BufReadPre: highlights are only needed for buffers
-- with content, and the trigger fires before the first buffer is read, so
-- the very first file is covered.

local plugins = require("core.plugins")

plugins.register("todo-comments", {
  spec = { "https://github.com/folke/todo-comments.nvim" },
  events = { "BufReadPre" },
  setup = function()
    require("todo-comments").setup({ signs = vim.g.have_nerd_font })
  end,
})

-- vim: ts=2 sts=2 sw=2 et
