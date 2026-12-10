-- autopairs
-- https://github.com/windwp/nvim-autopairs
--
-- Deferred to the first InsertEnter: it only ever maps insert-mode pairs,
-- so nothing is needed until the user starts typing.

local plugins = require("core.plugins")

plugins.register("autopairs", {
  spec = { "https://github.com/windwp/nvim-autopairs" },
  events = { "InsertEnter" },
  setup = function()
    require("nvim-autopairs").setup({})
  end,
})

-- vim: ts=2 sts=2 sw=2 et
